import QtQuick

// Sign-in screen, shown until the engine is running and signed in.
// Deliberately minimal: icon, name, one line of text, one button.
Rectangle {
    id: si
    gradient: Gradient {
        GradientStop { position: 0; color: "#16181a" }
        GradientStop { position: 1; color: "#0b0c0d" }
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true }   // block the UI below

    readonly property string st: backend.engineState
    readonly property bool waiting: st === "authenticating"
    readonly property bool failed: st === "error" || st === "stopped"
    readonly property bool busy: waiting || (!failed && st !== "signin")

    component PillButton: Rectangle {
        id: pb
        property string text: ""
        property bool primary: true
        signal clicked
        width: Math.max(200, lbl.implicitWidth + 56)
        height: 38
        radius: height / 2
        color: primary ? (ma.pressed ? "#d6d6d6" : ma.containsMouse ? "#ffffff" : "#ececec")
                       : (ma.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
        border.color: primary ? "transparent" : Qt.rgba(1, 1, 1, ma.containsMouse ? 0.35 : 0.2)
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: lbl
            anchors.centerIn: parent
            text: pb.text
            color: pb.primary ? "#101112" : "#e6e6e6"
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: pb.primary ? Font.DemiBold : Font.Normal
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.clicked() }
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -20
        width: Math.min(360, si.width - 48)
        spacing: 0

        AppIcon {
            size: 72
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Item { width: 1; height: 20 }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "wmpotify-native"
            color: "#f4f4f4"
            font.family: Theme.font
            font.pixelSize: 24
            font.weight: Font.Light
        }
        Item { width: 1; height: 8 }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: si.failed ? (si.st === "stopped" ? "The player stopped unexpectedly."
                                                   : (backend.status !== "" ? backend.status : "Something went wrong."))
                : si.waiting ? "Finish signing in in your browser."
                : si.busy ? "Starting\u2026"
                : "Sign in with your Spotify Premium account."
            color: si.failed ? "#e8958a" : "#8d9296"
            font.family: Theme.font
            font.pixelSize: 13
            lineHeight: 1.15
        }
        Item { width: 1; height: 28 }

        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: si.st === "signin"
            text: "Sign in with Spotify"
            onClicked: backend.signIn()
        }
        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: si.waiting
            primary: false
            text: "Open sign-in page again"
            onClicked: backend.signIn()
        }
        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: si.failed
            text: "Try again"
            onClicked: backend.restartEngine()
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        visible: si.st === "signin" || si.waiting
        text: "You sign in on Spotify's own page. Your password never reaches this app."
        color: "#5b6064"
        font.family: Theme.font
        font.pixelSize: 11
    }
}
