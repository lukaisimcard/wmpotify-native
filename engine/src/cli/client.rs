use std::{
    collections::HashSet,
    fmt::Write as _,
    fs::{create_dir_all, remove_dir_all},
    io::Write,
    net::SocketAddr,
};

use anyhow::{Context as _, Result};
use rand::seq::SliceRandom;
use tokio::net::UdpSocket;
use tracing::Instrument;

use crate::{
    cli::Request,
    client::{AppClient, PlayerRequest},
    config::{self, get_cache_folder_path},
    state::{
        AlbumId, ArtistId, Context, ContextId, Id, PlayableId, Playback, PlaybackMetadata,
        PlaylistId, SharedState, TrackId,
    },
};
use rspotify::{
    model::LibraryId,
    prelude::{BaseClient, OAuthClient},
};

use super::{
    Command, Deserialize, EditAction, GetRequest, IdOrName, ItemId, ItemType, Key, PlaylistCommand,
    Response, Serialize, MAX_REQUEST_SIZE,
};

pub async fn start_socket(
    client: &AppClient,
    state: Option<&SharedState>,
    socket: Option<tokio::net::UdpSocket>,
) {
    let socket = if let Some(s) = socket {
        s
    } else {
        let configs = config::get_config();
        let port = configs.app_config.client_port;
        tracing::info!("Starting a client socket at 127.0.0.1:{port}");

        match tokio::net::UdpSocket::bind(("127.0.0.1", port)).await {
            Ok(socket) => socket,
            Err(err) => {
                tracing::warn!(
                    "Failed to create a client socket for handling CLI commands: {err:#}"
                );
                return;
            }
        }
    };

    // wmpotify-native: handle requests concurrently so a slow library fetch does not
    // block playback polling.
    let socket = std::sync::Arc::new(socket);
    let mut buf = vec![0; MAX_REQUEST_SIZE];

    loop {
        match socket.recv_from(&mut buf).await {
            Err(err) => tracing::warn!("Failed to receive from the socket: {err:#}"),
            Ok((n_bytes, dest_addr)) => {
                if n_bytes == 0 {
                    // received a connection request from the destination address
                    socket.send_to(&[], dest_addr).await.unwrap_or_default();
                    continue;
                }

                let req_buf = &buf[0..n_bytes];
                let request: Request = match serde_json::from_slice(req_buf) {
                    Ok(v) => v,
                    Err(err) => {
                        tracing::error!("Cannot deserialize the socket request: {err:#}");
                        continue;
                    }
                };

                let span = tracing::info_span!("socket_request", request = ?request, dest_addr = ?dest_addr);
                let client = client.clone();
                let state = state.cloned();
                let socket = socket.clone();
                tokio::spawn(
                    async move {
                        let response = match handle_socket_request(&client, state.as_ref(), request).await {
                            Err(err) => {
                                tracing::error!("Failed to handle socket request: {err:#}");
                                let msg = format!("Bad request: {err:#}");
                                Response::Err(msg.into_bytes())
                            }
                            Ok(data) => Response::Ok(data),
                        };
                        send_response(response, &socket, dest_addr)
                            .await
                            .unwrap_or_default();
                    }
                    .instrument(span),
                );
            }
        }
    }
}

async fn send_response(
    response: Response,
    socket: &UdpSocket,
    dest_addr: SocketAddr,
) -> Result<()> {
    // wmpotify-native wire format: one status byte (b'O' ok / b'E' error) followed by the
    // raw payload, split into large datagrams, then an empty datagram as terminator.
    let mut data = Vec::new();
    match response {
        Response::Ok(d) => {
            data.push(b'O');
            data.extend(d);
        }
        Response::Err(d) => {
            data.push(b'E');
            data.extend(d);
        }
    }
    for chunk in data.chunks(60000) {
        socket.send_to(chunk, dest_addr).await?;
    }
    socket.send_to(&[], dest_addr).await?;
    Ok(())
}

async fn current_playback(
    client: &AppClient,
    state: Option<&SharedState>,
) -> Result<Option<rspotify::model::CurrentPlaybackContext>> {
    // get current playback from the application's state, if exists, or by making an API request
    match state {
        Some(state) => Ok(state.player.read().current_playback()),
        None => client
            .current_playback2()
            .await
            .context("get current playback"),
    }
}

async fn handle_socket_request(
    client: &AppClient,
    state: Option<&SharedState>,
    request: super::Request,
) -> Result<Vec<u8>> {
    match request {
        Request::Get(GetRequest::Key(key)) => handle_get_key_request(client, state, key).await,
        Request::Get(GetRequest::Item(item_type, id_or_name)) => {
            handle_get_item_request(client, item_type, id_or_name).await
        }
        Request::Playback(command) => {
            handle_playback_request(client, state, command).await?;
            Ok(Vec::new())
        }
        Request::Connect(data) => {
            let id = match data {
                IdOrName::Id(id) => id,
                IdOrName::Name(name) => {
                    let devices = client.available_devices().await?;
                    match devices
                        .into_iter()
                        .find(|d| d.name == name)
                        .and_then(|d| d.id)
                    {
                        Some(id) => id,
                        None => {
                            anyhow::bail!("No device with name={name} found");
                        }
                    }
                }
            };

            client.transfer_playback(&id, None).await?;
            Ok(Vec::new())
        }
        Request::Like { unlike } => {
            let playback = current_playback(client, state).await?;

            // get currently playing track from the playback
            let track = match playback {
                None => None,
                Some(ref playback) => match playback.item {
                    Some(rspotify::model::PlayableItem::Track(ref track)) => Some(track),
                    _ => None,
                },
            };

            if let Some(id) = track.and_then(|t| t.id.clone()) {
                if unlike {
                    client.library_remove([LibraryId::Track(id)]).await?;
                } else {
                    client.library_add([LibraryId::Track(id)]).await?;
                }
            }

            Ok(Vec::new())
        }
        Request::Playlist(command) => {
            let resp = handle_playlist_request(client, command).await?;
            Ok(resp.into_bytes())
        }
        Request::Search { query } => {
            let resp = handle_search_request(client, query).await?;
            Ok(resp)
        }
        Request::Lyrics { id_or_name } => handle_lyrics_request(client, state, id_or_name).await,
        Request::LyricsSynced { id } => {
            let id = TrackId::from_id(id)?.into_static();
            let lines: Vec<(i64, String)> = match client.lyrics(id).await? {
                Some(l) => l.lines.into_iter().map(|(t, s)| (t.num_milliseconds(), s)).collect(),
                None => Vec::new(),
            };
            Ok(serde_json::to_vec(&lines)?)
        }
        Request::Vis => Ok(serde_json::to_vec(&vis_snapshot(state))?),
        Request::SaveTrack { id, save } => {
            let id = TrackId::from_id(id)?.into_static();
            if save {
                client.library_add([LibraryId::Track(id)]).await?;
            } else {
                client.library_remove([LibraryId::Track(id)]).await?;
            }
            Ok(Vec::new())
        }
        Request::ContainsTracks { ids } => {
            let mut out = Vec::new();
            for chunk in ids.chunks(40) {
                let lib = chunk
                    .iter()
                    .map(|i| TrackId::from_id(i.clone()).map(|t| LibraryId::Track(t.into_static())))
                    .collect::<Result<Vec<_>, _>>()?;
                out.extend(client.library_contains(lib).await?);
            }
            Ok(serde_json::to_vec(&out)?)
        }
        Request::Queue { uri } => {
            let id = TrackId::from_uri(&uri)?.into_static();
            client.add_item_to_queue(id.into(), None).await?;
            Ok(Vec::new())
        }
        Request::WebApi { method, path, query, body } => {
            let text = client.web_api(&method, &path, &query, body).await?;
            Ok(text.into_bytes())
        }
        Request::Radio { seed_uri } => {
            let tracks = client.radio_tracks(seed_uri).await?;
            Ok(serde_json::to_vec(&tracks)?)
        }
    }
}

async fn handle_get_key_request(
    client: &AppClient,
    state: Option<&SharedState>,
    key: Key,
) -> Result<Vec<u8>> {
    Ok(match key {
        Key::Playback => {
            let playback = current_playback(client, state).await?;
            #[cfg(feature = "streaming")]
            {
                // wmpotify-native: overlay the local player's live state when it is active.
                let n = crate::streaming::LOCAL_NOW.lock().clone();
                if n.active && n.item.is_some() {
                    let mut v = serde_json::to_value(&playback)?;
                    if !v.is_object() {
                        v = serde_json::json!({});
                    }
                    let pos = n.position_ms as u128
                        + if n.playing { n.at.map(|t| t.elapsed().as_millis()).unwrap_or(0) } else { 0 };
                    let configs = config::get_config();
                    let base_vol = v["device"]["volume_percent"].as_u64().unwrap_or(70);
                    let vol = n.volume.map(|x| (x as u64 * 100 + 32767) / 65535).unwrap_or(base_vol);
                    v["is_playing"] = serde_json::json!(n.playing);
                    v["progress_ms"] = serde_json::json!(pos as u64);
                    if let Some(sh) = n.shuffle {
                        v["shuffle_state"] = serde_json::json!(sh);
                    }
                    if n.repeat_track || n.repeat_ctx || v["repeat_state"].is_null() {
                        v["repeat_state"] = serde_json::json!(if n.repeat_track { "track" } else if n.repeat_ctx { "context" } else { "off" });
                    } else {
                        v["repeat_state"] = serde_json::json!("off");
                    }
                    v["device"] = serde_json::json!({
                        "id": client.local_device_id().await,
                        "name": configs.app_config.device.name,
                        "is_active": true,
                        "volume_percent": vol,
                    });
                    // keep the API's richer item (album id) when it is the same track
                    let same = v["item"]["id"].as_str().map(|s| s.rsplit(':').next().unwrap_or(s).to_string())
                        == n.item.as_ref().and_then(|i| i["id"].as_str().map(String::from));
                    if !same {
                        v["item"] = n.item.clone().unwrap_or_default();
                    }
                    return Ok(serde_json::to_vec(&v)?);
                }
            }
            serde_json::to_vec(&playback)?
        }
        Key::Devices => {
            let devices = client.available_devices().await?;
            serde_json::to_vec(&devices)?
        }
        Key::UserPlaylists => {
            let playlists = client.current_user_playlists().await?;
            serde_json::to_vec(&playlists)?
        }
        Key::UserLikedTracks => {
            let tracks = client.current_user_saved_tracks().await?;
            serde_json::to_vec(&tracks)?
        }
        Key::UserTopTracks => {
            let tracks = client.current_user_top_tracks().await?;
            serde_json::to_vec(&tracks)?
        }
        Key::UserSavedAlbums => {
            let albums = client.current_user_saved_albums().await?;
            serde_json::to_vec(&albums)?
        }
        Key::UserFollowedArtists => {
            let artists = client.current_user_followed_artists().await?;
            serde_json::to_vec(&artists)?
        }
        Key::Queue => {
            let queue = client.current_user_queue().await?;
            serde_json::to_vec(&queue)?
        }
    })
}

/// Get a Spotify item's ID from its `IdOrName` representation
async fn get_spotify_id(client: &AppClient, typ: ItemType, id_or_name: IdOrName) -> Result<ItemId> {
    // For `IdOrName::Name`, we search for the first item matching the name and return its Spotify id.
    // The item's id is then used to retrieve the item's data.

    let sid = match typ {
        ItemType::Playlist => match id_or_name {
            IdOrName::Id(id) => ItemId::Playlist(PlaylistId::from_id(id)?),
            IdOrName::Name(name) => {
                let results = client
                    .search_specific_type(&name, rspotify::model::SearchType::Playlist)
                    .await?;

                match results {
                    rspotify::model::SearchResult::Playlists(page) => {
                        if page.items.is_empty() {
                            anyhow::bail!("Cannot find playlist with name='{name}'");
                        }
                        ItemId::Playlist(page.items[0].id.clone())
                    }
                    _ => unreachable!(),
                }
            }
        },
        ItemType::Album => match id_or_name {
            IdOrName::Id(id) => ItemId::Album(AlbumId::from_id(id)?),
            IdOrName::Name(name) => {
                let results = client
                    .search_specific_type(&name, rspotify::model::SearchType::Album)
                    .await?;

                match results {
                    rspotify::model::SearchResult::Albums(page) => {
                        if !page.items.is_empty() && page.items[0].id.is_some() {
                            ItemId::Album(page.items[0].id.clone().unwrap())
                        } else {
                            anyhow::bail!("Cannot find album with name='{name}'");
                        }
                    }
                    _ => unreachable!(),
                }
            }
        },
        ItemType::Artist => match id_or_name {
            IdOrName::Id(id) => ItemId::Artist(ArtistId::from_id(id)?),
            IdOrName::Name(name) => {
                let results = client
                    .search_specific_type(&name, rspotify::model::SearchType::Artist)
                    .await?;

                match results {
                    rspotify::model::SearchResult::Artists(page) => {
                        if page.items.is_empty() {
                            anyhow::bail!("Cannot find artist with name='{name}'");
                        }
                        ItemId::Artist(page.items[0].id.clone())
                    }
                    _ => unreachable!(),
                }
            }
        },
        ItemType::Track => match id_or_name {
            IdOrName::Id(id) => ItemId::Track(TrackId::from_id(id)?),
            IdOrName::Name(name) => {
                let results = client
                    .search_specific_type(&name, rspotify::model::SearchType::Track)
                    .await?;

                match results {
                    rspotify::model::SearchResult::Tracks(page) => {
                        if !page.items.is_empty() && page.items[0].id.is_some() {
                            ItemId::Track(page.items[0].id.clone().unwrap())
                        } else {
                            anyhow::bail!("Cannot find track with name='{name}'");
                        }
                    }
                    _ => unreachable!(),
                }
            }
        },
    };

    Ok(sid)
}

async fn handle_get_item_request(
    client: &AppClient,
    item_type: ItemType,
    id_or_name: IdOrName,
) -> Result<Vec<u8>> {
    let sid = get_spotify_id(client, item_type, id_or_name).await?;
    Ok(match sid {
        ItemId::Playlist(id) => serde_json::to_vec(&client.playlist_context(id).await?)?,
        ItemId::Album(id) => serde_json::to_vec(&client.album_context(id).await?)?,
        ItemId::Artist(id) => serde_json::to_vec(&client.artist_context(id).await?)?,
        ItemId::Track(id) => serde_json::to_vec(&client.track(id).await?)?,
    })
}

async fn handle_search_request(client: &AppClient, query: String) -> Result<Vec<u8>> {
    let search_result = client.search(&query).await?;

    Ok(serde_json::to_vec(&search_result)?)
}

async fn handle_playback_request(
    client: &AppClient,
    state: Option<&SharedState>,
    command: Command,
) -> Result<()> {
    // wmpotify-native: the user asked for playback, so the startup pause
    // (pause_on_startup) must leave it alone
    #[cfg(feature = "streaming")]
    if !matches!(command, Command::Volume { .. } | Command::SetShuffle(_)) {
        crate::streaming::USER_STARTED_PLAYBACK.store(true, std::sync::atomic::Ordering::SeqCst);
    }
    let playback = if let Some(state) = state {
        state.player.read().buffered_playback.clone()
    } else {
        let playback = client.current_playback2().await?;
        playback.as_ref().map(PlaybackMetadata::from_playback)
    };

    // wmpotify-native: drive the local Connect player directly when it is (or should be)
    // the active device. This needs no Web API call, so it is instant and not rate limited.
    #[cfg(feature = "streaming")]
    {
        let local_id = client.local_device_id().await;
        let local_active = playback
            .as_ref()
            .and_then(|p| p.device_id.as_deref())
            .is_some_and(|id| id == local_id)
            || crate::streaming::LOCAL_NOW.lock().active;
        if let Some(res) = local_playback(client, playback.as_ref(), &command, local_active).await {
            res?;
            if let Some(state) = state {
                client.update_playback_non_blocking(state);
            }
            return Ok(());
        }
    }

    // another device is playing: set shuffle there through the Web API
    if let Command::SetShuffle(on) = command {
        client
            .web_api("PUT", "me/player/shuffle", &[("state".into(), on.to_string())], None)
            .await?;
        return Ok(());
    }

    let player_request = match command {
        Command::StartRadio(item_type, id_or_name) => {
            let sid = get_spotify_id(client, item_type, id_or_name).await?;
            let tracks = client.radio_tracks(sid.uri()).await?;

            PlayerRequest::StartPlayback(
                Playback::URIs(tracks.into_iter().map(|t| t.id.into()).collect(), None),
                None,
            )
        }
        Command::StartLikedTracks { limit, random } => {
            // get a list of liked tracks' ids
            let mut ids: Vec<PlayableId> = if let Some(state) = state {
                state
                    .data
                    .read()
                    .user_data
                    .saved_tracks
                    .values()
                    .map(|t| t.id.clone().into())
                    .collect()
            } else {
                client
                    .current_user_saved_tracks()
                    .await?
                    .into_iter()
                    .map(|t| t.id.into())
                    .collect()
            };

            if random {
                let mut rng = rand::rng();
                ids.shuffle(&mut rng);
            }

            ids.truncate(limit);

            PlayerRequest::StartPlayback(Playback::URIs(ids, None), None)
        }
        Command::StartContext {
            context_type,
            id_or_name,
            shuffle,
            offset_uri,
        } => {
            let sid = get_spotify_id(client, context_type.into(), id_or_name).await?;
            let context_id = match sid {
                ItemId::Playlist(id) => ContextId::Playlist(id),
                ItemId::Album(id) => ContextId::Album(id),
                ItemId::Artist(id) => ContextId::Artist(id),
                ItemId::Track(_) => unreachable!(),
            };

            PlayerRequest::StartPlayback(
                Playback::Context(context_id, offset_uri.map(rspotify::model::Offset::Uri)),
                Some(shuffle),
            )
        }
        Command::StartUris { uris, offset_uri, .. } => {
            let ids = uris
                .iter()
                .map(|u| TrackId::from_uri(u).map(|t| t.into_static().into()))
                .collect::<Result<Vec<PlayableId>, _>>()?;
            PlayerRequest::StartPlayback(
                Playback::URIs(ids, offset_uri.map(rspotify::model::Offset::Uri)),
                None,
            )
        }
        Command::SeekTo(ms) => {
            PlayerRequest::SeekTrack(chrono::Duration::try_milliseconds(ms.max(0)).unwrap())
        }
        Command::StartTrack(id_or_name) => {
            let ItemId::Track(id) = get_spotify_id(client, ItemType::Track, id_or_name).await?
            else {
                anyhow::bail!("Unable to get track id")
            };

            let track = client.track(id).await?;
            PlayerRequest::StartPlayback(Playback::URIs(vec![track.id.into()], None), None)
        }
        Command::PlayPause => PlayerRequest::ResumePause,
        Command::Play => PlayerRequest::Resume,
        Command::Pause => PlayerRequest::Pause,
        Command::Next => PlayerRequest::NextTrack,
        Command::Previous => PlayerRequest::PreviousTrack,
        Command::Shuffle => PlayerRequest::Shuffle,
        Command::SetShuffle(_) => unreachable!("handled above"),
        Command::Repeat => PlayerRequest::Repeat,
        Command::Volume { percent, is_offset } => {
            let volume = playback
                .as_ref()
                .context("no active playback found!")?
                .volume
                .context("playback has no volume!")?;
            let percent = if is_offset {
                std::cmp::max(0, (volume as i8) + percent)
            } else {
                percent
            };
            PlayerRequest::Volume(percent.try_into()?)
        }
        Command::Seek(position_offset_ms) => {
            // Playback's progress cannot be computed trivially without knowing the `playback` variable in
            // the function scope is from the application's state (cached) or the `current_playback` API.
            // Therefore, we need to make an additional API request to get the playback's progress.
            let progress = client
                .current_playback2()
                .await?
                .context("no active playback found!")?
                .progress
                .context("playback has no progress!")?;
            PlayerRequest::SeekTrack(
                progress + chrono::Duration::try_milliseconds(position_offset_ms).unwrap(),
            )
        }
    };

    if let Some(state) = state {
        // A non-null application's state indicates there is a running application instance.
        // To reduce the latency of the CLI command, the player request is handled asynchronously
        // knowing that the application will outlive the asynchronous task.
        tokio::task::spawn({
            let client = client.clone();
            let state = state.clone();
            async move {
                match client.handle_player_request(player_request, playback).await {
                    Ok(playback) => {
                        // update application's states
                        state.player.write().buffered_playback = playback;
                        client.update_playback_non_blocking(&state);
                    }
                    Err(err) => {
                        tracing::warn!(
                            "Failed to handle a player request for playback CLI command: {err:#}"
                        );
                    }
                }
            }
        });
    } else {
        // Handles the player request synchronously
        client
            .handle_player_request(player_request, playback)
            .await?;
    }
    Ok(())
}

async fn handle_playlist_request(client: &AppClient, command: PlaylistCommand) -> Result<String> {
    let uid = client.current_user().await?.id;

    match command {
        PlaylistCommand::New {
            name,
            public,
            collab,
            description,
        } => {
            let resp = client
                .user_playlist_create(
                    uid,
                    name.as_str(),
                    Some(public),
                    Some(collab),
                    Some(description.as_str()),
                )
                .await?;
            Ok(format!(
                "Playlist '{}' with id '{}' was created.",
                resp.name, resp.id
            ))
        }
        PlaylistCommand::Delete { id } => {
            let following = client
                .library_contains([LibraryId::Playlist(id.clone())])
                .await
                .context(format!("Could not find playlist '{}'", id.id()))?
                .pop()
                .unwrap();

            // Won't delete if not following
            if following {
                client
                    .library_remove([LibraryId::Playlist(id.clone())])
                    .await?;
                Ok(format!("Playlist '{id}' was deleted/unfollowed"))
            } else {
                Ok(format!(
                    "Playlist '{id}' was not followed by the user, nothing to be done.",
                ))
            }
        }
        PlaylistCommand::List => {
            let resp = client.current_user_playlists().await?;

            let mut out = String::new();
            for pl in resp {
                writeln!(out, "{}: {}", pl.id.id(), pl.name).unwrap();
            }
            out = out.trim().to_string();

            Ok(out)
        }
        PlaylistCommand::Import {
            from: import_from,
            to: import_to,
            delete,
        } => playlist_import(client, import_from, import_to, delete).await,
        PlaylistCommand::Fork { id } => {
            let from = client
                .playlist(id.clone(), None, None)
                .await
                .context(format!("Cannot import from {}.", id.id()))?;
            let from_desc = from.description.unwrap_or_default();

            let to = client
                .user_playlist_create(
                    uid,
                    &from.name,
                    from.public,
                    Some(from.collaborative),
                    Some(from_desc.as_str()),
                )
                .await?;

            let mut result = format!(
                "Forked {}.\nNew playlist: {}:{}\n",
                id.id(),
                to.id.id(),
                to.name
            );

            result += &playlist_import(client, id, to.id, false).await?;

            Ok(result)
        }
        PlaylistCommand::Sync { id, delete } => {
            // Get import dir/file
            let imports_dir = get_cache_folder_path()?.join("imports");

            let mut result = String::new();

            // Iterate through the playlist `imports` folder in the cache folder to
            // get all playlists' import data represented as subdirectories with `import_to` name.
            // Inside each `import_to` subdirectory, an import `import_from -> import_to`
            // data is represented as a file with `import_from` name.
            for dir in imports_dir.read_dir()? {
                let to_dir = dir?.path();
                let to_id = PlaylistId::from_id(to_dir.file_name().unwrap().to_str().unwrap())?;

                // If a playlist id is specified, only consider sync imports of that playlist
                if let Some(id) = &id {
                    if to_id != *id {
                        continue;
                    }
                }

                let pl_follow = client
                    .library_contains([LibraryId::Playlist(to_id.as_ref())])
                    .await?
                    .pop()
                    .unwrap();

                if pl_follow {
                    for i in to_dir.read_dir()? {
                        let from_id =
                            PlaylistId::from_id(i?.file_name().to_str().unwrap().to_owned())?;
                        result +=
                            &playlist_import(client, from_id, to_id.clone_static(), delete).await?;
                        result += "\n";
                    }
                } else {
                    remove_dir_all(&to_dir)?;
                    writeln!(result, "Not following playlist '{}'. Deleted its import data in the cache folder...", to_id.id()).unwrap();
                }
            }

            Ok(result)
        }
        PlaylistCommand::Edit {
            playlist_id,
            action,
            track_id,
            album_id,
        } => match action {
            EditAction::Add => {
                if let Some(track_id) = track_id {
                    client
                        .playlist_add_items(
                            playlist_id.clone(),
                            [rspotify::model::PlayableId::Track(track_id.as_ref())],
                            None,
                        )
                        .await?;
                    Ok(format!(
                        "Track '{}' added to playlist '{}'",
                        track_id.id(),
                        playlist_id.id()
                    ))
                } else if let Some(album_id) = album_id {
                    let album = client.album(album_id, None).await?;
                    let track_ids: Vec<rspotify::model::PlayableId> = album
                        .tracks
                        .items
                        .into_iter()
                        .filter_map(|t| t.id.map(rspotify::model::PlayableId::Track))
                        .collect();
                    let track_count = track_ids.len();

                    if !track_ids.is_empty() {
                        client
                            .playlist_add_items(playlist_id.clone(), track_ids, None)
                            .await?;
                    }

                    Ok(format!(
                        "Album '{}' ({} tracks) added to playlist '{}'",
                        album.name,
                        track_count,
                        playlist_id.id()
                    ))
                } else {
                    anyhow::bail!("Either track_id or album_id must be provided")
                }
            }
            EditAction::Delete => {
                if let Some(track_id) = track_id {
                    client
                        .playlist_remove_all_occurrences_of_items(
                            playlist_id.clone(),
                            [rspotify::model::PlayableId::Track(track_id.as_ref())],
                            None,
                        )
                        .await?;
                    Ok(format!(
                        "Track '{}' removed from playlist '{}'",
                        track_id.id(),
                        playlist_id.id()
                    ))
                } else if let Some(album_id) = album_id {
                    let album = client.album(album_id, None).await?;
                    let track_ids: Vec<rspotify::model::PlayableId> = album
                        .tracks
                        .items
                        .into_iter()
                        .filter_map(|t| t.id.map(rspotify::model::PlayableId::Track))
                        .collect();
                    let track_count = track_ids.len();

                    if !track_ids.is_empty() {
                        client
                            .playlist_remove_all_occurrences_of_items(
                                playlist_id.clone(),
                                track_ids,
                                None,
                            )
                            .await?;
                    }

                    Ok(format!(
                        "Album '{}' ({} tracks) removed from playlist '{}'",
                        album.name,
                        track_count,
                        playlist_id.id()
                    ))
                } else {
                    anyhow::bail!("Either track_id or album_id must be provided")
                }
            }
        },
    }
}

const TRACK_BUFFER_CAP: usize = 100;

/// Imports a playlist into another playlist.
///
/// All tracks from the `import_from` playlist are added to the `import_to` playlist if they are not in there already.
///
/// The state of `import_from` playlist is stored into a cache file to add/delete the differed tracks between
/// subsequent imports of the same two playlists.
async fn playlist_import(
    client: &AppClient,
    import_from: PlaylistId<'static>,
    import_to: PlaylistId<'static>,
    delete: bool,
) -> Result<String> {
    #[derive(Clone, PartialEq, Eq, Hash, Deserialize, Serialize)]
    struct TrackData {
        id: TrackId<'static>,
        name: String,
    }
    // Get playlists' info
    let (from_tracks, from_name) = match client.playlist_context(import_from.clone()).await? {
        Context::Playlist { tracks, playlist } => (
            tracks.into_iter().map(|t| TrackData {
                id: t.id,
                name: t.name,
            }),
            playlist.name,
        ),
        _ => unreachable!(),
    };
    let (to_tracks, to_name) = match client.playlist_context(import_to.clone()).await? {
        Context::Playlist { tracks, playlist } => (
            tracks.into_iter().map(|t| TrackData {
                id: t.id,
                name: t.name,
            }),
            playlist.name,
        ),
        _ => unreachable!(),
    };

    // Get import dir/file
    let cache_dir = get_cache_folder_path()?;
    let imports_dir = cache_dir.join("imports");
    let to_dir = imports_dir.join(import_to.id());
    let from_file = to_dir.join(import_from.id());

    if !to_dir.exists() {
        create_dir_all(to_dir)?;
    }
    // Construct hash sets of the playlists' track IDs
    let to_hash_set: HashSet<TrackData> = to_tracks.collect::<HashSet<_>>();
    let from_hash_set: HashSet<TrackData> = from_tracks.collect::<HashSet<_>>();

    let mut new_tracks_hash_set = &from_hash_set - &to_hash_set;

    let mut result = String::new();
    writeln!(
        result,
        "Importing from {}:{} to {}:{}...",
        import_from.id(),
        from_name,
        import_to.id(),
        to_name
    )
    .unwrap();

    let mut track_buff = Vec::new();
    if from_file.exists() {
        let hash_set_bytes = std::fs::read(&from_file).context(format!(
            "Read cached playlist import data from {}",
            from_file.display()
        ))?;
        std::fs::remove_file(&from_file)?;
        let old_from_hash_set: HashSet<TrackData> =
            serde_json::from_slice(&hash_set_bytes).context("Deserialize playlist import data")?;

        // Only consider new tracks that were not included in the previous import.
        new_tracks_hash_set = &new_tracks_hash_set - &old_from_hash_set;

        // If `delete` option is specified, delete previously imported tracks that are not in the current `from` playlist
        let deleted_hash_set = &old_from_hash_set - &from_hash_set;
        if delete {
            for t in &deleted_hash_set {
                track_buff.push(PlayableId::Track(t.id.as_ref()));

                if track_buff.len() == TRACK_BUFFER_CAP {
                    client
                        .playlist_remove_all_occurrences_of_items(
                            import_to.as_ref(),
                            track_buff,
                            None,
                        )
                        .await?;
                    track_buff = Vec::new();
                }
            }

            if !track_buff.is_empty() {
                client
                    .playlist_remove_all_occurrences_of_items(import_to.as_ref(), track_buff, None)
                    .await?;
            }
            writeln!(result, "Tracks deleted from {from_name}: \n").unwrap();
        } else {
            writeln!(
                result,
                "Tracks that are no longer in {from_name} since last import: "
            )
            .unwrap();
        }

        for t in &deleted_hash_set {
            writeln!(result, "    {}: {}", t.id.id(), t.name).unwrap();
        }
    }

    writeln!(result, "New tracks imported to {to_name}: ").unwrap();

    track_buff = Vec::new();
    for t in &new_tracks_hash_set {
        track_buff.push(PlayableId::Track(t.id.as_ref()));

        if track_buff.len() == TRACK_BUFFER_CAP {
            client
                .playlist_add_items(import_to.as_ref(), track_buff, None)
                .await?;
            track_buff = Vec::new();
        }

        writeln!(result, "    {}: {}", t.id.id(), t.name).unwrap();
    }

    if !track_buff.is_empty() {
        client
            .playlist_add_items(import_to.as_ref(), track_buff, None)
            .await?;
    }

    // Create a new cache file storing the latest import data
    let mut f = std::fs::OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .open(&from_file)?;
    let hash_set_bytes =
        serde_json::to_vec(&from_hash_set).context("Serialize new playlist import data")?;
    f.write_all(&hash_set_bytes).context(format!(
        "Save new playlist import data into a cache file {}",
        from_file.display()
    ))?;

    Ok(result)
}

async fn handle_lyrics_request(
    client: &AppClient,
    state: Option<&SharedState>,
    id_or_name: Option<IdOrName>,
) -> Result<Vec<u8>> {
    let track_id = if let Some(id_or_name) = id_or_name {
        let ItemId::Track(id) = get_spotify_id(client, ItemType::Track, id_or_name).await? else {
            anyhow::bail!("Unable to get track ID")
        };
        id
    } else {
        let playback = current_playback(client, state).await?;
        match playback {
            Some(ref p) => match p.item {
                Some(rspotify::model::PlayableItem::Track(ref t)) => {
                    t.id.as_ref().context("Track has no ID")?.clone_static()
                }
                _ => anyhow::bail!("No track currently playing"),
            },
            None => anyhow::bail!("No active playback"),
        }
    };

    let track = client.track(track_id.clone()).await?;
    let lyrics = client.lyrics(track_id).await?;

    let mut output = format!(
        "{} - {}\n\n",
        track.name,
        track
            .artists
            .iter()
            .map(|a| a.name.as_str())
            .collect::<Vec<_>>()
            .join(", ")
    );

    match lyrics {
        Some(lyrics) => {
            for (_, line) in &lyrics.lines {
                output.push_str(line);
                output.push('\n');
            }
        }
        None => output.push_str("Lyrics not found"),
    }

    Ok(output.into_bytes())
}

/// wmpotify-native: current visualizer bars (normalised 0..1, 64 bands).
#[derive(Serialize)]
struct VisSnapshot {
    active: bool,
    bands: Vec<f32>,
}

fn vis_snapshot(state: Option<&SharedState>) -> VisSnapshot {
    #[cfg(feature = "streaming")]
    if let Some(bands) = state.and_then(|s| s.vis_bands.as_ref()) {
        use crate::ui::streaming::{decay_for_elapsed, peak_decay_for_elapsed};
        let g = bands.lock();
        let el = g.updated_at.elapsed();
        let d = decay_for_elapsed(el);
        let peak = (g.peak_envelope * peak_decay_for_elapsed(el)).max(1e-6);
        let vals: Vec<f32> = g
            .values
            .chunks(2)
            .map(|c| ((c.iter().copied().fold(0.0_f32, f32::max) * d) / peak).clamp(0.0, 1.0))
            .collect();
        return VisSnapshot { active: g.is_active, bands: vals };
    }
    let _ = state;
    VisSnapshot { active: false, bands: Vec::new() }
}

/// wmpotify-native: handle a playback command on the local Connect player.
/// Returns `None` when the command should go through the Web API instead.
#[cfg(feature = "streaming")]
async fn local_playback(
    client: &AppClient,
    playback: Option<&PlaybackMetadata>,
    command: &Command,
    local_active: bool,
) -> Option<Result<()>> {
    use librespot_connect::{LoadContextOptions, LoadRequest, LoadRequestOptions, Options, PlayingTrack};
    use rspotify::model::RepeatState;

    let n = crate::streaming::LOCAL_NOW.lock().clone();
    let shuffle_now = n.shuffle.unwrap_or_else(|| playback.is_some_and(|p| p.shuffle_state));
    let start = |ctx: Option<String>, uris: Vec<String>, offset: Option<String>, shuffle: bool, seek_to: u32, play: bool| {
        let opts = LoadRequestOptions {
            start_playing: play,
            seek_to,
            context_options: Some(LoadContextOptions::Options(Options { shuffle, repeat: false, repeat_track: false })),
            playing_track: offset.map(PlayingTrack::Uri),
        };
        match ctx {
            Some(uri) => LoadRequest::from_context_uri(uri, opts),
            None => LoadRequest::from_tracks(uris, opts),
        }
    };

    let res = match command {
        Command::StartContext { context_type, id_or_name: IdOrName::Id(id), shuffle, offset_uri } => {
            let typ = match context_type {
                super::ContextType::Playlist => "playlist",
                super::ContextType::Album => "album",
                super::ContextType::Artist => "artist",
            };
            let req = start(Some(format!("spotify:{typ}:{id}")), Vec::new(), offset_uri.clone(), *shuffle, 0, true);
            client.with_spirc(|s| {
                if !local_active {
                    s.activate()?;
                }
                s.load(req)
            })?
        }
        Command::StartUris { uris, offset_uri, seek_ms, paused } => {
            let req = start(None, uris.clone(), offset_uri.clone(), shuffle_now, *seek_ms, !*paused);
            client.with_spirc(|s| {
                if !local_active {
                    s.activate()?;
                }
                s.load(req)
            })?
        }
        _ if !local_active => return None,
        Command::PlayPause => client.with_spirc(|s| s.play_pause())?,
        Command::Play => client.with_spirc(|s| s.play())?,
        Command::Pause => client.with_spirc(|s| s.pause())?,
        Command::Next => client.with_spirc(|s| s.next())?,
        Command::Previous => client.with_spirc(|s| s.prev())?,
        Command::Shuffle => client.with_spirc(|s| s.shuffle(!shuffle_now))?,
        Command::SetShuffle(on) => client.with_spirc(|s| s.shuffle(*on))?,
        Command::Repeat => {
            let cur = if n.repeat_track {
                RepeatState::Track
            } else if n.repeat_ctx {
                RepeatState::Context
            } else {
                playback.map(|p| p.repeat_state).unwrap_or(RepeatState::Off)
            };
            client.with_spirc(|s| match cur {
                RepeatState::Off => s.repeat(true),
                RepeatState::Context => s.repeat_track(true),
                RepeatState::Track => s.repeat_track(false).and_then(|_| s.repeat(false)),
            })?
        }
        Command::Volume { percent, is_offset: false } => {
            let v = (*percent).clamp(0, 100) as u32;
            client.with_spirc(|s| s.set_volume((v * 65535 / 100) as u16))?
        }
        Command::SeekTo(ms) => client.with_spirc(|s| s.set_position_ms((*ms).max(0) as u32))?,
        _ => return None,
    };
    Some(res.map_err(|e| anyhow::anyhow!("local player: {e}")))
}
