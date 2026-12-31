import QtQuick
import QtQuick.Window

// XP/Vista style yellowish-white tooltip that appears after a short hover.
Item {
    id: tt
    property string text: ""
    property bool shown: false
    // below the control, or above it when the window ends first (the
    // player bar); kept inside the window at the left and right edges
    z: 1000
    function place() {
        var root = tt.Window.contentItem;
        x = (parent.width - width) / 2;
        y = parent.height + 4;
        if (!root)
            return;
        var p = parent.mapToItem(root, x, y);
        if (p.y + height > root.height - 2)
            y = -height - 4;
        if (p.x + width > root.width - 2)
            x -= p.x + width - (root.width - 2);
        if (p.x < 2)
            x += 2 - p.x;
    }
    width: box.width
    height: box.height
    visible: false

    Timer {
        id: delay
        interval: 600
        onTriggered: { tt.place(); tt.visible = true; }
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
