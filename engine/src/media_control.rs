#![allow(unused_imports)]
use chrono::TimeDelta;
use rspotify::model::{
    AlbumId, EpisodeId, Offset, PlayContextId, PlayableId, PlaylistId, ShowId, TrackId,
};
use souvlaki::MediaPosition;
use souvlaki::{MediaControlEvent, MediaControls, MediaMetadata, MediaPlayback, PlatformConfig};

use crate::state::{ContextId, Playback};
use crate::utils;
use crate::{
    client::{ClientRequest, PlayerRequest},
    state::SharedState,
    utils::map_join,
};

/// wmpotify-native: report what the local librespot player is doing (play state,
/// position, track) straight from its own events, so desktop media widgets
/// react at once instead of waiting for the next Web API refresh.
/// Returns false when the local player is not active.
#[cfg(feature = "streaming")]
fn update_from_local(
    controls: &mut MediaControls,
    prev_info: &mut String,
    last: &mut (bool, u64, Option<std::time::Instant>),
) -> Result<bool, souvlaki::Error> {
    let n = crate::streaming::LOCAL_NOW.lock().clone();
    if !n.active {
        return Ok(false);
    }
    let Some(item) = n.item.as_ref() else {
        return Ok(false);
    };
    let mut pos = u64::from(n.position_ms);
    if n.playing {
        if let Some(at) = n.at {
            pos += at.elapsed().as_millis() as u64;
        }
    }
    // only send playback when it changed: play state, a new position event
    // (seek / track change), or once a second while playing
    let fresh = last.0 != n.playing
        || last.2 != n.at
        || (n.playing && pos.abs_diff(last.1) >= 1000);
    if fresh {
        let progress = Some(MediaPosition(std::time::Duration::from_millis(pos)));
        if n.playing {
            controls.set_playback(MediaPlayback::Playing { progress })?;
        } else {
            controls.set_playback(MediaPlayback::Paused { progress })?;
        }
        *last = (n.playing, pos, n.at);
    }
    let name = item["name"].as_str().unwrap_or_default();
    let album = item["album"]["name"].as_str().unwrap_or_default();
    let info = format!("{name}/{album}");
    if info != *prev_info {
        let artists = item["artists"]
            .as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|x| x["name"].as_str())
                    .collect::<Vec<_>>()
                    .join(", ")
            })
            .unwrap_or_default();
        let cover = item["album"]["images"]
            .as_array()
            .and_then(|v| v.first())
            .and_then(|c| c["url"].as_str())
            .map(str::to_string);
        controls.set_metadata(MediaMetadata {
            title: Some(name),
            album: Some(album),
            artist: Some(&artists),
            duration: item["duration_ms"]
                .as_u64()
                .map(std::time::Duration::from_millis),
            cover_url: cover.as_deref(),
        })?;
        *prev_info = info;
    }
    Ok(true)
}

fn update_control_metadata(
    state: &SharedState,
    controls: &mut MediaControls,
    prev_info: &mut String,
) -> Result<(), souvlaki::Error> {
    let player = state.player.read();

    match player.currently_playing() {
        None => {}
        Some(item) => {
            let progress = player
                .playback_progress()
                .and_then(|p| Some(MediaPosition(p.to_std().ok()?)));

            if player.playback.as_ref().expect("playback").is_playing {
                controls.set_playback(MediaPlayback::Playing { progress })?;
            } else {
                controls.set_playback(MediaPlayback::Paused { progress })?;
            }

            match item {
                rspotify::model::PlayableItem::Unknown(_) => {}
                rspotify::model::PlayableItem::Track(track) => {
                    // only update metadata when the track information is changed
                    let track_info = format!("{}/{}", track.name, track.album.name);
                    if track_info != *prev_info {
                        controls.set_metadata(MediaMetadata {
                            title: Some(&track.name),
                            album: Some(&track.album.name),
                            artist: Some(&map_join(&track.artists, |a| &a.name, ", ")),
                            duration: track.duration.to_std().ok(),
                            cover_url: utils::get_track_album_image_url(track),
                        })?;

                        *prev_info = track_info;
                    }
                }
                rspotify::model::PlayableItem::Episode(episode) => {
                    // only update metadata when the episode information is changed
                    let episode_info = format!("{}/{}", episode.name, episode.show.name);
                    if episode_info != *prev_info {
                        controls.set_metadata(MediaMetadata {
                            title: Some(&episode.name),
                            album: Some(&episode.show.name),
                            #[allow(deprecated)]
                            artist: Some(&episode.show.publisher),
                            duration: episode.duration.to_std().ok(),
                            cover_url: utils::get_episode_show_image_url(episode),
                        })?;

                        *prev_info = episode_info;
                    }
                }
            }
        }
    }

    Ok(())
}

/// Start the application's media control event watcher
pub fn start_event_watcher(
    state: &SharedState,
    client_pub: flume::Sender<ClientRequest>,
) -> Result<(), souvlaki::Error> {
    tracing::info!("Initializing application's media control event watcher...");

    #[cfg(not(target_os = "windows"))]
    let hwnd = None;

    #[cfg(target_os = "windows")]
    let (hwnd, _dummy_window) = {
        let dummy_window = windows::DummyWindow::new().unwrap();
        let handle = Some(dummy_window.handle.0.cast());
        (handle, dummy_window)
    };

    let config = PlatformConfig {
        dbus_name: "wmpotify_native",
        display_name: "wmpotify-native",
        hwnd,
    };
    let mut controls = MediaControls::new(config)?;

    controls.attach(move |e| {
        tracing::info!("Got a media control event: {e:?}");
        match e {
            MediaControlEvent::Play => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::Resume))
                    .unwrap_or_default();
            }
            MediaControlEvent::Pause => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::Pause))
                    .unwrap_or_default();
            }
            MediaControlEvent::Toggle => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::ResumePause))
                    .unwrap_or_default();
            }
            MediaControlEvent::SetPosition(MediaPosition(dur)) => {
                if let Ok(dur) = chrono::Duration::from_std(dur) {
                    client_pub
                        .send(ClientRequest::Player(PlayerRequest::SeekTrack(dur)))
                        .unwrap_or_default();
                }
            }
            MediaControlEvent::Next => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::NextTrack))
                    .unwrap_or_default();
            }
            MediaControlEvent::Previous => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::PreviousTrack))
                    .unwrap_or_default();
            }
            MediaControlEvent::SetVolume(volume) => {
                client_pub
                    .send(ClientRequest::Player(PlayerRequest::Volume(
                        (volume * 100.0) as u8,
                    )))
                    .unwrap_or_default();
            }
            MediaControlEvent::OpenUri(uri) => {
                let mut split = uri.split(':');
                let (Some("spotify"), Some(uri_type), Some(id)) =
                    (split.next(), split.next(), split.next())
                else {
                    return;
                };
                let id = id.to_string();
                let playback = match uri_type {
                    "album" => AlbumId::from_id(id)
                        .ok()
                        .map(|album_id| Playback::Context(ContextId::Album(album_id), None)),
                    "track" => TrackId::from_id(id)
                        .ok()
                        .map(|track_id| Playback::URIs(vec![PlayableId::Track(track_id)], None)),
                    "playlist" => PlaylistId::from_id(id).ok().map(|playlist_id| {
                        Playback::Context(ContextId::Playlist(playlist_id), None)
                    }),
                    "show" => ShowId::from_id(id)
                        .ok()
                        .map(|show_id| Playback::Context(ContextId::Show(show_id), None)),
                    "episode" => EpisodeId::from_id(id).ok().map(|episode_id| {
                        Playback::URIs(vec![PlayableId::Episode(episode_id)], None)
                    }),
                    _ => None,
                };
                if let Some(playback) = playback {
                    client_pub
                        .send(ClientRequest::Player(PlayerRequest::StartPlayback(
                            playback, None,
                        )))
                        .unwrap_or_default();
                }
            }

            _ => {}
        }
    })?;
    // For some reason, on startup, media playback needs to be initialized with `Playing`
    // for the track metadata to be shown up on the MacOS media status bar.
    controls.set_playback(MediaPlayback::Playing { progress: None })?;

    // The below refresh duration should be no less than 1s to avoid **overloading** linux dbus
    // handler provided by the souvlaki library, which only handles an event every 1s.
    // [1]: https://github.com/Sinono3/souvlaki/blob/b4d47bb2797ffdd625c17192df640510466762e1/src/platform/linux/mod.rs#L450
    // wmpotify-native: the bundled souvlaki copy waits only 50 ms per D-Bus round, so
    // a 200 ms tick is fine; playback is only re-sent when it changes.
    let refresh_duration = std::time::Duration::from_millis(200);
    let mut info = String::new();
    #[cfg(feature = "streaming")]
    let mut last = (false, 0u64, None);
    let mut slow_tick = 0u32;
    loop {
        #[cfg(feature = "streaming")]
        let local = update_from_local(&mut controls, &mut info, &mut last)?;
        #[cfg(not(feature = "streaming"))]
        let local = false;
        slow_tick += 1;
        if !local && slow_tick >= 5 {
            slow_tick = 0;
            update_control_metadata(state, &mut controls, &mut info)?;
        }
        std::thread::sleep(refresh_duration);

        // this must be run repeatedly to ensure that
        // the Windows event queue is processed by the app
        #[cfg(target_os = "windows")]
        windows::pump_event_queue();
    }
}

// demonstrates how to make a minimal window to allow use of media keys on the command line
// ref: https://github.com/Sinono3/souvlaki/blob/master/examples/print_events.rs
#[cfg(target_os = "windows")]
#[allow(unsafe_code)] // used to interact with the Windows API
mod windows {
    use std::io::Error;
    use std::mem;

    use windows::core::w;
    use windows::core::PCWSTR;
    use windows::Win32::Foundation::{HWND, LPARAM, LRESULT, WPARAM};
    use windows::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows::Win32::UI::WindowsAndMessaging::{
        CreateWindowExW, DefWindowProcW, DestroyWindow, DispatchMessageW, GetAncestor,
        IsDialogMessageW, PeekMessageW, RegisterClassExW, TranslateMessage, GA_ROOT, MSG,
        PM_REMOVE, WINDOW_EX_STYLE, WINDOW_STYLE, WM_QUIT, WNDCLASSEXW,
    };

    pub struct DummyWindow {
        pub handle: HWND,
    }

    impl DummyWindow {
        pub fn new() -> Result<DummyWindow, String> {
            let class_name = w!("SimpleTray");

            unsafe {
                let instance = GetModuleHandleW(None)
                    .map_err(|e| format!("Getting module handle failed: {e}"))?;

                let wnd_class = WNDCLASSEXW {
                    cbSize: mem::size_of::<WNDCLASSEXW>() as u32,
                    hInstance: instance.into(),
                    lpszClassName: class_name,
                    lpfnWndProc: Some(Self::wnd_proc),
                    ..Default::default()
                };

                if RegisterClassExW(&raw const wnd_class) == 0 {
                    return Err(format!(
                        "Registering class failed: {}",
                        Error::last_os_error()
                    ));
                }

                let handle = CreateWindowExW(
                    WINDOW_EX_STYLE::default(),
                    class_name,
                    w!(""),
                    WINDOW_STYLE::default(),
                    0,
                    0,
                    0,
                    0,
                    None,
                    None,
                    instance,
                    None,
                )
                .map_err(|e| format!("Failed to create window: {e}"))?;

                if handle.0.is_null() {
                    Err(format!(
                        "Message only window creation failed: {}",
                        Error::last_os_error()
                    ))
                } else {
                    Ok(DummyWindow { handle })
                }
            }
        }
        extern "system" fn wnd_proc(
            hwnd: HWND,
            msg: u32,
            wparam: WPARAM,
            lparam: LPARAM,
        ) -> LRESULT {
            unsafe { DefWindowProcW(hwnd, msg, wparam, lparam) }
        }
    }

    impl Drop for DummyWindow {
        fn drop(&mut self) {
            unsafe {
                DestroyWindow(self.handle).unwrap();
            }
        }
    }

    pub fn pump_event_queue() -> bool {
        unsafe {
            let mut msg: MSG = std::mem::zeroed();
            let mut has_message = PeekMessageW(&raw mut msg, None, 0, 0, PM_REMOVE).as_bool();
            while msg.message != WM_QUIT && has_message {
                if !IsDialogMessageW(GetAncestor(msg.hwnd, GA_ROOT), &raw const msg).as_bool() {
                    let _ = TranslateMessage(&raw const msg);
                    let _ = DispatchMessageW(&raw const msg);
                }

                has_message = PeekMessageW(&raw mut msg, None, 0, 0, PM_REMOVE).as_bool();
            }

            msg.message == WM_QUIT
        }
    }
}
