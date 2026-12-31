import QtQuick
import QtQuick.Effects

// WMPotify / WMP11 top bar: black glass strip, back/forward orb pair,
// bitmap tabs with the WMP11 separator, and the user button on the right.
Item {
    id: top
    height: 36
    signal searchRequested
    // custom colors: the whole bar (strip, orbs, tabs, buttons) is recolored
    // as one piece with the frame color, so every part keeps the same hue and
    // shading. Drawn once and cached; off (no cost) without custom colors.
    layer.enabled: Theme.custom
    layer.effect: MultiEffect { colorization: 0.8; colorizationColor: Theme.frameHue }

    Image {
        anchors.fill: parent
        source: Theme.img("topbar/bgstrip.png")
        fillMode: Image.TileHorizontally
        smooth: false
    }
    BorderImage {
        anchors.fill: parent
        source: Theme.img("topbar/bg.png")
        border { left: 2; right: 2; top: 2; bottom: 2 }
        smooth: false
    }

    // back / forward: one 59x35 bitmap, left half back, right half forward
    component NavHalf: Item {
        id: nh
        property bool forward: false
        property bool can: false
        signal go
        width: forward ? 29 : 30
        height: 35
        clip: true
        Image {
            x: nh.forward ? -30 : 0
            smooth: false
            source: Theme.img("topbar/" + (!nh.can ? "nav_disabled" : nma.pressed ? "nav_pressed" : nma.containsMouse ? "nav_hover" : "nav") + ".png")
        }
        MouseArea { id: nma; anchors.fill: parent; hoverEnabled: true; enabled: nh.can; onClicked: nh.go() }
    }
    Row {
        x: 7
        y: 0
        NavHalf { can: store.histPos > 0; onGo: { ui.tab = 1; store.back(); } }
        NavHalf { forward: true; can: store.histPos < store.history.length - 1; onGo: { ui.tab = 1; store.forward(); } }
    }

    component Tab: Item {
        id: t
        property string text: ""
        property bool active: false
        signal clicked
        width: Math.max(99, label.implicitWidth + 30)
        height: 36
        BorderImage {
            anchors.fill: parent
            visible: t.active || tma.containsMouse
            source: Theme.img("topbar/" + (t.active ? (tma.pressed ? "tab_active_pressed" : tma.containsMouse ? "tab_active_hover" : "tab_active")
                                                  : (tma.pressed ? "tab_pressed" : "tab_hover")) + ".png")
            border { left: 4; right: 4; top: 6; bottom: 2 }
            smooth: false
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: t.text
            color: "white"
            font.family: Theme.font
            font.pixelSize: 13
        }
        MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; onClicked: t.clicked() }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        Tab { text: "Now Playing"; active: ui.tab === 0; onClicked: ui.tab = 0 }
        Image { source: Theme.img("topbar/separator.png"); smooth: false }
        Tab { text: "Home"; active: ui.tab === 1 && store.page.kind === "home"; onClicked: { ui.tab = 1; store.go({ kind: "home", title: "Home" }); } }
        Tab { text: "Search"; active: ui.tab === 1 && store.page.kind === "search"; onClicked: { ui.tab = 1; store.go({ kind: "search", query: "", title: "Search" }); } }
        Tab { text: "Library"; active: ui.tab === 1 && store.page.kind !== "home" && store.page.kind !== "search"; onClicked: { ui.tab = 1; store.go({ kind: "library", title: "Library" }); } }
        Tab { text: "Lyrics"; active: ui.tab === 2; onClicked: ui.tab = 2 }
    }

    // user button (opens the options menu)
    Item {
        id: userBtn
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(64, uLabel.implicitWidth + 20)
        height: 36
        BorderImage {
            anchors.fill: parent
            source: Theme.img("topbar/" + (uma.pressed ? "user_pressed" : uma.containsMouse ? "user_hover" : "user") + ".png")
            border { left: 5; right: 5; top: 10; bottom: 10 }
            smooth: false
        }
        Text {
            id: uLabel
            anchors.centerIn: parent
            text: store.userName !== "" ? store.userName : "Options"
            color: "white"
            font.family: Theme.font
            font.pixelSize: 11
        }
        MouseArea { id: uma; anchors.fill: parent; hoverEnabled: true; onClicked: optionsMenu.visible = !optionsMenu.visible }
    }
}
