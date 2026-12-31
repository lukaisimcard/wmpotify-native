import QtQuick
import QtQuick.Effects

// Button drawn from skin bitmaps: base name plus _hover / _pressed /
// _disabled variants (missing variants fall back to the base image).
Item {
    id: b
    property string base: ""             // e.g. "playerbar/next"
    property string hoverName: base + "_hover"
    property string pressedName: base + "_pressed"
    property string disabledName: base + "_disabled"
    property bool hasDisabled: true
    property bool hasPressed: true
    property string tip: ""
    property bool tinted: false          // custom colors: recolor the bitmap with the frame hue
    property alias hovered: ma.containsMouse
    property alias pressed: ma.pressed
    signal clicked
    width: img.implicitWidth
    height: img.implicitHeight

    Image {
        id: img
        anchors.centerIn: parent
        cache: true
        smooth: false
        source: Theme.img((!b.enabled && b.hasDisabled ? b.disabledName
                         : ma.pressed && b.hasPressed ? b.pressedName
                         : ma.containsMouse ? b.hoverName : b.base) + ".png")
        layer.enabled: b.tinted && Theme.custom
        layer.effect: MultiEffect { colorization: 0.8; colorizationColor: Theme.frameHue }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabled
        onClicked: b.clicked()
    }
    ToolTipLite { text: b.tip; shown: ma.containsMouse && b.tip !== "" }
}
