import QtQuick

// Cover art with a framed placeholder while loading or when there is none.
Item {
    id: art
    property string source: ""
    property bool dark: false
    property bool round: false
    property bool reflection: false
    property color fadeTo: Theme.stage2
    readonly property color fadeTo0: Qt.rgba(fadeTo.r, fadeTo.g, fadeTo.b, 0)
    property int decode: Math.max(64, Math.ceil(Math.max(width, height) * 1.5))

    Rectangle {
        id: frame
        width: art.width
        height: art.height
        radius: art.round ? width / 2 : 2
        clip: true
        border.color: Theme.artEdge
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.art0 }
            GradientStop { position: 1; color: Theme.art1 }
        }

        Canvas {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.42
            height: width
            visible: img.status !== Image.Ready
            property color col: Theme.artGlyph
            onColChanged: requestPaint()
            onPaint: Glyphs.paint(getContext("2d"), "note", width, height, col)
        }

        Image {
            id: img
            anchors.fill: parent
            anchors.margins: 1
            source: art.source
            asynchronous: true
            cache: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: art.decode
            sourceSize.height: art.decode
            visible: status === Image.Ready
            smooth: true
            layer.enabled: art.round
        }
    }

    // floor reflection, as on the Now Playing screens of the era
    Item {
        visible: art.reflection && img.status === Image.Ready
        anchors.top: frame.bottom
        anchors.topMargin: 2
        width: art.width
        height: art.height * 0.35
        clip: true
        Image {
            width: art.width
            height: art.height
            source: art.source
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: art.decode
            sourceSize.height: art.decode
            opacity: 0.28
            transform: Scale { origin.y: art.height / 2; yScale: -1 }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: art.fadeTo0 }
                GradientStop { position: 1; color: art.fadeTo }
            }
        }
    }
}
