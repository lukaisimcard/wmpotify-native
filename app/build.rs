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
    // KWin blur-behind for the glass areas (KDE Frameworks WindowSystem)
    let builder = unsafe { builder.cc_builder(|cc| { cc.include("/usr/include/KF6/KWindowSystem"); }) };
    builder.build();
    println!("cargo:rustc-link-lib=KF6WindowSystem");
}
