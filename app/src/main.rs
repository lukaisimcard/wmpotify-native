// no console window behind the app on Windows
#![cfg_attr(windows, windows_subsystem = "windows")]

mod backend;
mod engine;
mod skin;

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
             wmpotify-native --quit        stop the background playback engine\n\
             wmpotify-native --fetch-skin  download the WMPotify skin and exit"
        );
        return;
    }
    if args.iter().any(|a| a == "--quit") {
        engine::stop_daemon();
        return;
    }
    engine::migrate_old_config();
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
}
