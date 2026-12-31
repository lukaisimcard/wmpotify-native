import QtQuick

// One row of a Vista-style drop-down menu.
Rectangle {
    id: mi
    property string text: ""
    signal clicked
    width: parent ? parent.width : 200
    height: 24
    radius: 3
    color: "transparent"
    border.color: ma.containsMouse ? Theme.menuHotEdge : "transparent"
    gradient: ma.containsMouse ? hover : null
    Gradient {
        id: hover
        GradientStop { position: 0; color: Theme.menuHot0 }
        GradientStop { position: 1; color: Theme.menuHot1 }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: 8
        text: mi.text
        font.family: Theme.font
        font.pixelSize: 12
        color: Theme.text
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: mi.clicked()
    }
}
