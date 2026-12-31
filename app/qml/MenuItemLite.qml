import QtQuick

// One row of a Vista-style drop-down menu.
Rectangle {
    id: mi
    property string text: ""
    // "check" (on/off option), "radio" (chosen one of several) or "" (none).
    // Drawn rather than typed as a symbol, so it looks the same with any font.
    property string mark: ""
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
    Item {                              // check mark / radio dot gutter
        x: 6
        width: 14
        height: 14
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {                     // radio dot
            visible: mi.mark === "radio"
            anchors.centerIn: parent
            width: 6
            height: 6
            radius: 3
            color: Theme.text
        }
        Item {                          // check mark: two strokes
            visible: mi.mark === "check"
            anchors.fill: parent
            Rectangle { x: 1.5; y: 7; width: 5; height: 2; radius: 1; rotation: 45; color: Theme.text; antialiasing: true }
            Rectangle { x: 4.5; y: 5.5; width: 9; height: 2; radius: 1; rotation: -50; color: Theme.text; antialiasing: true }
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        x: 26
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
