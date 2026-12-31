// no console window behind the app on Windows
#![cfg_attr(windows, windows_subsystem = "windows")]

mod backend;
mod engine;
mod skin;
mod net;
mod update;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QQuickStyle, QString, QUrl};

#[cxx::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("wmpotify-native/cpp/netcache.h");
        type QQmlApplicationEngine = cxx_qt_lib::QQmlApplicationEngine;
        fn install_disk_cache(engine: Pin<&mut QQmlApplicationEngine>, dir: &str);
        fn setup_app_identity();
        fn enable_blur(engine: Pin<&mut QQmlApplicationEngine>);
        fn set_skin_roots(engine: Pin<&mut QQmlApplicationEngine>, skin: &str, mono: &str);
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.iter().any(|a| a == "-h" || a == "--help") {
        println!(
            "wmpotify-native               open the player\n\
             wmpotify-native --quit        stop the playback engine (closing the window also does)\n\
             wmpotify-native --fetch-skin  download the WMPotify skin and exit"
        );
        return;
    }
    if args.iter().any(|a| a == "--quit") {
        engine::stop_daemon();
        return;
    }
    engine::migrate_old_config();
    update::cleanup();
    // testing aid: --install-update=ASSET_URL,SUMS_URL,ASSET_NAME
    if let Some(a) = args.iter().find_map(|a| a.strip_prefix("--install-update=")) {
        let p: Vec<&str> = a.splitn(3, ',').collect();
        match (p.len() == 3).then(|| update::install(p[0], p[1], p[2])) {
            Some(Ok(())) => println!("updated"),
            Some(Err(e)) => { eprintln!("update failed: {e}"); std::process::exit(1); }
            None => { eprintln!("usage: --install-update=ASSET_URL,SUMS_URL,ASSET_NAME"); std::process::exit(2); }
        }
        return;
    }
    if args.iter().any(|a| a == "--fetch-skin") {
        if let Err(e) = skin::ensure() {
            eprintln!("wmpotify-native: {e}");
            std::process::exit(1);
        }
        return;
    }
    engine::ensure_config();
    if let Err(e) = skin::ensure() {
        eprintln!("wmpotify-native: {e}");
    }

    let mut app = QGuiApplication::new();
    ffi::setup_app_identity();
    QQuickStyle::set_style(&QString::from("Basic"));
    let mut qml = QQmlApplicationEngine::new();
    if let Some(mut e) = qml.as_mut() {
        let dir = engine::image_cache_dir();
        ffi::install_disk_cache(e.as_mut(), &dir.to_string_lossy());
        ffi::set_skin_roots(
            e.as_mut(),
            &skin::skin_dir().to_string_lossy(),
            &skin::mono_dir().to_string_lossy(),
        );
        e.as_mut().load(&QUrl::from("qrc:/qt/qml/com/glassplayer/app/qml/Main.qml"));
        ffi::enable_blur(e.as_mut());
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
    // The window was closed: stop the playback engine first, so nothing keeps
    // running (or playing) in the background, let Qt save settings, then exit
    // the process outright (no thread or Qt object can keep it alive).
    engine::stop_daemon();
    drop(qml);
    std::process::exit(0);
}
