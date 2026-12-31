import QtQuick
import QtQuick.Controls.Basic

// Aero-style scroll bar: pale track, rounded glossy thumb that turns blue on hover.
ScrollBar {
    id: sb
    width: orientation === Qt.Vertical ? 15 : implicitWidth
    height: orientation === Qt.Horizontal ? 15 : implicitHeight
    policy: ScrollBar.AsNeeded
    minimumSize: 0.06
    background: Rectangle {
        color: Theme.sbTrack
        border.color: Theme.sbTrackEdge
    }
    contentItem: Rectangle {
        implicitWidth: 13
        implicitHeight: 13
        radius: 3
        border.color: sb.hovered || sb.pressed ? Theme.sbHotEdge : Theme.sbEdge
        gradient: Gradient {
            orientation: sb.orientation === Qt.Vertical ? Gradient.Horizontal : Gradient.Vertical
            GradientStop { position: 0; color: sb.hovered || sb.pressed ? Theme.sbHot0 : Theme.sb0 }
            GradientStop { position: 0.5; color: sb.hovered || sb.pressed ? Theme.sbHot1 : Theme.sb1 }
            GradientStop { position: 1; color: sb.hovered || sb.pressed ? Theme.sbHot2 : Theme.sb2 }
        }
        // grip lines
        Column {
            anchors.centerIn: parent
            spacing: 2
            visible: sb.orientation === Qt.Vertical && parent.height > 24
            Repeater {
                model: 3
                Rectangle { width: 6; height: 1; color: sb.hovered ? Theme.sbHotEdge : Theme.sbEdge }
            }
        }
    }
}
