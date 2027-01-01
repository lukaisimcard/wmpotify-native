//! Talks to the playback engine (a patched spotify_player running as a daemon)
//! over its local UDP socket, and starts or signs in the engine when needed.
use std::net::UdpSocket;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::time::Duration;

pub const PORT: u16 = 8787;

fn home() -> PathBuf {
    let var = if cfg!(windows) { "USERPROFILE" } else { "HOME" };
    PathBuf::from(std::env::var(var).unwrap_or_else(|_| std::env::temp_dir().to_string_lossy().into()))
}

/// A command that never flashes a console window on Windows.
pub fn hidden(program: impl AsRef<std::ffi::OsStr>) -> Command {
    #[allow(unused_mut)]
    let mut c = Command::new(program);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        c.creation_flags(CREATE_NO_WINDOW);
    }
    c
}

const ENGINE: &str = if cfg!(windows) { "wmpotify-native-engine.exe" } else { "wmpotify-native-engine" };

fn xdg(var: &str, fallback: &str) -> PathBuf {
    match std::env::var(var) {
        Ok(v) if !v.is_empty() => PathBuf::from(v),
        _ => home().join(fallback),
    }
}

/// Small config files: $XDG_CONFIG_HOME/wmpotify-native (Windows: %APPDATA%)
pub fn app_config_dir() -> PathBuf {
    if cfg!(windows) {
        return xdg("APPDATA", "AppData/Roaming").join("wmpotify-native");
    }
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
        _ if cfg!(windows) => xdg("LOCALAPPDATA", "AppData/Local").join("wmpotify-native"),
        _ => xdg("XDG_DATA_HOME", ".local/share").join("wmpotify-native"),
    }
}

/// One-time move from the pre-release "glassplayer" folders: copies the old
/// settings so sign-in and preferences carry over. The old folder is kept.
pub fn migrate_old_config() {
    if cfg!(windows) {
        return;
    }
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
            let p = dir.join(ENGINE);
            if p.exists() {
                return p;
            }
        }
    }
    data_dir().join("bin").join(ENGINE)
}

const APP_TOML: &str = r#"# Written by wmpotify-native. Settings for its playback engine (spotify_player).
client_port = 8787
enable_media_control = true
enable_audio_visualization = true
enable_cover_image_cache = false
# opening the app never starts music by itself
pause_on_startup = true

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
        return;
    }
    // older installs: make sure opening the app never starts music by itself
    if let Ok(text) = std::fs::read_to_string(&f) {
        let has = text.lines().any(|l| l.trim_start().starts_with("pause_on_startup"));
        if !has {
            let mut out = Vec::new();
            let mut added = false;
            for line in text.lines() {
                if !added && line.trim_start().starts_with('[') {
                    out.push("# opening the app never starts music by itself".to_string());
                    out.push("pause_on_startup = true".to_string());
                    out.push(String::new());
                    added = true;
                }
                out.push(line.to_string());
            }
            if !added {
                out.push("pause_on_startup = true".to_string());
            }
            let _ = std::fs::write(&f, out.join("\n") + "\n");
        }
    }
}

/// Spotify playback settings the Settings page can change, all in the
/// `[device]` table of the engine's app.toml: (key, default as TOML).
const DEVICE_KEYS: &[(&str, &str)] = &[
    ("name", "\"wmpotify-native\""),
    ("bitrate", "320"),
    ("normalization", "false"),
    ("autoplay", "false"),
    ("audio_cache", "false"),
];

/// The `[device]` settings as a JSON object for QML, e.g. {"bitrate":320,...}.
pub fn device_settings() -> String {
    let text = std::fs::read_to_string(config_dir().join("app.toml")).unwrap_or_default();
    let mut fields = Vec::new();
    for (key, default) in DEVICE_KEYS {
        let value = device_line(&text, key).unwrap_or_else(|| default.to_string());
        fields.push(format!("\"{key}\":{value}"));
    }
    format!("{{{}}}", fields.join(","))
}

/// `value` of `key = value` inside the [device] table, as written (TOML).
fn device_line(text: &str, key: &str) -> Option<String> {
    let mut in_device = false;
    for line in text.lines() {
        let t = line.trim();
        if t.starts_with('[') {
            in_device = t == "[device]";
        } else if in_device {
            if let Some((k, v)) = t.split_once('=') {
                if k.trim() == key {
                    return Some(v.trim().to_string());
                }
            }
        }
    }
    None
}

/// Set one [device] setting. `value` is JSON from QML (a number, bool or
/// string), which is also valid TOML for these keys. Unknown keys are ignored.
pub fn set_device_setting(key: &str, value: &str) {
    if !DEVICE_KEYS.iter().any(|(k, _)| *k == key) {
        return;
    }
    let value = value.trim();
    let path = config_dir().join("app.toml");
    let text = std::fs::read_to_string(&path).unwrap_or_else(|_| APP_TOML.to_string());
    let mut out = Vec::new();
    let mut in_device = false;
    let mut done = false;
    for line in text.lines() {
        let t = line.trim();
        if t.starts_with('[') {
            if in_device && !done {
                out.push(format!("{key} = {value}"));
                done = true;
            }
            in_device = t == "[device]";
        } else if in_device && t.split_once('=').is_some_and(|(k, _)| k.trim() == key) {
            out.push(format!("{key} = {value}"));
            done = true;
            continue;
        }
        out.push(line.to_string());
    }
    if !done {
        if !in_device {
            out.push("[device]".into());
        }
        out.push(format!("{key} = {value}"));
    }
    let _ = std::fs::write(path, out.join("\n") + "\n");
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
    let mut c = hidden(engine_bin());
    c.arg("-c").arg(config_dir()).arg("-C").arg(cache_dir());
    c
}

/// Start the engine as a background daemon (it forks itself).
pub fn start_daemon() -> std::io::Result<()> {
    let mut c = base_cmd();
    c.arg("-d").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    // the engine exits by itself once this app process is gone (parent_watch.rs)
    c.env("WMPOTIFY_PARENT_PID", std::process::id().to_string());
    #[cfg(windows)]
    {
        // Above-normal priority: with the shorter audio buffer, this keeps the
        // sound from stuttering when something else loads the CPU.
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        const ABOVE_NORMAL_PRIORITY_CLASS: u32 = 0x0000_8000;
        c.creation_flags(CREATE_NO_WINDOW | ABOVE_NORMAL_PRIORITY_CLASS);
    }
    let mut child = c.spawn()?;
    #[cfg(windows)]
    {
        remember_pid("engine.pid", child.id());
        kill_with_app(&child);
    }
    // Unix: the parent exits once the daemon has forked.
    // Windows: the engine itself keeps running in the background.
    if cfg!(unix) {
        let _ = child.wait();
    }
    Ok(())
}

/// Run `authenticate`: it opens the Spotify sign-in page in the browser and waits for it.
pub fn spawn_authenticate() -> std::io::Result<Child> {
    let mut c = base_cmd();
    c.arg("authenticate").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
    let child = c.spawn()?;
    #[cfg(windows)]
    remember_pid("signin.pid", child.id());
    Ok(child)
}

/// Stop our engine daemon (matched by its config folder argument).
pub fn stop_daemon() {
    let cfg = config_dir().to_string_lossy().to_string();
    if cfg!(windows) {
        #[cfg(windows)]
        {
            stop_remembered("engine.pid");
            stop_all_engines_windows();
        }
        return;
    }
    let _ = Command::new("pkill").arg("-f").arg(format!("wmpotify-native-engine -c {cfg} -C .* -d")).status();
}

/// End this app's process immediately. Used when the window is closed, so
/// nothing (a Qt thread, a driver, a library cleaning up) can keep the app
/// running in the background. Settings are saved before this is called.
pub fn end_this_process() -> ! {
    #[cfg(windows)]
    {
        use windows_sys::Win32::System::Threading::{GetCurrentProcess, TerminateProcess};
        // SAFETY: ends the current process; nothing runs after it.
        unsafe {
            TerminateProcess(GetCurrentProcess(), 0);
        }
    }
    std::process::exit(0)
}

/// Windows: the engine processes this app started are remembered by process
/// id, so they can be stopped directly (no PowerShell, no taskkill).
#[cfg(windows)]
fn remember_pid(file: &str, pid: u32) {
    let dir = data_dir();
    let _ = std::fs::create_dir_all(&dir);
    let _ = std::fs::write(dir.join(file), pid.to_string());
}

/// Put the engine in a job object that Windows closes when this app exits
/// (normally, by a crash or from Task Manager): the engine is then ended too,
/// so nothing keeps running or playing once the window is gone.
#[cfg(windows)]
fn kill_with_app(child: &Child) {
    use std::os::windows::io::AsRawHandle;
    use windows_sys::Win32::System::JobObjects::{
        AssignProcessToJobObject, CreateJobObjectW, JobObjectExtendedLimitInformation,
        SetInformationJobObject, JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
    };
    unsafe {
        let job = CreateJobObjectW(std::ptr::null(), std::ptr::null());
        if job.is_null() {
            return;
        }
        let mut info: JOBOBJECT_EXTENDED_LIMIT_INFORMATION = std::mem::zeroed();
        info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        SetInformationJobObject(
            job,
            JobObjectExtendedLimitInformation,
            &info as *const _ as *const _,
            std::mem::size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
        );
        AssignProcessToJobObject(job, child.as_raw_handle() as _);
        // the job handle is deliberately kept open until the app exits
    }
}

/// Stop every running wmpotify-native-engine.exe (the name is this app's
/// own), including ones left over from an earlier version, run or install
/// folder. Uses the Windows process list directly (no PowerShell or taskkill).
#[cfg(windows)]
fn stop_all_engines_windows() {
    use windows_sys::Win32::Foundation::{CloseHandle, INVALID_HANDLE_VALUE};
    use windows_sys::Win32::System::Diagnostics::ToolHelp::{
        CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W, TH32CS_SNAPPROCESS,
    };
    use windows_sys::Win32::System::Threading::{
        OpenProcess, TerminateProcess, WaitForSingleObject, PROCESS_QUERY_LIMITED_INFORMATION,
        PROCESS_SYNCHRONIZE, PROCESS_TERMINATE,
    };
    unsafe {
        let snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snap == INVALID_HANDLE_VALUE {
            return;
        }
        let mut e: PROCESSENTRY32W = std::mem::zeroed();
        e.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as u32;
        let mut more = Process32FirstW(snap, &mut e) != 0;
        while more {
            let n = e.szExeFile.iter().position(|&c| c == 0).unwrap_or(e.szExeFile.len());
            if String::from_utf16_lossy(&e.szExeFile[..n]).eq_ignore_ascii_case(ENGINE) {
                let h = OpenProcess(
                    PROCESS_TERMINATE | PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_SYNCHRONIZE,
                    0,
                    e.th32ProcessID,
                );
                if !h.is_null() {
                    if TerminateProcess(h, 0) != 0 {
                        WaitForSingleObject(h, 3000);
                    }
                    CloseHandle(h);
                }
            }
            more = Process32NextW(snap, &mut e) != 0;
        }
        CloseHandle(snap);
    }
}

/// Stop the remembered process, but only if it is still our engine
/// (a process id can be reused by an unrelated program).
#[cfg(windows)]
fn stop_remembered(file: &str) {
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Threading::{
        OpenProcess, QueryFullProcessImageNameW, TerminateProcess, WaitForSingleObject,
        PROCESS_QUERY_LIMITED_INFORMATION, PROCESS_TERMINATE, PROCESS_SYNCHRONIZE,
    };
    let path = data_dir().join(file);
    let Some(pid) = std::fs::read_to_string(&path).ok().and_then(|s| s.trim().parse::<u32>().ok()) else {
        return;
    };
    let _ = std::fs::remove_file(&path);
    unsafe {
        let h = OpenProcess(PROCESS_TERMINATE | PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_SYNCHRONIZE, 0, pid);
        if h.is_null() {
            return;
        }
        let mut buf = [0u16; 1024];
        let mut len = buf.len() as u32;
        let ours = QueryFullProcessImageNameW(h, 0, buf.as_mut_ptr(), &mut len) != 0
            && String::from_utf16_lossy(&buf[..len as usize])
                .rsplit('\\')
                .next()
                .is_some_and(|name| name.eq_ignore_ascii_case(ENGINE));
        if ours && TerminateProcess(h, 0) != 0 {
            WaitForSingleObject(h, 3000);
        }
        CloseHandle(h);
    }
}

/// Stop a sign-in helper left waiting from an earlier attempt (it holds the callback port).
pub fn stop_authenticate() {
    if cfg!(windows) {
        #[cfg(windows)]
        stop_remembered("signin.pid");
        return;
    }
    let _ = Command::new("pkill").arg("-f").arg("wmpotify-native-engine -c .* authenticate").status();
    std::thread::sleep(Duration::from_millis(300));
}

fn grow_rcvbuf(sock: &UdpSocket) {
    // large replies (whole playlists) arrive as a burst of datagrams
    let _ = socket2::SockRef::from(sock).set_recv_buffer_size(4 * 1024 * 1024);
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
