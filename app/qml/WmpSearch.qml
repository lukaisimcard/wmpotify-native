import QtQuick
import QtQuick.Controls.Basic

// WMP11 search field: light outer border, dark-to-light gradient frame,
// pale face, magnifier on the right.
Item {
    id: sb
    property string placeholder: "Search"
    property alias text: field.text
    signal accepted(string q)
    width: 220
    height: 22

    Rectangle {
        anchors.fill: parent
        radius: 2
        color: Theme.wmpSearchOuter
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.wmpSearchTop }
                GradientStop { position: 1; color: Theme.wmpSearchLow }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                color: field.activeFocus ? Theme.wmpSearchInner : Theme.wmpSearchFace
            }
        }
    }
    TextField {
        id: field
        anchors.fill: parent
        anchors.rightMargin: 22
        leftPadding: 6
        topPadding: 0
        bottomPadding: 0
        verticalAlignment: TextInput.AlignVCenter
        background: null
        color: Theme.wmpText
        font.family: Theme.font
        font.pixelSize: 12
        font.italic: text === ""
        placeholderText: sb.placeholder
        placeholderTextColor: Theme.wmpSub2
        selectByMouse: true
        onAccepted: if (text.trim() !== "") sb.accepted(text.trim())
    }
    Image {
        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 13; height: 13
        sourceSize: Qt.size(13, 13)
        source: Theme.img("icon/search.svg")
        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: if (field.text.trim() !== "") sb.accepted(field.text.trim()) }
    }
}
