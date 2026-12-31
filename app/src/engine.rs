//! Talks to the playback engine (a patched spotify_player running as a daemon)
//! over its local UDP socket, and starts or signs in the engine when needed.
use std::net::UdpSocket;
use std::os::fd::AsRawFd;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::time::Duration;

pub const PORT: u16 = 8787;

fn home() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| "/tmp".into()))
}

fn xdg(var: &str, fallback: &str) -> PathBuf {
    match std::env::var(var) {
        Ok(v) if !v.is_empty() => PathBuf::from(v),
        _ => home().join(fallback),
    }
}

/// Small config files: $XDG_CONFIG_HOME/wmpotify-native
pub fn app_config_dir() -> PathBuf {
    xdg("XDG_CONFIG_HOME", ".config").join("wmpotify-native")
}

/// Engine config (spotify_player app.toml)
pub fn config_dir() -> PathBuf {
    app_config_dir().join("engine")
}

/// Data: engine cache, sign-in, images and the downloaded skin.
/// $WMPOTIFY_NATIVE_DATA if set, else $XDG_DATA_HOME/wmpotify-native.
pub fn data_dir() -> PathBuf {
    match std::env::var("WMPOTIFY_NATIVE_DATA") {
        Ok(d) if !d.is_empty() => PathBuf::from(d),
        _ => xdg("XDG_DATA_HOME", ".local/share").join("wmpotify-native"),
    }
}

/// One-time move from the pre-release "glassplayer" folders: copies the old
/// settings so sign-in and preferences carry over. The old folder is kept.
pub fn migrate_old_config() {
    let old = xdg("XDG_CONFIG_HOME", ".config").join("glassplayer");
    let new = app_config_dir();
    if new.exists() || !old.is_dir() {
        return;
    }
    let _ = Command::new("cp").arg("-a").arg(&old).arg(&new).status();
    let conf = new.join("glassplayer.conf");
    if conf.exists() {
        let _ = std::fs::rename(&conf, new.join("wmpotify-native.conf"));
    }
}

pub fn cache_dir() -> PathBuf {
    data_dir().join("engine-cache")
}

pub fn image_cache_dir() -> PathBuf {
    data_dir().join("images")
}

/// The engine binary: next to our own binary first, then the install folder.
pub fn engine_bin() -> PathBuf {
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let p = dir.join("wmpotify-native-engine");
            if p.exists() {
                return p;
            }
        }
    }
    data_dir().join("bin/wmpotify-native-engine")
}

const APP_TOML: &str = r#"# Written by wmpotify-native. Settings for its playback engine (spotify_player).
client_port = 8787
enable_media_control = true
enable_audio_visualization = true
enable_cover_image_cache = false

[device]
name = "wmpotify-native"
device_type = "computer"
volume = 70
bitrate = 320
audio_cache = false
normalization = false
autoplay = false
"#;

pub fn ensure_config() {
    let dir = config_dir();
    let _ = std::fs::create_dir_all(&dir);
    let _ = std::fs::create_dir_all(cache_dir());
    let _ = std::fs::create_dir_all(image_cache_dir());
    let f = dir.join("app.toml");
    if !f.exists() {
        let _ = std::fs::write(f, APP_TOML);
    }
}

/// True once both the streaming login and a Web API token are cached.
pub fn logged_in() -> bool {
    let c = cache_dir();
    let creds = c.join("credentials.json").exists();
    let token = std::fs::read_dir(&c)
        .map(|rd| rd.flatten().any(|e| e.file_name().to_string_lossy().ends_with("_token.json")))
        .unwrap_or(false);
    creds && token
}

fn base_cmd() -> Command {
    let mut c = Command::new(engine_bin());
    c.arg("-c").arg(config_dir()).arg("-C").arg(cache_dir());
    c
}

/// Start the engine as a background daemon (it forks itself).
pub fn start_daemon() -> std::io::Result<()> {
    let mut c = base_cmd();
    c.arg("-d").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    let mut child = c.spawn()?;
    // the parent exits once the daemon has forked
    let _ = child.wait();
    Ok(())
}

/// Run `authenticate`: it opens the Spotify sign-in page in the browser and waits for it.
pub fn spawn_authenticate() -> std::io::Result<Child> {
    let mut c = base_cmd();
    c.arg("authenticate").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
    c.spawn()
}

/// Stop our engine daemon (matched by its config folder argument).
pub fn stop_daemon() {
    let cfg = config_dir().to_string_lossy().to_string();
    let _ = Command::new("pkill").arg("-f").arg(format!("wmpotify-native-engine -c {cfg} -C .* -d")).status();
}

/// Stop a sign-in helper left waiting from an earlier attempt (it holds the callback port).
pub fn stop_authenticate() {
    let _ = Command::new("pkill").arg("-f").arg("wmpotify-native-engine -c .* authenticate").status();
    std::thread::sleep(Duration::from_millis(300));
}

fn grow_rcvbuf(sock: &UdpSocket) {
    let size: libc::c_int = 4 * 1024 * 1024;
    unsafe {
        libc::setsockopt(
            sock.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_RCVBUF,
            &size as *const _ as *const libc::c_void,
            std::mem::size_of::<libc::c_int>() as libc::socklen_t,
        );
    }
}

/// Send one JSON request and collect the reply. Ok(payload) or Err(message).
pub fn request(json: &str, timeout: Duration) -> Result<String, String> {
    let sock = UdpSocket::bind("127.0.0.1:0").map_err(|e| e.to_string())?;
    grow_rcvbuf(&sock);
    sock.connect(("127.0.0.1", PORT)).map_err(|e| e.to_string())?;
    sock.set_read_timeout(Some(timeout)).map_err(|e| e.to_string())?;
    sock.send(json.as_bytes()).map_err(|e| e.to_string())?;
    let mut out = Vec::new();
    let mut buf = vec![0u8; 65536];
    loop {
        match sock.recv(&mut buf) {
            Ok(0) => break,
            Ok(n) => out.extend_from_slice(&buf[..n]),
            Err(e) => {
                return Err(if e.kind() == std::io::ErrorKind::WouldBlock || e.kind() == std::io::ErrorKind::TimedOut {
                    "engine-timeout".into()
                } else if e.kind() == std::io::ErrorKind::ConnectionRefused {
                    "engine-down".into()
                } else {
                    e.to_string()
                });
            }
        }
    }
    if out.is_empty() {
        return Err("empty reply".into());
    }
    let body = String::from_utf8_lossy(&out[1..]).to_string();
    if out[0] == b'O' { Ok(body) } else { Err(body) }
}

/// Quick liveness check: the engine answers an empty datagram with an empty one.
pub fn ping() -> bool {
    let Ok(sock) = UdpSocket::bind("127.0.0.1:0") else { return false };
    if sock.connect(("127.0.0.1", PORT)).is_err() {
        return false;
    }
    let _ = sock.set_read_timeout(Some(Duration::from_millis(300)));
    if sock.send(&[]).is_err() {
        return false;
    }
    let mut b = [0u8; 16];
    sock.recv(&mut b).is_ok()
}
