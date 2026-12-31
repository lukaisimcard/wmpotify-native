import QtQuick
import QtQuick.Effects

// Big WMPotify playlist / album / artist header: cover with shadow, the
// kind label, the huge bold title, owner line, then the action row with
// the round play button, shuffle and an in-list search box.
Item {
    id: ph
    property string kind: "Playlist"
    property string title: ""
    property string details: ""
    property string owner: ""
    property string image: ""
    property bool liked: false           // Liked Songs: draw the gradient heart tile
    property bool round: false
    property bool showSearch: true
    signal play
    signal shufflePlay
    signal smartShuffle
    property bool canSmartShuffle: false
    // Save to library / follow: "album", "artist", "playlist" or "" (none)
    property string saveKind: ""
    property string saveId: ""
    property bool saved: false
    function checkSaved() {
        if (saveKind !== "" && saveId !== "")
            store.isSaved(saveKind, saveId, function (s) { if (typeof ph !== "undefined") ph.saved = s; });
    }
    onSaveIdChanged: checkSaved()
    Component.onCompleted: checkSaved()
    signal filter(string q)
    width: parent ? parent.width : 600
    height: 330

    // banner: the cover, blurred and darkened, fading into the page
    Item {
        id: banner
        width: ph.width
        height: ph.height
        clip: true
        visible: ph.image !== "" && !ph.liked
        Image {
            id: bannerSrc
            anchors.centerIn: parent
            width: parent.width + 120
            height: Math.max(parent.height + 120, width * 0.6)
            source: ph.image
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(256, 256)
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: bannerSrc
            source: bannerSrc
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            brightness: Theme.dark ? -0.25 : -0.05
            saturation: Theme.dark ? 0.1 : 0.2
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(Theme.wmpMain.r, Theme.wmpMain.g, Theme.wmpMain.b, Theme.dark ? 0.20 : 0.10) }
                GradientStop { position: 0.35; color: Qt.rgba(Theme.wmpMain.r, Theme.wmpMain.g, Theme.wmpMain.b, Theme.dark ? 0.32 : 0.22) }
                GradientStop { position: 0.65; color: Qt.rgba(Theme.wmpMain.r, Theme.wmpMain.g, Theme.wmpMain.b, Theme.dark ? 0.55 : 0.48) }
                GradientStop { position: 0.85; color: Qt.rgba(Theme.wmpMain.r, Theme.wmpMain.g, Theme.wmpMain.b, 0.82) }
                GradientStop { position: 1.0; color: Theme.wmpMain }
            }
        }
    }

    Item {
        id: cover
        x: 27; y: 33
        width: 168; height: 168
        Rectangle { anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 3; anchors.leftMargin: 3; radius: ph.round ? width / 2 : 0; color: Qt.rgba(0, 0, 0, 0.22) }
        Rectangle {
            anchors.fill: parent
            visible: ph.liked
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.dark ? "#2e2e2e" : "#4a17f5" }
                GradientStop { position: 1; color: Theme.dark ? "#a0a0a0" : "#8fd1d6" }
            }
            Canvas {
                anchors.centerIn: parent
                width: 60; height: 60
                onPaint: Glyphs.paint(getContext("2d"), "heartfull", width, height, "#ffffff")
            }
        }
        Art { anchors.fill: parent; visible: !ph.liked; round: ph.round; source: ph.image }
    }
    Column {
        x: cover.x + cover.width + 20
        y: 38
        width: ph.width - x - 24
        spacing: 2
        Text { text: ph.kind; font.family: Theme.font; font.pixelSize: 14; color: Theme.wmpText }
        Text {
            width: parent.width
            text: ph.title
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: ph.title.length > 22 ? 48 : 74
            font.weight: Font.Black
            font.letterSpacing: -2
            color: Theme.wmpText
            height: 96
            verticalAlignment: Text.AlignVCenter
        }
        Row {
            spacing: 6
            Rectangle {
                visible: ph.owner !== ""
                width: 24; height: 24; radius: 12
                color: Theme.dark ? "#5a5a5a" : "#3b4aa3"
                anchors.verticalCenter: parent.verticalCenter
                Text { anchors.centerIn: parent; text: ph.owner.length ? ph.owner[0].toUpperCase() : ""; color: "white"; font.pixelSize: 12; font.bold: true }
            }
            Text { visible: ph.owner !== ""; text: ph.owner; font.family: Theme.font; font.pixelSize: 14; font.bold: true; color: Theme.wmpText; anchors.verticalCenter: parent.verticalCenter }
            Text { text: (ph.owner !== "" ? "\u2022 " : "") + ph.details; font.family: Theme.font; font.pixelSize: 14; color: Theme.wmpSub; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // action row
    SkinButton {
        x: 27; y: 268
        base: "playerbar/play"
        tip: "Play"
        onClicked: ph.play()
    }
    Canvas {
        x: 97; y: 276
        width: 30; height: 28
        property bool h: sma.containsMouse
        onHChanged: requestPaint()
        onPaint: Glyphs.paint(getContext("2d"), "shuffle", width, height, h ? Theme.wmpHilight : Theme.wmpSub)
        MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: ph.shufflePlay() }
        ToolTipLite { text: "Shuffle play"; shown: sma.containsMouse }
    }
    Canvas {
        visible: ph.canSmartShuffle
        x: 137; y: 274
        width: 30; height: 30
        property bool h: ssa.containsMouse
        onHChanged: requestPaint()
        onPaint: Glyphs.paint(getContext("2d"), "smartshuffle", width, height, h || store.smartOn ? Theme.wmpHilight : Theme.wmpSub)
        Connections { target: store; function onSmartOnChanged() { parent.requestPaint(); } }
        MouseArea { id: ssa; anchors.fill: parent; hoverEnabled: true; onClicked: ph.smartShuffle() }
        ToolTipLite { text: "Smart Shuffle: shuffle with recommended songs mixed in"; shown: ssa.containsMouse }
    }
    Rectangle {                         // Save / Follow
        visible: ph.saveKind !== "" && ph.saveId !== ""
        x: ph.canSmartShuffle ? 182 : 142
        y: 277
        width: saveText.implicitWidth + 26
        height: 26
        radius: 13
        color: svm.containsMouse ? Theme.wmpCardHover : "transparent"
        border.color: ph.saved ? Theme.wmpHilight : Theme.wmpSub2
        Text {
            id: saveText
            anchors.centerIn: parent
            text: ph.saveKind === "album" ? (ph.saved ? "Saved" : "Save to library")
                                          : (ph.saved ? "Following" : "Follow")
            color: ph.saved ? Theme.wmpHilight : Theme.wmpText
            font.family: Theme.font
            font.pixelSize: 12
            font.bold: ph.saved
        }
        MouseArea {
            id: svm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: store.setSaved(ph.saveKind, ph.saveId, ph.title, !ph.saved, function (s) { ph.saved = s; })
        }
    }
    WmpSearch {
        visible: ph.showSearch
        anchors.right: parent.right
        anchors.rightMargin: 24
        y: 280
        placeholder: "Search in " + ph.kind.toLowerCase()
        onTextChanged: ph.filter(text)
    }
}
