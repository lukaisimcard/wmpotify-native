import QtQuick

// Glossy Aero glass panel used for the top bar, transport bar and mini player:
// 4-stop gradient, bright inner top edge, and a soft diagonal sheen.
Rectangle {
    id: glass
    property bool topEdge: true
    property bool bottomEdge: true
    property real split: 0.48
    clip: true
    gradient: Gradient {
        GradientStop { position: 0.0; color: Theme.chrome0 }
        GradientStop { position: glass.split; color: Theme.chrome1 }
        GradientStop { position: glass.split + 0.02; color: Theme.chrome2 }
        GradientStop { position: 1.0; color: Theme.chrome3 }
    }
    // sheen
    Rectangle {
        width: parent.width * 0.55
        height: parent.height * 3
        x: parent.width * 0.08
        y: -parent.height
        rotation: 28
        opacity: Theme.dark ? 0.05 : 0.28
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: "#ffffff" }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle { visible: glass.topEdge; anchors.top: parent.top; width: parent.width; height: 1; color: Theme.chromeEdge }
    Rectangle { visible: glass.topEdge; anchors.top: parent.top; anchors.topMargin: 1; width: parent.width; height: 1; color: Theme.chromeHi }
    Rectangle { visible: glass.bottomEdge; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.chromeEdge }
}
