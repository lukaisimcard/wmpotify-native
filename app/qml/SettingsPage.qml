import QtQuick
import QtQuick.Controls.Basic

// Settings: wmpotify-native options (saved at once) and Spotify playback
// options (saved to the engine's config; they apply after a player restart).
Flickable {
    id: sp
    clip: true
    contentWidth: width
    contentHeight: col.implicitHeight + 48
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBarXP {}

    readonly property string appVersion: backend.appVersion()
    property var dev: JSON.parse(backend.deviceSettings())
    property bool needsRestart: false

    function setDev(key, value) {
        backend.setDeviceSetting(key, JSON.stringify(value));
        var d = sp.dev;
        d[key] = value;
        sp.dev = d;
        sp.needsRestart = true;
        if (key === "name")
            store.localName = value;
    }

    // ---------------------------------------------------------------- parts
    component Section: Text {
        width: parent ? parent.width : 400
        topPadding: 26
        bottomPadding: 8
        color: Theme.wmpHeader
        font.family: Theme.font
        font.pixelSize: 18
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.wmpHeaderLine
        }
    }

    component Row_: Item {
        id: r
        property string title: ""
        property string note: ""
        default property alias control: slot.data
        width: parent ? parent.width : 400
        height: Math.max(52, texts.implicitHeight + 22)
        Column {
            id: texts
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - slot.width - 24
            spacing: 3
            Text {
                width: parent.width
                text: r.title
                color: Theme.wmpText
                font.family: Theme.font
                font.pixelSize: 14
            }
            Text {
                width: parent.width
                visible: r.note !== ""
                text: r.note
                color: Theme.wmpSub2
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
        Item {
            id: slot
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: childrenRect.width
            height: childrenRect.height
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.wmpSepLight
            opacity: 0.6
        }
    }

    component Toggle: Rectangle {
        id: tg
        property bool on: false
        signal toggled(bool value)
        width: 40
        height: 22
        radius: 11
        color: on ? Theme.wmpHilight : "transparent"
        border.color: on ? Theme.wmpHilight : Theme.wmpSub2
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 3
            x: tg.on ? tg.width - width - 3 : 3
            color: tg.on ? Theme.wmpMain : Theme.wmpSub2
            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tg.toggled(!tg.on)
        }
    }

    component Choice: Row {
        id: ch
        property var options: []        // [{ label, value }]
        property var current
        signal picked(var value)
        spacing: 0
        Repeater {
            model: ch.options
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool sel: modelData.value === ch.current
                width: lab.implicitWidth + 26
                height: 28
                color: sel ? Theme.wmpHilight : (ma.containsMouse ? Theme.wmpCardHover : Theme.wmpCard)
                border.color: Theme.wmpHeaderLine
                radius: 0
                Text {
                    id: lab
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.sel ? Theme.wmpMain : Theme.wmpText
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ch.picked(modelData.value)
                }
            }
        }
    }

    component Slim: Slider {
        id: sl
        width: 180
        height: 24
        background: Rectangle {
            x: sl.leftPadding
            y: sl.topPadding + sl.availableHeight / 2 - 2
            width: sl.availableWidth
            height: 4
            radius: 2
            color: Theme.wmpCard
            border.color: Theme.wmpHeaderLine
            Rectangle {
                width: sl.visualPosition * parent.width
                height: parent.height
                radius: 2
                color: Theme.wmpHilight
            }
        }
        handle: Rectangle {
            x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
            y: sl.topPadding + sl.availableHeight / 2 - height / 2
            width: 14
            height: 14
            radius: 7
            color: Theme.wmpMain
            border.color: Theme.wmpHilight
            border.width: 2
        }
    }

    // one color: a row of swatches plus a hex box (#rrggbb)
    component ColorPick: Row {
        id: cp
        property var swatches: []
        property string value: ""
        signal picked(string v)
        spacing: 4
        Repeater {
            model: cp.swatches
            Rectangle {
                required property string modelData
                width: 22; height: 22
                color: modelData
                border.width: modelData.toLowerCase() === cp.value.toLowerCase() ? 2 : 1
                border.color: modelData.toLowerCase() === cp.value.toLowerCase() ? Theme.wmpText : Theme.wmpHeaderLine
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cp.picked(modelData) }
            }
        }
        TextField {
            id: hex
            width: 80; height: 22
            topPadding: 0; bottomPadding: 0; leftPadding: 6; rightPadding: 4
            verticalAlignment: TextInput.AlignVCenter
            text: cp.value
            color: Theme.wmpText
            font.family: Theme.font
            font.pixelSize: 12
            selectByMouse: true
            validator: RegularExpressionValidator { regularExpression: /#?[0-9a-fA-F]{6}/ }
            background: Rectangle { color: Theme.wmpSearchInner; border.color: hex.activeFocus ? Theme.wmpHilight : Theme.wmpHeaderLine }
            onEditingFinished: {
                var t = text.charAt(0) === "#" ? text : "#" + text;
                if (/^#[0-9a-fA-F]{6}$/.test(t))
                    cp.picked(t.toLowerCase());
            }
        }
    }

    component LinkButton: Rectangle {
        id: lb
        property string text: ""
        signal clicked
        width: lt.implicitWidth + 28
        height: 28
        radius: 3
        color: lm.containsMouse ? Theme.wmpCardHover : Theme.wmpCard
        border.color: Theme.wmpHeaderLine
        Text {
            id: lt
            anchors.centerIn: parent
            text: lb.text
            color: Theme.wmpText
            font.family: Theme.font
            font.pixelSize: 13
        }
        MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lb.clicked() }
    }

    // ---------------------------------------------------------------- page
    Column {
        id: col
        x: 32
        y: 18
        width: Math.min(sp.width - 64, 760)

        Text {
            text: "Settings"
            color: Theme.wmpText
            font.family: Theme.font
            font.pixelSize: 28
            font.weight: Font.Light
        }

        Section { text: "wmpotify" }
        Row_ {
            title: "Theme"
            Choice {
                options: [{ label: "Follow system", value: "system" }, { label: "Light", value: "light" }, { label: "Dark", value: "dark" }]
                current: ui.themeMode
                onPicked: (v) => ui.themeMode = v
            }
        }
        Section { text: "Colors" }
        Row_ {
            title: "Glass opacity"
            note: "How see-through the top bar and player bar are. Higher looks solid, for systems without glass."
            Row {
                spacing: 10
                Slim { from: 0; to: 1; stepSize: 0.05; value: Theme.glassA; onMoved: ui.glassOpacity = value }
                LinkButton { text: "Default"; visible: ui.glassOpacity >= 0; onClicked: ui.glassOpacity = -1 }
            }
        }
        Row_ {
            title: "Custom colors"
            note: "Use your own accent, background and window frame colors."
            Toggle { on: ui.customColors; onToggled: (v) => ui.customColors = v }
        }
        Row_ {
            visible: ui.customColors
            title: "Presets"
            Choice {
                readonly property var presets: ({
                    aero: ["#3d8ee8", "#1d2733", "#10345e", 0.55],
                    midnight: ["#6ca0ff", "#12151c", "#0a0f1a", 0.9],
                    graphite: ["#d0d0d0", "#222222", "#151515", 0.9],
                    green: ["#1ed760", "#181818", "#0d1f14", 0.9],
                    purple: ["#b07cff", "#1c1726", "#2a1846", 0.85],
                    rose: ["#ff6f91", "#241a1e", "#3d1626", 0.85],
                    sky: ["#2871e9", "#eef3fa", "#a8c8ea", 0.7]
                })
                options: [{ label: "Aero", value: "aero" }, { label: "Midnight", value: "midnight" }, { label: "Graphite", value: "graphite" },
                          { label: "Green", value: "green" }, { label: "Purple", value: "purple" }, { label: "Rose", value: "rose" }, { label: "Sky", value: "sky" }]
                current: ""
                onPicked: (v) => {
                    var p = presets[v];
                    ui.accent = p[0]; ui.background = p[1]; ui.frame = p[2]; ui.glassOpacity = p[3];
                }
            }
        }
        Row_ {
            visible: ui.customColors
            title: "Accent"
            note: "Highlights, selection, progress and links."
            ColorPick {
                swatches: ["#2871e9", "#3d8ee8", "#00a2ff", "#1ed760", "#ffb020", "#ff6f3d", "#ff3b5c", "#ff6f91", "#b07cff", "#d0d0d0"]
                value: ui.accent
                onPicked: (v) => ui.accent = v
            }
        }
        Row_ {
            visible: ui.customColors
            title: "Background"
            note: "Pages, lists and menus. Text switches to black or white to stay readable."
            ColorPick {
                swatches: ["#ffffff", "#eef3fa", "#d9d9d9", "#2a2a2a", "#222222", "#181818", "#000000", "#1d2733", "#12151c", "#1c1726"]
                value: ui.background
                onPicked: (v) => ui.background = v
            }
        }
        Row_ {
            visible: ui.customColors
            title: "Window frame"
            note: "The top bar and the player bar."
            ColorPick {
                swatches: ["#000000", "#151515", "#0a0f1a", "#0c1a2b", "#10345e", "#0d1f14", "#2a1846", "#3d1626", "#a8c8ea", "#ffffff"]
                value: ui.frame
                onPicked: (v) => ui.frame = v
            }
        }
        Row_ {
            visible: ui.customColors
            title: "Reset colors"
            LinkButton {
                text: "Reset"
                onClicked: { ui.accent = "#2871e9"; ui.background = "#242424"; ui.frame = "#0c1a2b"; ui.glassOpacity = -1; }
            }
        }

        Section { text: "Layout" }
        Row_ {
            title: "Song list size"
            note: "Row and text size in playlists and albums. Ctrl + scroll also works."
            Slim { from: 0.8; to: 1.6; stepSize: 0.05; value: ui.rowScale; onMoved: ui.rowScale = value }
        }
        Row_ {
            title: "Song list spacing"
            Slim { from: 0; to: 24; stepSize: 1; value: ui.rowGap; onMoved: ui.rowGap = value }
        }
        Row_ {
            title: "Show the list pane"
            note: "The queue and lyrics pane on the right."
            Toggle { on: ui.listPane; onToggled: (v) => ui.listPane = v }
        }
        Row_ {
            title: "Show on Discord"
            note: "Show the song you're listening to on your Discord profile."
            Toggle { on: ui.discord; onToggled: (v) => { ui.discord = v; backend.setDiscord(v); } }
        }

        Section { text: "Spotify" }
        Row_ {
            title: "Audio quality"
            note: "Higher quality uses more data."
            Choice {
                options: [{ label: "Low", value: 96 }, { label: "Normal", value: 160 }, { label: "High", value: 320 }]
                current: sp.dev.bitrate
                onPicked: (v) => sp.setDev("bitrate", v)
            }
        }
        Row_ {
            title: "Sleep timer"
            note: store.sleepAt > 0 ? "Music stops at " + new Date(store.sleepAt).toLocaleTimeString(Qt.locale(), "hh:mm") + "."
                : store.sleepEndOfSong ? "Music stops after the current song." : "Pause the music after a while."
            Choice {
                options: [{ label: "Off", value: 0 }, { label: "15", value: 15 }, { label: "30", value: 30 }, { label: "45", value: 45 }, { label: "60 min", value: 60 }, { label: "End of song", value: -1 }]
                current: store.sleepMinutes
                onPicked: (v) => store.setSleep(v)
            }
        }
        Row_ {
            title: "Normalize volume"
            note: "Play all songs at a similar loudness."
            Toggle { on: sp.dev.normalization; onToggled: (v) => sp.setDev("normalization", v) }
        }
        Row_ {
            title: "Autoplay"
            note: "When your music ends, keep playing similar songs."
            Toggle { on: sp.dev.autoplay; onToggled: (v) => sp.setDev("autoplay", v) }
        }
        Row_ {
            title: "Keep songs on disk"
            note: "Songs you play are cached, so replays start faster and use less data."
            Toggle { on: sp.dev.audio_cache; onToggled: (v) => sp.setDev("audio_cache", v) }
        }
        Row_ {
            title: "Device name"
            note: "How this computer is listed in Spotify Connect on your phone and other devices."
            TextField {
                width: 200
                height: 28
                text: sp.dev.name
                color: Theme.wmpText
                font.family: Theme.font
                font.pixelSize: 13
                selectByMouse: true
                maximumLength: 40
                background: Rectangle { color: Theme.wmpSearchInner; border.color: parent.activeFocus ? Theme.wmpHilight : Theme.wmpHeaderLine }
                onEditingFinished: if (text.trim() !== "" && text !== sp.dev.name) sp.setDev("name", text.trim())
            }
        }
        Item {
            width: parent.width
            height: sp.needsRestart ? 58 : 0
            visible: sp.needsRestart
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 12
                color: Theme.wmpCard
                border.color: Theme.wmpHeaderLine
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Restart the player to apply. Music stops briefly."
                    color: Theme.wmpText
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                LinkButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Restart player"
                    onClicked: { backend.restartEngine(); sp.needsRestart = false; }
                }
            }
        }

        Section { text: "Account" }
        Row_ {
            title: store.userName !== "" ? "Signed in as " + store.userName : "Signed in to Spotify"
            note: "Your sign-in is stored on this computer only."
            LinkButton { text: "Sign out"; onClicked: backend.signOut() }
        }

        Section { text: "Updates" }
        Row_ {
            title: "Check for updates automatically"
            note: "Looks for new versions on GitHub. Nothing is installed until you choose Update now."
            Toggle { on: ui.autoUpdate; onToggled: (v) => ui.autoUpdate = v }
        }
        Row_ {
            title: store.updateState === "available" ? "Version " + store.update.version + " is available" : "You have version " + sp.appVersion
            LinkButton {
                text: store.updateState === "available" ? "Update now" : "Check now"
                onClicked: store.updateState === "available" ? store.installUpdate() : store.checkUpdates(true)
            }
        }

        Section { text: "About" }
        Row_ {
            title: "wmpotify-native " + sp.appVersion
            note: "Based on the WMPotify theme by Ingan121. Not affiliated with Spotify or Microsoft."
            LinkButton { text: "GitHub page"; onClicked: Qt.openUrlExternally("https://github.com/lukaisimcard/wmpotify-native") }
        }
    }
}
