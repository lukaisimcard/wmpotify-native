import QtQuick

// The big round glossy Play/Pause orb in the middle of the transport bar.
Item {
    id: orb
    property bool playing: false
    property int size: 46
    signal clicked
    width: size + 10
    height: size + 10

    // soft outer glow on hover (stacked rings instead of a shader: cheap to draw)
    Repeater {
        model: 4
        Rectangle {
            anchors.centerIn: parent
            width: orb.size + 2 + index * 3
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: Theme.glow
            opacity: ma.containsMouse ? (0.32 - index * 0.07) : (orb.playing ? (0.14 - index * 0.03) : 0)
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
    }

    Rectangle {
        id: body
        anchors.centerIn: parent
        width: orb.size
        height: width
        radius: width / 2
        border.width: 1
        border.color: Theme.orbEdge
        gradient: Gradient {
            GradientStop { position: 0.0; color: ma.pressed ? Theme.orb1 : Theme.orb0 }
            GradientStop { position: 0.5; color: ma.pressed ? Theme.orb2 : Theme.orb1 }
            GradientStop { position: 0.51; color: Theme.orb2 }
            GradientStop { position: 1.0; color: ma.containsMouse ? Theme.orb3Hot : Theme.orb3 }
        }

        // blue rim
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: ma.containsMouse ? Theme.glowSoft : Theme.orbRim
            opacity: 0.85
        }
        // top gloss
        Rectangle {
            x: parent.width * 0.16
            y: parent.height * 0.06
            width: parent.width * 0.68
            height: parent.height * 0.42
            radius: height / 2
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.55) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.02) }
            }
        }
        Canvas {
            id: g
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: orb.playing ? 0 : 1
            width: orb.size * 0.46
            height: width
            property bool p: orb.playing
            property bool h: ma.containsMouse
            onPChanged: requestPaint()
            onHChanged: requestPaint()
            property bool dk: Theme.dark
            onDkChanged: requestPaint()
            onPaint: Glyphs.paint(getContext("2d"), orb.playing ? "pause" : "play", width, height, "#ffffff")
        }
    }

    MouseArea {
        id: ma
        anchors.fill: body
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: orb.clicked()
    }
    ToolTipLite { text: orb.playing ? "Pause" : "Play"; shown: ma.containsMouse }
}
