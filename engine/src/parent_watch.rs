//! wmpotify-native: the engine belongs to the app window that started it.
//! The app passes its process id in WMPOTIFY_PARENT_PID; when that process
//! ends (window closed, crash, Task Manager) the engine exits at once, so
//! nothing keeps running or playing in the background.

pub fn spawn() {
    let Some(pid) = std::env::var("WMPOTIFY_PARENT_PID")
        .ok()
        .and_then(|v| v.trim().parse::<u32>().ok())
    else {
        return;
    };
    let _ = std::thread::Builder::new()
        .name("parent-watch".to_string())
        .spawn(move || {
            wait_for_exit(pid);
            tracing::info!("wmpotify-native closed (process {pid}); stopping the engine");
            std::process::exit(0);
        });
}

/// Windows: block (no CPU use) until the process ends.
#[cfg(windows)]
#[allow(unsafe_code)]
fn wait_for_exit(pid: u32) {
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Threading::{OpenProcess, WaitForSingleObject, INFINITE, PROCESS_SYNCHRONIZE};
    // SAFETY: plain Win32 calls on a handle we own and close.
    unsafe {
        let h = OpenProcess(PROCESS_SYNCHRONIZE, 0, pid);
        if !h.is_null() {
            WaitForSingleObject(h, INFINITE);
            CloseHandle(h);
        }
        // a null handle: the app is already gone
    }
}

/// Unix: check every two seconds whether the process still exists.
#[cfg(unix)]
fn wait_for_exit(pid: u32) {
    let proc_dir = std::path::PathBuf::from(format!("/proc/{pid}"));
    if !proc_dir.parent().is_some_and(|p| p.exists()) {
        return; // no /proc (macOS): do not stop the engine
    }
    while proc_dir.exists() {
        std::thread::sleep(std::time::Duration::from_secs(2));
    }
}
