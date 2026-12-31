import QtQuick
import QtQuick.Effects

// Now Playing / Lyrics stage: black with the current cover blurred behind,
// then either the visualizer, the big cover, or WMPotify-style big lyrics.
Rectangle {
    id: st
    property bool lyrics: false
    color: "#000000"
    clip: true

    Image {
        id: bgArt
        anchors.centerIn: parent
        width: Math.max(parent.width, parent.height) * 1.2
        height: width
        source: store.track ? store.track.image : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(160, 160)
        visible: false
    }
    MultiEffect {
        anchors.fill: bgArt
        source: bgArt
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        brightness: -0.35
        saturation: -0.6
        opacity: store.track ? 0.75 : 0
        Behavior on opacity { NumberAnimation { duration: 500 } }
    }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35) }

    Lyrics {
        anchors.fill: parent
        visible: st.lyrics
        active: visible && st.visible
        big: true
    }

    Item {
        anchors.fill: parent
        visible: !st.lyrics
        Visualizer {
            anchors.fill: parent
            anchors.leftMargin: 40
            anchors.rightMargin: 40
            anchors.topMargin: 30
            visible: ui.npMode === "bars" && st.visible
        }
        Column {
            visible: ui.npMode !== "bars"
            anchors.centerIn: parent
            spacing: 14
            Art {
                anchors.horizontalCenter: parent.horizontalCenter
                property real s: Math.min(st.width - 80, st.height - 120)
                width: s; height: s
                source: store.track ? store.track.image : ""
                reflection: true
                fadeTo: "#000000"
            }
        }
        // view switch, bottom-left like WMP's visualization menu
        Row {
            x: 14
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            spacing: 14
            Repeater {
                model: [["Album Art", "art"], ["Bars", "bars"]]
                Text {
                    required property var modelData
                    text: modelData[0]
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.underline: vm.containsMouse
                    color: ui.npMode === modelData[1] ? "#ffffff" : "#8a8a8a"
                    MouseArea { id: vm; anchors.fill: parent; hoverEnabled: true; onClicked: ui.npMode = parent.modelData[1] }
                }
            }
        }
    }
}
