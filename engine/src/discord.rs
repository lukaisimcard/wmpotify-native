//! wmpotify-native: Discord Rich Presence.
//!
//! Shows the song that the integrated player is playing on the user's Discord
//! profile: cover art, title, artist and a progress bar. Talks to the Discord
//! desktop app over its local IPC socket; nothing is sent anywhere else.
//! Paused or stopped: the presence is cleared.
//! The app turns it off by creating `discord-off` in the config folder.
//! The Discord application id is built in (WMPOTIFY_DISCORD_APP_ID at build
//! time) or read from `discord-app-id` in the config folder.
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use serde_json::{json, Value};

/// Discord application ("wmpotify-native") the presence belongs to.
/// Its name is what Discord shows after "Listening to".
const BUILT_IN_APP_ID: &str = match option_env!("WMPOTIFY_DISCORD_APP_ID") {
    Some(id) => id,
    None => "1588234764362719387",
};

/// Discord's IPC endpoint: a Unix socket, or a named pipe on Windows.
#[cfg(unix)]
type Stream = std::os::unix::net::UnixStream;
#[cfg(windows)]
type Stream = std::fs::File;

#[cfg(unix)]
fn open(p: &Path) -> std::io::Result<Stream> {
    let s = Stream::connect(p)?;
    let _ = s.set_read_timeout(Some(Duration::from_secs(3)));
    let _ = s.set_write_timeout(Some(Duration::from_secs(3)));
    Ok(s)
}

#[cfg(windows)]
fn open(p: &Path) -> std::io::Result<Stream> {
    std::fs::OpenOptions::new().read(true).write(true).open(p)
}

#[cfg(windows)]
fn socket_candidates() -> Vec<PathBuf> {
    (0..10).map(|i| PathBuf::from(format!(r"\\.\pipe\discord-ipc-{i}"))).collect()
}

#[cfg(unix)]
fn socket_candidates() -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    for var in ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"] {
        if let Ok(d) = std::env::var(var) {
            if !d.is_empty() {
                dirs.push(PathBuf::from(d));
            }
        }
    }
    dirs.push(PathBuf::from("/tmp"));
    let mut out = Vec::new();
    for d in dirs {
        // native, Flatpak (Discord, Vesktop) and Snap installs
        for sub in [
            "",
            "app/com.discordapp.Discord",
            "app/com.discordapp.DiscordCanary",
            "app/dev.vencord.Vesktop",
            ".flatpak/dev.vencord.Vesktop/xdg-run",
            "snap.discord",
        ] {
            for i in 0..10 {
                out.push(d.join(sub).join(format!("discord-ipc-{i}")));
            }
        }
    }
    out
}

struct Ipc {
    sock: Stream,
}

impl Ipc {
    fn connect(app_id: &str) -> Option<Self> {
        for p in socket_candidates() {
            if let Ok(sock) = open(&p) {
                let mut ipc = Ipc { sock };
                if ipc.send(0, &json!({ "v": 1, "client_id": app_id })).is_ok()
                    && ipc.recv().is_ok_and(|v| v["evt"] == "READY")
                {
                    tracing::info!("Discord presence connected via {}", p.display());
                    return Some(ipc);
                }
            }
        }
        None
    }

    fn send(&mut self, op: u32, payload: &Value) -> std::io::Result<()> {
        let body = payload.to_string();
        let mut buf = Vec::with_capacity(8 + body.len());
        buf.extend_from_slice(&op.to_le_bytes());
        buf.extend_from_slice(&(body.len() as u32).to_le_bytes());
        buf.extend_from_slice(body.as_bytes());
        self.sock.write_all(&buf)
    }

    fn recv(&mut self) -> std::io::Result<Value> {
        let mut head = [0u8; 8];
        self.sock.read_exact(&mut head)?;
        let len = u32::from_le_bytes([head[4], head[5], head[6], head[7]]) as usize;
        let mut body = vec![0u8; len.min(1 << 20)];
        self.sock.read_exact(&mut body)?;
        Ok(serde_json::from_slice(&body).unwrap_or(Value::Null))
    }

    fn set_activity(&mut self, activity: Value) -> std::io::Result<()> {
        let nonce = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_nanos();
        self.send(
            1,
            &json!({
                "cmd": "SET_ACTIVITY",
                "args": { "pid": std::process::id(), "activity": activity },
                "nonce": nonce.to_string(),
            }),
        )?;
        let reply = self.recv()?;
        if reply["evt"] == "ERROR" {
            tracing::warn!("Discord presence: {}", reply["data"]);
        }
        Ok(())
    }
}

fn now_ms() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as i64
}

/// Discord wants 2..128 characters per text field.
fn field(s: &str) -> String {
    let mut s: String = s.chars().take(128).collect();
    while s.chars().count() < 2 {
        s.push(' ');
    }
    s
}

fn activity_for(item: &Value, pos_ms: u64) -> Value {
    let title = item["name"].as_str().unwrap_or("Unknown");
    let artists = item["artists"]
        .as_array()
        .map(|a| a.iter().filter_map(|x| x["name"].as_str()).collect::<Vec<_>>().join(", "))
        .unwrap_or_default();
    let album = item["album"]["name"].as_str().unwrap_or_default();
    let cover = item["album"]["images"]
        .as_array()
        .and_then(|v| v.first())
        .and_then(|c| c["url"].as_str())
        .unwrap_or_default();
    let duration = item["duration_ms"].as_i64().unwrap_or(0);
    let start = now_ms() - pos_ms as i64;

    let mut a = json!({
        "type": 2,                    // "Listening to"
        "status_display_type": 2,     // member list: "Listening to <title>"
        "details": field(title),
        "state": field(&artists),
        "timestamps": { "start": start, "end": start + duration },
        "instance": false,
    });
    if !cover.is_empty() {
        a["assets"] = json!({ "large_image": cover, "large_text": field(album) });
    }
    if let Some(url) = item["external_urls"]["spotify"].as_str() {
        a["details_url"] = json!(url);
    }
    a
}

/// Runs forever on its own thread.
pub fn run(config_folder: PathBuf) {
    let app_id = std::fs::read_to_string(config_folder.join("discord-app-id"))
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty() && s.chars().all(|c| c.is_ascii_digit()))
        .unwrap_or_else(|| BUILT_IN_APP_ID.to_string());
    if app_id.is_empty() {
        tracing::info!("Discord presence: no application id, disabled");
        return;
    }
    let off_flag = config_folder.join("discord-off");
    let mut ipc: Option<Ipc> = None;
    let mut next_try = Instant::now();
    // what Discord currently shows: (track id, playing, start time)
    let mut shown: Option<(String, i64)> = None;
    let mut cleared = true;

    loop {
        std::thread::sleep(Duration::from_secs(1));
        let enabled = !Path::new(&off_flag).exists();

        let n = crate::streaming::LOCAL_NOW.lock().clone();
        let want = if enabled && n.active && n.playing { n.item.clone() } else { None };

        if want.is_none() && cleared {
            continue;
        }
        if ipc.is_none() {
            if Instant::now() < next_try {
                continue;
            }
            ipc = Ipc::connect(&app_id);
            if ipc.is_none() {
                next_try = Instant::now() + Duration::from_secs(15);
                continue;
            }
            shown = None;
        }
        let conn = ipc.as_mut().expect("connected");

        let result = match want {
            Some(item) => {
                let mut pos = u64::from(n.position_ms);
                if let Some(at) = n.at {
                    pos += at.elapsed().as_millis() as u64;
                }
                let id = item["id"].as_str().unwrap_or_default().to_string();
                let start = now_ms() - pos as i64;
                // update on a new track, or when the position jumped (seek)
                let stale = match &shown {
                    Some((sid, sstart)) => *sid != id || (start - sstart).abs() > 2500,
                    None => true,
                };
                if stale {
                    cleared = false;
                    shown = Some((id, start));
                    conn.set_activity(activity_for(&item, pos))
                } else {
                    Ok(())
                }
            }
            None => {
                shown = None;
                cleared = true;
                conn.set_activity(Value::Null)
            }
        };
        if result.is_err() {
            // Discord closed: retry later
            ipc = None;
            shown = None;
            next_try = Instant::now() + Duration::from_secs(15);
        }
    }
}
