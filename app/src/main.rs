mod backend;
mod engine;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QQuickStyle, QString, QUrl};

#[cxx::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("glassplayer/cpp/netcache.h");
        type QQmlApplicationEngine = cxx_qt_lib::QQmlApplicationEngine;
        fn install_disk_cache(engine: Pin<&mut QQmlApplicationEngine>, dir: &str);
        fn setup_app_identity();
        fn enable_blur(engine: Pin<&mut QQmlApplicationEngine>);
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.iter().any(|a| a == "-h" || a == "--help") {
        println!("glassplayer          open the player\nglassplayer --quit   stop the background playback engine");
        return;
    }
    if args.iter().any(|a| a == "--quit") {
        engine::stop_daemon();
        return;
    }
    engine::ensure_config();

    let mut app = QGuiApplication::new();
    ffi::setup_app_identity();
    QQuickStyle::set_style(&QString::from("Basic"));
    let mut qml = QQmlApplicationEngine::new();
    if let Some(mut e) = qml.as_mut() {
        let dir = engine::image_cache_dir();
        ffi::install_disk_cache(e.as_mut(), &dir.to_string_lossy());
        e.as_mut().load(&QUrl::from("qrc:/qt/qml/com/glassplayer/app/qml/Main.qml"));
        ffi::enable_blur(e.as_mut());
    }
    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
