import QtQuick
import QtQuick.Effects

// Home / search card: square cover with a soft drop shadow, name and
// subtitle under it. Artists get a round picture.
Item {
    id: c
    property var item: null
    property int size: 136
    signal activated
    width: size
    height: size + 46

    Item {
        id: artBox
        width: c.size
        height: c.size
        Rectangle {          // shadow
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.leftMargin: 3
            anchors.rightMargin: -3
            anchors.bottomMargin: -3
            radius: c.item && c.item.kind === "artist" ? width / 2 : 0
            color: Qt.rgba(0, 0, 0, 0.18)
        }
        Art {
            anchors.fill: parent
            round: c.item && c.item.kind === "artist"
            source: c.item ? (c.item.image || "") : ""
        }
        Rectangle {
            anchors.fill: parent
            visible: ma.containsMouse
            radius: c.item && c.item.kind === "artist" ? width / 2 : 0
            color: Qt.rgba(1, 1, 1, 0.12)
            border.color: Qt.rgba(1, 1, 1, 0.35)
        }
    }
    Text {
        id: n
        anchors.top: artBox.bottom
        anchors.topMargin: 6
        width: c.size
        text: c.item ? c.item.name : ""
        elide: Text.ElideRight
        font.family: Theme.font
        font.pixelSize: 13
        color: Theme.wmpText
    }
    Text {
        anchors.top: n.bottom
        width: c.size
        text: c.item ? (c.item.sub || "") : ""
        elide: Text.ElideRight
        maximumLineCount: 2
        wrapMode: Text.WordWrap
        font.family: Theme.font
        font.pixelSize: 12
        color: Theme.wmpSub
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: c.activated()
        onDoubleClicked: if (c.item) store.playContext(c.item.kind, c.item.id, "")
    }
}
