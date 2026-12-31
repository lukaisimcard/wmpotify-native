//! The WMPotify skin bitmaps.
//!
//! These images come from the WMPotify Spicetify theme by Ingan121, which
//! derives them from Windows Media Player. They are not under WMPotify's MIT
//! licence, so wmpotify-native does not ship them: on first run they are
//! downloaded from the WMPotify repository (a fixed commit) into the user's
//! own data folder. A glossy black-and-white copy for the dark theme is then
//! made locally.
use std::path::{Path, PathBuf};
use std::process::Command;

use image::{Rgba, RgbaImage};

/// WMPotify commit the skin is taken from.
pub const WMPOTIFY_REV: &str = "88c2e0040fb150be8c5eb4d4561a0f702c4667b1";

pub fn skin_dir() -> PathBuf {
    crate::engine::data_dir().join("skin")
}

pub fn mono_dir() -> PathBuf {
    crate::engine::data_dir().join("skin-mono")
}

fn ready(dir: &Path) -> bool {
    dir.join("playerbar/bg_large.png").exists() && dir.join("topbar/tab_active.png").exists()
}

/// Downloads and prepares the skin if it is missing. Safe to call every start.
pub fn ensure() -> Result<(), String> {
    let skin = skin_dir();
    if !ready(&skin) {
        download(&skin)?;
    }
    let mono = mono_dir();
    if !ready(&mono) {
        make_mono(&skin, &mono).map_err(|e| format!("could not make the dark skin: {e}"))?;
    }
    Ok(())
}

fn download(skin: &Path) -> Result<(), String> {
    eprintln!("wmpotify-native: downloading the WMPotify skin (first run only)...");
    let parent = skin.parent().unwrap_or(Path::new("."));
    std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    let tmp = parent.join("skin.download");
    let _ = std::fs::remove_dir_all(&tmp);
    std::fs::create_dir_all(&tmp).map_err(|e| e.to_string())?;
    let tarball = tmp.join("wmpotify.tar.gz");
    let url = format!("https://codeload.github.com/Ingan121/WMPotify/tar.gz/{WMPOTIFY_REV}");
    let ok = Command::new("curl")
        .args(["-fsSL", "--retry", "2", "-o"])
        .arg(&tarball)
        .arg(&url)
        .status()
        .map_err(|e| format!("curl is needed to download the skin: {e}"))?
        .success();
    if !ok {
        return Err(format!("download failed: {url}"));
    }
    let out = tmp.join("resources");
    std::fs::create_dir_all(&out).map_err(|e| e.to_string())?;
    let member = format!("WMPotify-{WMPOTIFY_REV}/theme/src/resources");
    let ok = Command::new("tar")
        .arg("-xzf")
        .arg(&tarball)
        .arg("-C")
        .arg(&out)
        .args(["--strip-components=4", &member])
        .status()
        .map_err(|e| format!("tar is needed to unpack the skin: {e}"))?
        .success();
    if !ok || !ready(&out) {
        return Err("the downloaded archive did not contain the skin".into());
    }
    let _ = std::fs::remove_dir_all(skin);
    std::fs::rename(&out, skin).map_err(|e| e.to_string())?;
    let _ = std::fs::remove_dir_all(&tmp);
    Ok(())
}

/// Glossy black and white: luminance with more contrast, plus a glass sheen
/// (bright upper half, slight dip below the middle) on the button bitmaps.
fn mono_image(img: &mut RgbaImage, gloss: bool) {
    let (w, h) = img.dimensions();
    let gloss = gloss && h >= 9;
    for y in 0..h {
        let g = if gloss {
            let t = if h > 1 { y as f32 / (h - 1) as f32 } else { 0.0 };
            if t < 0.5 { 34.0 * (1.0 - t / 0.5) } else { -14.0 * (1.0 - (t - 0.5) / 0.5) }
        } else {
            0.0
        };
        for x in 0..w {
            let Rgba([r, gr, b, a]) = *img.get_pixel(x, y);
            if a == 0 {
                continue;
            }
            let l = 0.299 * r as f32 + 0.587 * gr as f32 + 0.114 * b as f32;
            let l = ((l - 118.0) * 1.35 + 118.0 + g).clamp(0.0, 255.0) as u8;
            img.put_pixel(x, y, Rgba([l, l, l, a]));
        }
    }
}

fn make_mono(src: &Path, dst: &Path) -> std::io::Result<()> {
    eprintln!("wmpotify-native: preparing the dark skin...");
    let tmp = dst.with_extension("tmp");
    let _ = std::fs::remove_dir_all(&tmp);
    walk(src, src, &tmp)?;
    let _ = std::fs::remove_dir_all(dst);
    std::fs::rename(&tmp, dst)
}

fn walk(root: &Path, dir: &Path, out_root: &Path) -> std::io::Result<()> {
    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        let rel = path.strip_prefix(root).unwrap_or(&path);
        let out = out_root.join(rel);
        if path.is_dir() {
            std::fs::create_dir_all(&out)?;
            walk(root, &path, out_root)?;
            continue;
        }
        let ext = path.extension().and_then(|e| e.to_str()).unwrap_or("").to_ascii_lowercase();
        if ext == "pdn" {
            continue;
        }
        if let Some(p) = out.parent() {
            std::fs::create_dir_all(p)?;
        }
        if ext == "png" {
            let gloss = ["playerbar", "topbar", "frame"]
                .iter()
                .any(|d| rel.starts_with(d));
            match image::open(&path) {
                Ok(img) => {
                    let mut img = img.to_rgba8();
                    mono_image(&mut img, gloss);
                    img.save(&out).map_err(std::io::Error::other)?;
                }
                Err(_) => {
                    std::fs::copy(&path, &out)?;
                }
            }
        } else {
            std::fs::copy(&path, &out)?;
        }
    }
    Ok(())
}
