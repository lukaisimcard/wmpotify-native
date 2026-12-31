import QtQuick

// XP/Vista style yellowish-white tooltip that appears after a short hover.
Item {
    id: tt
    property string text: ""
    property bool shown: false
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.bottom
    anchors.topMargin: 4
    z: 1000
    width: box.width
    height: box.height
    visible: false

    Timer {
        id: delay
        interval: 600
        onTriggered: tt.visible = true
    }
    onShownChanged: {
        if (shown)
            delay.restart();
        else {
            delay.stop();
            visible = false;
        }
    }

    Rectangle {
        id: box
        width: label.implicitWidth + 12
        height: label.implicitHeight + 6
        radius: 2
        border.color: Theme.tipEdge
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.tip0 }
            GradientStop { position: 1; color: Theme.tip1 }
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: tt.text
            font.family: Theme.font
            font.pixelSize: 11
            color: Theme.tipText
        }
    }
}
