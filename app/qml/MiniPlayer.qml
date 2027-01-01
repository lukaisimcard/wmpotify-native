import QtQuick
import QtQuick.Window
import QtQuick.Effects

// WMPotify mini mode: a small always-on-top window with the normal Aero
// frame (so it can be moved, resized, minimised and closed like any
// window). Its layout follows its shape:
//   strip  (short)  - seek bar on top, cover, title, transport capsule
//   card   (tall / square) - large cover over a blurred backdrop, title,
//                    seek bar and the capsule underneath
// Narrow windows use the compact capsule (no shuffle / repeat / slider).
// Closing it returns to the full player.
Window {
    id: mini
    signal restore
    width: 700
    height: 70
    minimumWidth: 300
    minimumHeight: 70

    readonly property bool card: height >= 170
    readonly property bool compact: width < (card ? 384 : 660)
    readonly property bool showText: !card && cap.x - (art.x + art.width + 8) >= 70
    readonly property bool showExtras: card || mini.width - (cap.x + cap.width) >= 64
    // Every frame part is named: on Windows a window that only asks for
    // "stay on top" gets no caption or border at all.
    flags: Qt.Window | Qt.WindowStaysOnTopHint | Qt.WindowTitleHint | Qt.WindowSystemMenuHint
           | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
    color: "transparent"
    title: store.playing && store.track ? store.track.name + " - wmpotify-native" : "wmpotify-native"

    onClosing: (close) => { close.accepted = false; mini.restore(); }

    property real frac: 0
    function tick() {
        frac = store.track && store.track.durationMs > 0 ? Math.min(1, store.position() / store.track.durationMs) : 0;
    }
    Timer {                              // lands just after each whole second
        interval: 500
        running: mini.visible && store.playing
        repeat: true
        onTriggered: {
            mini.tick();
            interval = Math.max(40, Math.min(500, 1000 - (store.position() % 1000) + 8));
        }
    }
    Connections {
        target: store
        function onProgressMsChanged() { mini.tick(); }
        function onTrackChanged() { mini.tick(); }
    }

    // glass
    Rectangle { anchors.fill: parent; color: Theme.glassTint }
    // drag the window by any empty part of the glass (controls sit on top)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onPressed: mini.startSystemMove()
        onDoubleClicked: mini.restore()
    }
    Rectangle {
        width: parent.width
        height: parent.height * 0.48
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.10 : 0.22) }
            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.03 : 0.06) }
        }
    }

    // card mode: the cover, blurred, behind everything
    Item {
        anchors.fill: parent
        visible: mini.card
        clip: true
        Image {
            id: backSrc
            anchors.centerIn: parent
            width: Math.max(parent.width, parent.height) + 80
            height: width
            source: store.track ? store.track.image : ""
            sourceSize: Qt.size(200, 200)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        MultiEffect {
            anchors.fill: backSrc
            source: backSrc
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            brightness: Theme.dark ? -0.3 : -0.1
            saturation: Theme.dark ? 0.0 : 0.3
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.25 : 0.05) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.55 : 0.25) }
            }
        }
    }

    component Glow: Text {
        color: Theme.glassTextC
        font.family: Theme.font
        elide: Text.ElideRight
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Theme.glassGlowC; shadowBlur: 1.0; shadowOpacity: 1.0; shadowScale: 1.08 }
    }
    component Track3: Column {       // 3px fill, same as the full player
        Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#f4f4f4" : "#84c5ff" }
        Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#a8a8a8" : "#0f41cd" }
        Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#dcdcdc" : "#6e96ff" }
    }
    component Btn: SkinButton {
        hasDisabled: false
        Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_hover.png"); z: -1 }
    }

    // ---- seek bar ----------------------------------------------------------
    Item {
        id: seek
        x: mini.card ? 16 : 10
        y: mini.card ? mini.height - 84 : 4
        width: mini.width - 2 * x
        height: 5
        Rectangle { anchors.fill: parent; color: "transparent"; border.color: Qt.rgba(1, 1, 1, 0.5) }
        Rectangle { anchors.fill: parent; anchors.margins: 1; color: "transparent"; border.color: Qt.rgba(92 / 255, 92 / 255, 92 / 255, 0.5) }
        Item {
            x: 1; y: 1; height: 3; clip: true
            width: Math.max(0, (seek.width - 2) * (sma.pressed ? sma.dragFrac : mini.frac))
            Track3 { width: parent.width }
            Image { anchors.right: parent.right; source: Theme.img("playerbar/pbfillend.png"); smooth: false; visible: parent.width > 15 }
        }
        Image {
            visible: store.track !== null && (sma.containsMouse || sma.pressed)
            x: 1 + (seek.width - 2) * (sma.pressed ? sma.dragFrac : mini.frac) - width / 2
            y: -2
            smooth: false
            source: Theme.img("playerbar/" + (sma.pressed ? "seekhandle_pressed" : "seekhandle_hover") + ".png")
        }
        MouseArea {
            id: sma
            anchors.fill: parent
            anchors.topMargin: -4
            anchors.bottomMargin: -5
            hoverEnabled: true
            enabled: store.track !== null
            property real dragFrac: 0
            function f(mx) { return Math.max(0, Math.min(1, (mx - 1) / (seek.width - 2))); }
            onPressed: (m) => dragFrac = f(m.x)
            onPositionChanged: (m) => { if (pressed) dragFrac = f(m.x); }
            onReleased: (m) => { if (store.track) { store.seekTo(f(m.x) * store.track.durationMs); mini.frac = f(m.x); } }
        }
    }

    // ---- cover + title -------------------------------------------------------
    Art {
        id: art
        readonly property real big: Math.max(60, Math.min(mini.width - 40, mini.height - 170))
        x: mini.card ? (mini.width - width) / 2 : 10
        y: mini.card ? 14 : 16 + (mini.height - 70) / 2
        width: mini.card ? big : Math.min(42, mini.height - 24)
        height: width
        source: store.track ? store.track.image : ""
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: mini.restore() }
    }
    Column {
        visible: mini.showText
        x: art.x + art.width + 8
        y: 18 + (mini.height - 70) / 2
        width: cap.x - x - 8
        Glow { width: parent.width; text: store.track ? store.track.name : "Nothing playing"; font.pixelSize: 12; font.bold: true }
        Glow { width: parent.width; text: store.track ? store.track.artists : ""; font.pixelSize: 11 }
        Glow { width: parent.width; text: store.track ? Theme.msToTime(mini.frac * store.track.durationMs) + " / " + Theme.msToTime(store.track.durationMs) : ""; font.pixelSize: 10; opacity: 0.85 }
    }
    // card mode: title, artist and time between the cover and the seek bar
    Column {
        visible: mini.card
        x: 16
        width: mini.width - 32
        y: art.y + art.height + 8
        spacing: 1
        Glow { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: store.track ? store.track.name : "Nothing playing"; font.pixelSize: 15; font.bold: true }
        Glow { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: store.track ? store.track.artists : ""; font.pixelSize: 12 }
    }
    Glow {
        visible: mini.card && store.track !== null
        x: seek.x
        y: seek.y + 8
        width: seek.width
        text: store.track ? Theme.msToTime(mini.frac * store.track.durationMs) : ""
        font.pixelSize: 10
    }
    Glow {
        visible: mini.card && store.track !== null
        x: seek.x
        y: seek.y + 8
        width: seek.width
        horizontalAlignment: Text.AlignRight
        text: store.track ? Theme.msToTime(store.track.durationMs) : ""
        font.pixelSize: 10
    }

    // ---- transport capsule (bg_small: stretched ends, fixed centre bulge) -----
    Item {
        id: cap
        // centred, but never over the cover in the strip layout
        x: Math.round(mini.card ? (mini.width - width) / 2
                                : Math.max((mini.width - width) / 2, art.x + art.width + 6))
        y: mini.card ? mini.height - 62 : 13 + (mini.height - 70) / 2
        width: mini.compact ? 270 : 364
        height: 51
        readonly property int cx: width / 2                  // orb centre: middle of the capsule
        readonly property string bg: Theme.img("playerbar/bg_small.png")
        Item {      // capsule background; custom colors: recolored with the frame hue (cached)
            anchors.fill: parent
            layer.enabled: Theme.custom
            layer.effect: MultiEffect { colorization: 0.8; colorizationColor: Theme.frameHue }
            Image { x: 0; width: 20; height: 51; source: cap.bg; sourceClipRect: Qt.rect(0, 0, 20, 51); smooth: false }
            // bg_small's bulge is centred at x = 130.5; the 69px centre piece keeps it whole
            Image { x: 20; width: cap.cx - 35 - 20; height: 51; source: cap.bg; sourceClipRect: Qt.rect(20, 0, 76, 51); fillMode: Image.Stretch }
            Image { x: cap.cx - 35; width: 69; height: 51; source: cap.bg; sourceClipRect: Qt.rect(96, 0, 69, 51); smooth: false }
            Image { x: cap.cx + 34; width: cap.width - 20 - cap.cx - 34; height: 51; source: cap.bg; sourceClipRect: Qt.rect(165, 0, 83, 51); fillMode: Image.Stretch }
            Image { x: cap.width - 20; width: 20; height: 51; source: cap.bg; sourceClipRect: Qt.rect(248, 0, 20, 51); smooth: false }
        }

        Btn {
            visible: !mini.compact
            x: cap.cx - 168; y: 13
            base: store.shuffle || store.smartOn ? "playerbar/shuffle_active" : "playerbar/shuffle"
            hoverName: base; pressedName: base
            tip: store.smartOn ? "Smart Shuffle on. Click to turn shuffle off" : store.shuffle ? "Shuffle on. Click for Smart Shuffle" : "Turn shuffle on"
            onClicked: store.cycleShuffle()
        }
        Btn {
            visible: !mini.compact
            x: cap.cx - 137; y: 13
            base: store.repeat !== "off" ? "playerbar/repeat_active" : "playerbar/repeat"
            hoverName: base; pressedName: base
            tip: store.repeat === "off" ? "Repeat all" : store.repeat === "context" ? "Repeat one" : "Turn repeat off"
            onClicked: store.cycleRepeat()
            Text { visible: store.repeat === "track"; anchors.right: parent.right; anchors.bottom: parent.bottom; text: "1"; font.pixelSize: 8; font.bold: true; color: Theme.dark ? "#ffffff" : "#1a56c4" }
        }
        Btn { x: cap.cx - 97; y: 13; base: "playerbar/stop"; hoverName: base; pressedName: base; tip: "Stop"; onClicked: store.stop() }
        SkinButton { x: cap.cx - 63; y: 13; base: "playerbar/prev"; tip: "Previous"; onClicked: store.previous() }
        SkinButton { x: cap.cx + 11; y: 13; base: "playerbar/next"; tip: "Next"; onClicked: store.next() }
        Image {
            x: cap.cx - 24; y: 2
            source: Theme.img("playerbar/play_31_glow.png")
            visible: playBtn.hovered
        }
        SkinButton {
            id: playBtn
            tinted: true
            x: cap.cx - 15; y: 10
            base: store.playing ? "playerbar/pause_31" : "playerbar/play_31"
            hasDisabled: false
            tip: store.playing ? "Pause" : "Play"
            onClicked: store.playPause()
        }
        Btn {
            x: cap.cx + 74; y: 13
            base: store.volume === 0 ? "playerbar/vol_muted" : store.volume < 34 ? "playerbar/vol_low" : store.volume < 67 ? "playerbar/vol_mid" : "playerbar/vol_high"
            hoverName: base; pressedName: base
            tip: store.volume === 0 ? "Unmute" : "Mute"
            onClicked: store.toggleMute()
        }
        Item {
            id: vol
            visible: !mini.compact
            x: cap.cx + 102; y: 24
            width: 58; height: 5
            property real v: vma.pressed ? vma.dragV : store.volume / 100
            Rectangle { anchors.fill: parent; color: "transparent"; border.color: Qt.rgba(1, 1, 1, 0.5) }
            Rectangle { anchors.fill: parent; anchors.margins: 1; color: "transparent"; border.color: Qt.rgba(92 / 255, 92 / 255, 92 / 255, 0.5) }
            Track3 { x: 1; y: 1; width: (vol.width - 2) * vol.v }
            Image {
                x: (vol.width - 2) * vol.v - width / 2 + 1
                y: -4
                smooth: false
                source: Theme.img("playerbar/" + (vma.pressed ? "volhandle_pressed" : vma.containsMouse ? "volhandle_hover" : "volhandle") + ".png")
            }
            MouseArea {
                id: vma
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                property real dragV: 0
                function f(mx) { return Math.max(0, Math.min(1, (mx - 7) / (vol.width - 2))); }
                onPressed: (m) => { dragV = f(m.x); store.setVolumeLive(Math.round(dragV * 100)); }
                onPositionChanged: (m) => { if (pressed) { dragV = f(m.x); store.setVolumeLive(Math.round(dragV * 100)); } }
                onReleased: (m) => store.setVolume(Math.round(f(m.x) * 100))
                onWheel: (w) => store.setVolume(Math.max(0, Math.min(100, store.volume + (w.angleDelta.y > 0 ? 5 : -5))))
            }
        }
    }

    // ---- like + back to full player -------------------------------------------
    Row {
        visible: mini.showExtras
        anchors.right: parent.right
        anchors.rightMargin: 10
        y: mini.card ? 10 : 28 + (mini.height - 70) / 2
        spacing: 8
        Item {
            width: 21; height: 21
            Canvas {
                id: heart
                anchors.centerIn: parent
                width: 16; height: 16
                property bool on: store.track !== null && store.isLiked(store.track.id)
                property bool hot: hma.containsMouse
                onOnChanged: requestPaint()
                onHotChanged: requestPaint()
                onPaint: Glyphs.paint(getContext("2d"), on ? "heartfull" : "heart", width, height,
                                      on ? (Theme.dark ? "#ffffff" : "#1e9bff") : (hot ? Theme.glassTextC : (Theme.dark ? "#c8c8c8" : "#2b5f8f")))
            }
            MouseArea { id: hma; anchors.fill: parent; hoverEnabled: true; enabled: store.track !== null; onClicked: store.setLiked(store.track, !heart.on) }
            ToolTipLite { text: heart.on ? "Remove from Liked Songs" : "Save to Liked Songs"; shown: hma.containsMouse }
        }
        SkinButton {
            base: "playerbar/miniplayer"
            hasDisabled: false
            tip: "Back to full player"
            onClicked: mini.restore()
            Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_21_hover.png"); z: -1 }
        }
    }

    // space bar: play / pause (Keys only attaches to Items, not the Window)
    Item {
        focus: true
        Keys.onSpacePressed: store.playPause()
    }
}
