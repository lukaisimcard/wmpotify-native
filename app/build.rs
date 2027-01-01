use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

const QML: &[&str] = &[
    "qml/Main.qml",
    "qml/Theme.qml",
    "qml/Glyphs.qml",
    "qml/AppIcon.qml",
    "qml/Art.qml",
    "qml/Card.qml",
    "qml/GlassChrome.qml",
    "qml/LibraryPage.qml",
    "qml/Lyrics.qml",
    "qml/MenuItemLite.qml",
    "qml/MiniPlayer.qml",
    "qml/NowPlayingStage.qml",
    "qml/Orb.qml",
    "qml/PageHeader.qml",
    "qml/Pages.qml",
    "qml/PlayerBar.qml",
    "qml/ScrollBarXP.qml",
    "qml/SidePane.qml",
    "qml/SettingsPage.qml",
    "qml/SignInView.qml",
    "qml/SkinButton.qml",
    "qml/SongTable.qml",
    "qml/ToolTipLite.qml",
    "qml/TopBar.qml",
    "qml/Visualizer.qml",
    "qml/WmpSearch.qml",
];

fn main() {
    let builder = CxxQtBuilder::new_qml_module(QmlModule::new("com.glassplayer.app").qml_files(
        QML.iter().map(|f| QmlFile::from(*f).singleton(f.ends_with("Theme.qml") || f.ends_with("Glyphs.qml"))),
    ))
        .qt_module("Quick")
        .qt_module("QuickControls2")
        .qt_module("Network")
        .files(["src/backend.rs", "src/main.rs"])
        .cpp_file("cpp/netcache.cpp");
    let windows = std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows");
    if windows {
        // The QML is compiled to C++; MSVC reads sources as the ANSI code page
        // unless told otherwise, which turns text like "\u2022" into "â€¢".
        let builder = if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
            unsafe { builder.cc_builder(|cc| { cc.flag("/utf-8"); }) }
        } else {
            builder
        };
        // blur-behind via user32 (looked up at run time); app icon for the .exe
        builder.build();
        println!("cargo:rustc-link-lib=user32");
        println!("cargo:rustc-link-lib=dwmapi");
        embed_resource::compile("../packaging/windows/wmpotify-native.rc", embed_resource::NONE)
            .manifest_optional()
            .unwrap();
    } else {
        // KWin blur-behind for the glass areas (KDE Frameworks WindowSystem)
        let builder = unsafe { builder.cc_builder(|cc| { cc.include("/usr/include/KF6/KWindowSystem"); }) };
        builder.build();
        println!("cargo:rustc-link-lib=KF6WindowSystem");
    }
}
