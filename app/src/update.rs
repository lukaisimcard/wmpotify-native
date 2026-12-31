//! Self-update from GitHub releases.
//!
//! QML asks GitHub for the latest release (through `fetch`) and decides
//! whether it is newer. `install` then downloads this platform's package and
//! the release's SHA256SUMS file, checks the checksum, and replaces the
//! installed files. The app restarts itself afterwards.
//!
//! Linux: the two binaries are replaced by atomic rename (safe while running).
//! Windows: files in use cannot be overwritten but can be renamed, so each old
//! file is renamed to `*.old` first and removed on the next start.
use std::path::{Path, PathBuf};

use sha2::{Digest, Sha256};

use crate::engine::{self, hidden};

pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// Release asset with this platform's package for `version` (no leading "v").
pub fn asset_name(version: &str) -> String {
    if cfg!(windows) {
        format!("wmpotify-native-{version}-windows-x64.zip")
    } else {
        format!("wmpotify-native-{version}-x86_64-linux.tar.gz")
    }
}

/// Release asset with the checksums for this platform's package.
pub fn sums_name() -> &'static str {
    if cfg!(windows) { "SHA256SUMS-windows" } else { "SHA256SUMS-linux" }
}

/// GET `url` with curl (it follows redirects and sends a User-Agent, which
/// GitHub's API requires). Returns the body as text.
pub fn fetch(url: &str) -> Result<String, String> {
    let out = hidden("curl")
        .args(["-fsSL", "--max-time", "20", "-H", "Accept: application/vnd.github+json", url])
        .output()
        .map_err(|e| format!("curl is needed: {e}"))?;
    if !out.status.success() {
        return Err(format!("could not reach {url}"));
    }
    String::from_utf8(out.stdout).map_err(|e| e.to_string())
}

fn download(url: &str, to: &Path) -> Result<(), String> {
    let ok = hidden("curl")
        .args(["-fsSL", "--retry", "2", "-o"])
        .arg(to)
        .arg(url)
        .status()
        .map_err(|e| format!("curl is needed: {e}"))?
        .success();
    if ok { Ok(()) } else { Err("the download failed".into()) }
}

fn sha256_hex(path: &Path) -> Result<String, String> {
    let mut f = std::fs::File::open(path).map_err(|e| e.to_string())?;
    let mut h = Sha256::new();
    std::io::copy(&mut f, &mut h).map_err(|e| e.to_string())?;
    Ok(h.finalize().iter().map(|b| format!("{b:02x}")).collect())
}

fn update_dir() -> PathBuf {
    engine::data_dir().join("update")
}

/// Download, verify and install. `asset` is the package's file name.
pub fn install(asset_url: &str, sums_url: &str, asset: &str) -> Result<(), String> {
    let dir = update_dir();
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let pkg = dir.join(asset);
    let sums = dir.join("SHA256SUMS");
    download(asset_url, &pkg)?;
    download(sums_url, &sums)?;

    // the checksum must match the release's SHA256SUMS line for this file
    let listed = std::fs::read_to_string(&sums).map_err(|e| e.to_string())?;
    let want = listed
        .lines()
        .find_map(|l| {
            let mut it = l.split_whitespace();
            let (hash, name) = (it.next()?, it.next()?);
            (name.trim_start_matches('*') == asset).then(|| hash.to_ascii_lowercase())
        })
        .ok_or("the release has no checksum for this download")?;
    if sha256_hex(&pkg)? != want {
        return Err("the download is damaged (checksum mismatch); nothing was changed".into());
    }

    let x = dir.join("x");
    std::fs::create_dir_all(&x).map_err(|e| e.to_string())?;
    let ok = hidden("tar")
        .arg(if cfg!(windows) { "-xf" } else { "-xzf" })
        .arg(&pkg)
        .arg("-C")
        .arg(&x)
        .status()
        .map_err(|e| format!("tar is needed: {e}"))?
        .success();
    if !ok {
        return Err("could not unpack the update".into());
    }
    // the package has one top folder
    let top = std::fs::read_dir(&x)
        .map_err(|e| e.to_string())?
        .flatten()
        .map(|e| e.path())
        .find(|p| p.is_dir())
        .ok_or("the update package is empty")?;

    // the engine must not run while its file is replaced
    engine::stop_daemon();
    std::thread::sleep(std::time::Duration::from_millis(800));

    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    if cfg!(windows) {
        let exe_dir = exe.parent().ok_or("unknown install folder")?;
        replace_tree(&top, &top, exe_dir)?;
    } else {
        replace_file(&top.join("bin/wmpotify-native"), &exe)?;
        replace_file(&top.join("bin/wmpotify-native-engine"), &engine::engine_bin())?;
    }
    let _ = std::fs::remove_dir_all(&dir);
    Ok(())
}

fn not_writable(dst: &Path, e: std::io::Error) -> String {
    format!(
        "can't write to {} ({e}). Move wmpotify-native to a folder you own, or update it by hand.",
        dst.parent().unwrap_or(dst).display()
    )
}

/// Linux: put `src` in place of `dst` with one rename.
fn replace_file(src: &Path, dst: &Path) -> Result<(), String> {
    let tmp = dst.with_extension("new");
    std::fs::copy(src, &tmp).map_err(|e| not_writable(dst, e))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = std::fs::set_permissions(&tmp, std::fs::Permissions::from_mode(0o755));
    }
    std::fs::rename(&tmp, dst).map_err(|e| not_writable(dst, e))
}

/// Windows: copy every file of `dir` (under `root`) into `dest`, moving
/// files that exist (and may be in use) aside as `*.old` first.
fn replace_tree(root: &Path, dir: &Path, dest: &Path) -> Result<(), String> {
    for entry in std::fs::read_dir(dir).map_err(|e| e.to_string())?.flatten() {
        let src = entry.path();
        let rel = src.strip_prefix(root).map_err(|e| e.to_string())?;
        let dst = dest.join(rel);
        if src.is_dir() {
            std::fs::create_dir_all(&dst).map_err(|e| not_writable(&dst, e))?;
            replace_tree(root, &src, dest)?;
            continue;
        }
        if dst.exists() {
            let old = old_name(&dst);
            let _ = std::fs::remove_file(&old);
            std::fs::rename(&dst, &old).map_err(|e| not_writable(&dst, e))?;
        }
        std::fs::copy(&src, &dst).map_err(|e| not_writable(&dst, e))?;
    }
    Ok(())
}

fn old_name(p: &Path) -> PathBuf {
    let mut s = p.as_os_str().to_owned();
    s.push(".old");
    PathBuf::from(s)
}

/// Remove `*.old` files left by an update (Windows). Call at start.
pub fn cleanup() {
    if !cfg!(windows) {
        return;
    }
    fn walk(dir: &Path) {
        let Ok(rd) = std::fs::read_dir(dir) else { return };
        for e in rd.flatten() {
            let p = e.path();
            if p.is_dir() {
                walk(&p);
            } else if p.extension().is_some_and(|x| x == "old") {
                let _ = std::fs::remove_file(&p);
            }
        }
    }
    if let Some(dir) = std::env::current_exe().ok().and_then(|e| e.parent().map(Path::to_path_buf)) {
        walk(&dir);
    }
}

/// Start a new copy of the app (the caller then quits).
pub fn relaunch() {
    if let Ok(exe) = std::env::current_exe() {
        let _ = std::process::Command::new(exe).spawn();
    }
}
