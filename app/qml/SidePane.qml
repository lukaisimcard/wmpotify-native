import QtQuick
import QtQuick.Controls.Basic

// WMPotify right sidebar: cover art with the track link under it, a
// "Now Playing" list header with the red clear button, and 19px queue rows
// ("title - artist", time on the right, current track in blue with a marker).
Rectangle {
    id: sp
    color: Theme.wmpWindow
    Rectangle { anchors.left: parent.left; width: 1; height: parent.height; color: Theme.wmpSepShadow }
    Rectangle { x: 1; width: 1; height: parent.height; color: Theme.wmpSepLight }

    Timer {
        interval: 20000
        repeat: true
        running: sp.visible && store.playing
        onTriggered: store.refreshQueue()
    }
    onVisibleChanged: if (visible) store.refreshQueue()

    // close (hide pane) arrow, top right
    SkinButton {
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 8
        base: "sidebar/sbclose"; hoverName: base; pressedName: base; hasDisabled: false
        tip: "Hide list pane"
        onClicked: ui.listPane = false
    }

    Column {
        id: head
        y: 10
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 3
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 98; height: 98
            Image {
                anchors.fill: parent
                anchors.margins: 1
                visible: !store.track
                source: Theme.img("sidebar/album_art_placeholder.png")
            }
            Art {
                anchors.fill: parent
                anchors.margins: 1
                visible: store.track !== null
                source: store.track ? store.track.image : ""
            }
            Rectangle { anchors.fill: parent; color: "transparent"; border.color: Qt.rgba(0, 0, 0, 0.25) }
            MouseArea { anchors.fill: parent; onClicked: ui.tab = 0 }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, sp.width - 20)
            elide: Text.ElideRight
            text: store.track ? store.track.album : ""
            font.family: Theme.font
            font.pixelSize: 12
            color: Theme.wmpHilight
            MouseArea { anchors.fill: parent; enabled: store.track !== null; cursorShape: Qt.PointingHandCursor
                        onClicked: { ui.tab = 1; store.go({ kind: "album", id: store.track.albumId, title: store.track.album }); } }
        }
    }

    // separator under the art
    Rectangle { id: sep1; y: head.y + head.height + 10; x: 2; width: parent.width - 2; height: 1; color: Theme.wmpSepShadow }
    Rectangle { y: sep1.y + 1; x: 2; width: parent.width - 2; height: 1; color: Theme.wmpSepLight }

    // list header: "Now Playing ▾" and the clear button
    Item {
        id: listHead
        y: sep1.y + 6
        width: parent.width
        height: 22
        Row {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text { text: "Now Playing"; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpText }
            Text { text: "\u25BE"; font.pixelSize: 10; color: Theme.wmpText; anchors.verticalCenter: parent.verticalCenter }
        }
        SkinButton {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            base: "sidebar/clear"; hoverName: base; pressedName: base
            hasDisabled: true
            enabled: false
            tip: "Spotify does not allow clearing the queue"
        }
    }

    ListView {
        id: q
        anchors.top: listHead.bottom
        anchors.topMargin: 2
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBarXP {}
        model: store.track ? [store.track].concat(store.queue) : store.queue
        delegate: Rectangle {
            id: qr
            required property var modelData
            required property int index
            readonly property bool current: index === 0 && store.track !== null
            width: q.width - 14
            height: 19
            color: qm.containsMouse ? Theme.wmpQueueHover : "transparent"
            Text {
                visible: qr.current
                x: 1
                anchors.verticalCenter: parent.verticalCenter
                text: "\u25B8"
                font.pixelSize: 9
                color: Theme.wmpHilight
            }
            Text {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 48
                elide: Text.ElideRight
                textFormat: Text.StyledText
                font.family: Theme.font
                font.pixelSize: 12
                color: qr.current ? Theme.wmpHilight : Theme.wmpText
                function esc(t) { return String(t || "").replace(/&/g, "&amp;").replace(/</g, "&lt;"); }
                text: esc(qr.modelData.name) + "<font color='" + (qr.current ? Theme.wmpHilight : Theme.wmpSub) + "'> - " + esc(qr.modelData.artists) + "</font>"
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.msToTime(qr.modelData.durationMs || 0)
                font.family: Theme.font
                font.pixelSize: 12
                color: qr.current ? Theme.wmpHilight : Theme.wmpText
            }
            MouseArea { id: qm; anchors.fill: parent; hoverEnabled: true }
        }
    }
}
