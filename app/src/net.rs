//! HTTPS downloads and archive unpacking done in-process (no curl, no tar),
//! for the skin download and the updater.

use std::io::Read;
use std::path::{Component, Path, PathBuf};
use std::time::Duration;

fn agent() -> ureq::Agent {
    ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(300)))
        .user_agent(concat!("wmpotify-native/", env!("CARGO_PKG_VERSION")))
        .build()
        .into()
}

/// GET `url` and return the body (redirects are followed).
pub fn get(url: &str, accept: Option<&str>) -> Result<Vec<u8>, String> {
    let mut req = agent().get(url);
    if let Some(a) = accept {
        req = req.header("Accept", a);
    }
    let mut resp = req.call().map_err(|e| format!("could not download {url}: {e}"))?;
    resp.body_mut()
        .with_config()
        .limit(512 * 1024 * 1024)
        .read_to_vec()
        .map_err(|e| format!("download of {url} failed: {e}"))
}

/// GET `url` into the file `to`.
pub fn download(url: &str, to: &Path) -> Result<(), String> {
    let body = get(url, None)?;
    std::fs::write(to, body).map_err(|e| e.to_string())
}

/// A relative path with only normal parts (no "..", no root), with the first
/// `strip` parts removed. None if nothing is left or the path is unsafe.
fn safe_rel(p: &Path, strip: usize) -> Option<PathBuf> {
    let mut out = PathBuf::new();
    for (i, c) in p.components().enumerate() {
        match c {
            Component::Normal(s) => {
                if i >= strip {
                    out.push(s)
                }
            }
            Component::CurDir => {}
            _ => return None,
        }
    }
    (!out.as_os_str().is_empty()).then_some(out)
}

/// Unpack a .tar.gz into `dest`. Only entries under `prefix` (if given) are
/// kept, with the first `strip` path parts removed.
pub fn untar_gz(data: &[u8], dest: &Path, prefix: Option<&str>, strip: usize) -> Result<(), String> {
    let mut ar = tar::Archive::new(flate2::read::GzDecoder::new(data));
    for entry in ar.entries().map_err(|e| e.to_string())? {
        let mut entry = entry.map_err(|e| e.to_string())?;
        let path = entry.path().map_err(|e| e.to_string())?.into_owned();
        if let Some(pre) = prefix {
            if !path.starts_with(pre) {
                continue;
            }
        }
        let Some(rel) = safe_rel(&path, strip) else { continue };
        let target = dest.join(rel);
        let kind = entry.header().entry_type();
        if kind.is_dir() {
            std::fs::create_dir_all(&target).map_err(|e| e.to_string())?;
        } else if kind.is_file() {
            if let Some(parent) = target.parent() {
                std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
            }
            let mut buf = Vec::new();
            entry.read_to_end(&mut buf).map_err(|e| e.to_string())?;
            std::fs::write(&target, buf).map_err(|e| e.to_string())?;
            #[cfg(unix)]
            if let Ok(mode) = entry.header().mode() {
                use std::os::unix::fs::PermissionsExt;
                let _ = std::fs::set_permissions(&target, std::fs::Permissions::from_mode(mode & 0o755));
            }
        }
        // links and other special entries are skipped
    }
    Ok(())
}

/// Unpack a .zip into `dest`.
pub fn unzip(data: &[u8], dest: &Path) -> Result<(), String> {
    let mut ar = zip::ZipArchive::new(std::io::Cursor::new(data)).map_err(|e| e.to_string())?;
    for i in 0..ar.len() {
        let mut f = ar.by_index(i).map_err(|e| e.to_string())?;
        let Some(rel) = f.enclosed_name().and_then(|p| safe_rel(&p, 0)) else { continue };
        let target = dest.join(rel);
        if f.is_dir() {
            std::fs::create_dir_all(&target).map_err(|e| e.to_string())?;
            continue;
        }
        if let Some(parent) = target.parent() {
            std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
        let mut buf = Vec::new();
        f.read_to_end(&mut buf).map_err(|e| e.to_string())?;
        std::fs::write(&target, buf).map_err(|e| e.to_string())?;
    }
    Ok(())
}
