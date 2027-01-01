import QtQuick
import QtQuick.Effects

// WMPotify player bar on Aero glass: 3px seek track, track info and time
// with glowing text, the 404x51 transport capsule, and the 21px extra
// buttons on the right. Positions measured from WMPotify's own layout.
Item {
    id: bar
    height: 70                         // 60px bar plus the seek track above it

    property real pos: 0
    // Ticks at least 4x a second for the seek bar, and lands just after each
    // whole second so the time text changes on the beat, not up to 250 ms late.
    Timer {
        id: posTick
        interval: 250
        running: store.playing && bar.visible
        repeat: true
        onTriggered: {
            var p = store.position();
            bar.pos = p;
            interval = Math.max(40, Math.min(250, 1000 - (p % 1000) + 8));
        }
    }
    Connections {
        target: store
        function onProgressMsChanged() { bar.pos = store.position(); }
    }
    readonly property real frac: store.track && store.track.durationMs > 0 ? Math.min(1, bar.pos / store.track.durationMs) : 0

    // text that sits on the glass: black with a soft white glow
    component GlowText: Text {
        color: Theme.glassTextC
        font.family: Theme.font
        font.pixelSize: 12
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.glassGlowC
            shadowBlur: 1.0
            shadowOpacity: 1.0
            shadowScale: 1.08
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            blurMax: 16
        }
    }

    // ---- seek track ------------------------------------------------------
    Item {
        id: seek
        x: 17
        y: 2
        width: bar.width - 34
        height: 5
        Rectangle {           // outer light outline
            anchors.fill: parent
            color: "transparent"
            border.color: Qt.rgba(1, 1, 1, 0.5)
        }
        Rectangle {           // inner dark border
            anchors.fill: parent
            anchors.margins: 1
            color: "transparent"
            border.color: Qt.rgba(92 / 255, 92 / 255, 92 / 255, 0.5)
        }
        Item {
            id: fill
            x: 1; y: 1
            height: 3
            width: Math.max(0, (seek.width - 2) * bar.frac)
            clip: true
            Column {
                width: parent.width
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#f4f4f4" : "#84c5ff" }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#a8a8a8" : "#0f41cd" }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#dcdcdc" : "#6e96ff" }
            }
            Image { anchors.right: parent.right; source: Theme.img("playerbar/pbfillend.png"); smooth: false; visible: parent.width > 15 }
        }
        Image {
            id: handle
            visible: store.track !== null && (sma.containsMouse || sma.pressed)
            x: 1 + (seek.width - 2) * (sma.pressed ? sma.dragFrac : bar.frac) - width / 2
            y: -2
            smooth: false
            source: Theme.img("playerbar/" + (sma.pressed ? "seekhandle_pressed" : "seekhandle_hover") + ".png")
        }
        MouseArea {
            id: sma
            anchors.fill: parent
            anchors.topMargin: -5
            anchors.bottomMargin: -5
            hoverEnabled: true
            enabled: store.track !== null
            property real dragFrac: 0
            function f(mx) { return Math.max(0, Math.min(1, (mx - 1) / (seek.width - 2))); }
            onPressed: (m) => dragFrac = f(m.x)
            onPositionChanged: (m) => { if (pressed) dragFrac = f(m.x); }
            onReleased: (m) => { if (store.track) store.seekTo(f(m.x) * store.track.durationMs); }
        }
    }

    // ---- left: cover, title, like ----------------------------------------
    Item {
        id: left
        x: 6
        y: 10
        width: cap.x - 12
        height: 60
        Art {
            id: cover
            x: 0
            y: 13
            width: 34
            height: 34
            source: store.track ? store.track.image : ""
            MouseArea { anchors.fill: parent; onClicked: ui.tab = 0 }
        }
        GlowText {
            id: title
            anchors.left: cover.right
            anchors.leftMargin: 8
            anchors.verticalCenter: cover.verticalCenter
            width: Math.min(implicitWidth, Math.max(40, timeText.x - x - 50))
            elide: Text.ElideRight
            text: store.track ? store.track.name : ""
        }
        Canvas {
            id: likeBtn
            anchors.left: title.right
            anchors.leftMargin: 12
            anchors.verticalCenter: cover.verticalCenter
            width: 16; height: 16
            visible: store.track !== null
            property bool on: store.track !== null && store.isLiked(store.track.id)
            onOnChanged: requestPaint()
            onPaint: Glyphs.paint(getContext("2d"), on ? "heartfull" : "heart", width, height, on ? (Theme.dark ? "#ffffff" : "#1e9bff") : (Theme.dark ? "#c8c8c8" : "#2b5f8f"))
            MouseArea { anchors.fill: parent; onClicked: store.setLiked(store.track, !parent.on) }
        }
        GlowText {
            id: timeText
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: cover.verticalCenter
            text: store.track ? pad(bar.pos) + " / " + pad(store.track.durationMs) : ""
            function pad(ms) {
                var s = Math.floor(ms / 1000), m = Math.floor(s / 60);
                s = s % 60;
                return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
            }
        }
    }

    // ---- centre: the transport capsule -----------------------------------
    Item {
        id: cap
        width: 404
        height: 51
        x: Math.round((bar.width - width) / 2)
        y: 15
        Image {     // custom colors: recolored with the frame hue (drawn once, cached)
            source: Theme.img("playerbar/bg_large.png"); smooth: false
            layer.enabled: Theme.custom
            layer.effect: MultiEffect { colorization: 0.8; colorizationColor: Theme.frameHue }
        }

        SkinButton {
            x: 16; y: 13
            base: store.shuffle || store.smartOn ? "playerbar/shuffle_active" : "playerbar/shuffle"
            hoverName: base; pressedName: base; hasDisabled: false
            tip: store.smartOn ? "Smart Shuffle on. Click to turn shuffle off"
                 : store.shuffle ? "Shuffle on. Click for Smart Shuffle" : "Turn shuffle on"
            onClicked: store.cycleShuffle()
            Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_hover.png"); z: -1 }
            Canvas {                    // Smart Shuffle: small sparkle at the top right
                visible: store.smartOn
                x: parent.width - 9; y: 0
                width: 9; height: 9
                onPaint: {
                    var c = getContext("2d");
                    c.reset();
                    c.fillStyle = Theme.dark ? "#ffffff" : "#1a56c4";
                    var m = 4.5, r = 4.5, q = 1.2;
                    c.beginPath();
                    c.moveTo(m, m - r); c.lineTo(m + q, m - q); c.lineTo(m + r, m); c.lineTo(m + q, m + q);
                    c.lineTo(m, m + r); c.lineTo(m - q, m + q); c.lineTo(m - r, m); c.lineTo(m - q, m - q);
                    c.closePath();
                    c.fill();
                }
            }
        }
        SkinButton {
            x: 47; y: 13
            base: store.repeat !== "off" ? "playerbar/repeat_active" : "playerbar/repeat"
            hoverName: base; pressedName: base; hasDisabled: false
            tip: store.repeat === "off" ? "Turn repeat on" : (store.repeat === "track" ? "Repeat this song" : "Repeat all")
            onClicked: store.cycleRepeat()
            Text { visible: store.repeat === "track"; anchors.right: parent.right; anchors.bottom: parent.bottom; text: "1"; font.pixelSize: 8; font.bold: true; color: Theme.dark ? "#ffffff" : "#1a56c4" }
            Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_hover.png"); z: -1 }
        }
        SkinButton {
            x: 93; y: 12
            base: "playerbar/stop"; hoverName: base; pressedName: base
            enabled: store.track !== null
            tip: "Stop"
            onClicked: store.stop()
            Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_hover.png"); z: -1 }
        }
        SkinButton { x: 127; y: 13; base: "playerbar/prev"; tip: "Previous"; onClicked: store.previous() }
        SkinButton { x: 220; y: 13; base: "playerbar/next"; tip: "Next"; onClicked: store.next() }
        Image {
            x: 174; y: 0
            source: Theme.img("playerbar/play_glow.png")
            smooth: false
            visible: playBtn.hovered
        }
        SkinButton {
            id: playBtn
            x: 179; y: 4
            tinted: true
            base: store.playing ? "playerbar/pause" : "playerbar/play"
            tip: store.playing ? "Pause" : "Play"
            onClicked: store.playPause()
        }
        SkinButton {
            x: 283; y: 13
            base: store.volume === 0 ? "playerbar/vol_muted" : store.volume < 34 ? "playerbar/vol_low" : store.volume < 67 ? "playerbar/vol_mid" : "playerbar/vol_high"
            hoverName: base; pressedName: base; hasDisabled: false
            tip: store.volume === 0 ? "Unmute" : "Mute"
            onClicked: store.toggleMute()
            Image { anchors.fill: parent; visible: parent.hovered; source: Theme.img("playerbar/btn_hover.png"); z: -1 }
        }
        // volume slider: bg_large already draws the track (x 321-388, y 23-27);
        // only the 3px fill and the bitmap handle go on top of it
        Item {
            id: vol
            x: 321; y: 23
            width: 68; height: 5
            property real v: vma.pressed ? vma.dragV : store.volume / 100
            Column {
                x: 1; y: 1
                width: (vol.width - 2) * vol.v
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#f4f4f4" : "#84c5ff" }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#a8a8a8" : "#0f41cd" }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? "#dcdcdc" : "#6e96ff" }
            }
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

    // ---- right: extra 21px buttons ----------------------------------------
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 33
        spacing: 8
        component Extra: SkinButton {
            hasDisabled: false
            Image { anchors.fill: parent; z: -1; smooth: false; visible: parent.hovered || parent.pressed
                    source: Theme.img("playerbar/" + (parent.pressed ? "btn_21_pressed" : "btn_21_hover") + ".png") }
        }
        Extra {
            readonly property bool elsewhere: store.deviceName !== "" && store.deviceName !== store.localName
            base: elsewhere ? "playerbar/connect_phone" : "playerbar/connect"
            hoverName: elsewhere ? base : "playerbar/connect_hover"
            pressedName: elsewhere ? base : "playerbar/connect_pressed"
            tip: elsewhere ? "Playing on " + store.deviceName : "Connect to a device"
            onClicked: devicesMenu.visible ? devicesMenu.visible = false : devicesMenu.open()
        }
        Extra { base: "playerbar/npv"; hoverName: base + "_hover"; tip: "Now Playing"; onClicked: ui.tab = ui.tab === 0 ? 1 : 0 }
        Extra { base: "playerbar/lyrics"; tip: "Lyrics"; onClicked: ui.tab = ui.tab === 2 ? 1 : 2 }
        Extra { base: "playerbar/queue"; tip: "Show or hide the list pane"; onClicked: ui.listPane = !ui.listPane
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.bottom; anchors.topMargin: 2; width: 3; height: 3; radius: 1.5; color: Theme.dark ? "#ffffff" : "#1e7bdc"; visible: ui.listPane } }
        Extra { base: "playerbar/miniplayer"; tip: "Switch to mini player"; onClicked: ui.mini = true }
        Extra { base: win.visibility === Window.FullScreen ? "playerbar/fullscreen_exit" : "playerbar/fullscreen"; tip: "Full screen"
                onClicked: win.visibility = (win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen) }
    }
}
