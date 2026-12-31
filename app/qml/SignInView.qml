import QtQuick

// Shown until the engine is running and signed in.
Rectangle {
    id: si
    gradient: Gradient {
        GradientStop { position: 0; color: Theme.stage0 }
        GradientStop { position: 0.6; color: Theme.stage1 }
        GradientStop { position: 1; color: Theme.stage2 }
    }
    MouseArea { anchors.fill: parent }   // block clicks to the UI below

    readonly property string st: backend.engineState

    component Btn: Rectangle {
        id: b
        property string text: ""
        signal clicked
        width: bt.implicitWidth + 30
        height: 30
        radius: 4
        border.color: bm.containsMouse ? Theme.glow : Theme.orbEdge
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.orb0 }
            GradientStop { position: 0.5; color: Theme.orb1 }
            GradientStop { position: 0.51; color: Theme.orb2 }
            GradientStop { position: 1; color: bm.containsMouse ? Theme.orb3Hot : Theme.orb3 }
        }
        Text { id: bt; anchors.centerIn: parent; text: b.text; color: "#ffffff"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.35); font.family: Theme.font; font.pixelSize: 13 }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 440
        height: col.implicitHeight + 44
        radius: 6
        border.color: Theme.chromeEdge
        color: "transparent"
        GlassChrome {
            anchors.fill: parent
            anchors.margins: 1
            radius: 5
            split: 0.3
            topEdge: false
            bottomEdge: false
        }
        Column {
            id: col
            anchors.centerIn: parent
            width: parent.width - 48
            spacing: 14
            Orb {
                anchors.horizontalCenter: parent.horizontalCenter
                size: 58
                playing: false
                enabled: false
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "wmpotify-native"
                color: Theme.chromeText
                font.family: Theme.font
                font.pixelSize: 22
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: si.st === "signin" ? (backend.status !== "" ? backend.status + "\n" : "") + "Sign in with your Spotify Premium account. Your browser will open the Spotify sign-in page."
                    : (si.st === "authenticating" ? backend.status
                    : (si.st === "error" ? backend.status
                    : (si.st === "stopped" ? "The player engine stopped."
                    : (backend.status !== "" ? backend.status : "Starting\u2026"))))
                color: Theme.chromeDim
                font.family: Theme.font
                font.pixelSize: 13
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                visible: si.st === "signin" || si.st === "error" || si.st === "stopped" || si.st === "authenticating"
                Btn { text: si.st === "authenticating" ? "Open sign-in again" : "Sign in to Spotify"; visible: si.st === "signin" || si.st === "authenticating"; onClicked: backend.signIn() }
                Btn { text: "Try again"; visible: si.st === "error" || si.st === "stopped"; onClicked: backend.restartEngine() }
            }
        }
    }
}
