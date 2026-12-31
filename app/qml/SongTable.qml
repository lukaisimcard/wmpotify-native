import QtQuick
import QtQuick.Controls.Basic

// WMPotify playlist track table: list-view header bitmap with # / Title /
// Artist / Album / clock columns, 32px rows, the playing row in light blue
// with a bars mark, liked hearts, right-click menu, double-click to play.
ListView {
    id: tv
    property var rows: []
    property string contextKind: ""
    property string contextId: ""
    readonly property string playlistId: contextKind === "playlist" ? contextId : ""
    signal removed(string id)   // a song was removed from this playlist
    property bool showAlbum: true
    property Component headerContent: null
    property int selected: -1
    property string emptyText: "Loading\u2026"
    readonly property real sc: ui.rowScale      // row size, saved in settings
    readonly property int gap: ui.rowGap        // extra row spacing, saved in settings
    function setScale(v) { ui.rowScale = Math.round(Math.max(0.8, Math.min(1.6, v)) * 20) / 20; }

    model: rows
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    cacheBuffer: 600
    ScrollBar.vertical: ScrollBarXP {}

    readonly property int colNum: 50
    readonly property int colHeart: 36
    readonly property int colTime: 66
    readonly property real flexW: Math.max(240, width - colNum - colHeart - colTime - 30)
    readonly property real colTitle: showAlbum ? flexW * 0.42 : flexW * 0.58
    readonly property real colArtist: showAlbum ? flexW * 0.29 : flexW * 0.42
    readonly property real colAlbum: showAlbum ? flexW * 0.29 : 0

    function play(index) {
        var r = rows[index];
        if (!r)
            return;
        if (contextKind === "playlist" || contextKind === "album")
            store.playContext(contextKind, contextId, r.uri);
        else
            store.playUris(rows, index);
    }

    component HeadCol: Item {
        property string t: ""
        property bool clock: false
        height: 23
        Text {
            visible: !parent.clock
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 10
            elide: Text.ElideRight
            text: parent.t
            font.family: Theme.font
            font.pixelSize: 13
            color: Theme.wmpSub
        }
        Canvas {
            visible: parent.clock
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 15; height: 15
            property color col: Theme.wmpSub
            onPaint: {
                var c = getContext("2d");
                c.reset();
                c.strokeStyle = col;
                c.lineWidth = 1.3;
                c.beginPath(); c.arc(7.5, 7.5, 6.3, 0, Math.PI * 2); c.stroke();
                c.beginPath(); c.moveTo(7.5, 3.5); c.lineTo(7.5, 7.5); c.lineTo(10.5, 9); c.stroke();
            }
        }
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.dark ? "#3a3a3a" : "#dbe3ee" }
    }

    header: Column {
        width: tv.width
        Loader {
            width: parent.width
            sourceComponent: tv.headerContent
            active: tv.headerContent !== null
        }
        Item {
            width: parent.width
            height: 23
            BorderImage { anchors.fill: parent; source: Theme.img(Theme.dark ? "ui/listview_header_dark.png" : "ui/listview_header.png"); border.left: 2; border.right: 2; smooth: false }
            Row {
                x: 8
                HeadCol { width: tv.colNum; t: "#" }
                HeadCol { width: tv.colTitle; t: "Title" }
                HeadCol { width: tv.colArtist; t: "Artist" }
                HeadCol { width: tv.colAlbum; t: "Album"; visible: tv.showAlbum }
                HeadCol { width: tv.colHeart + tv.colTime; clock: true }
            }
            Text {
                id: viewBtn
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                text: "View \u25BE"
                font.family: Theme.font
                font.pixelSize: 12
                font.underline: vbm.containsMouse
                color: Theme.wmpSub
                MouseArea { id: vbm; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: viewPop.open() }
                Popup {
                    id: viewPop
                    y: parent.height + 6
                    x: parent.width - width
                    width: 230
                    padding: 10
                    background: Rectangle { color: Theme.menu; border.color: Theme.menuEdge }
                    component Opt: Column {
                        property string label: ""
                        property string valueText: ""
                        property alias from: sl.from
                        property alias to: sl.to
                        property alias stepSize: sl.stepSize
                        property alias value: sl.value
                        signal moved(real v)
                        width: parent.width
                        spacing: 2
                        Item {
                            width: parent.width; height: 16
                            Text { text: parent.parent.label; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpText }
                            Text { anchors.right: parent.right; text: parent.parent.valueText; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpSub }
                        }
                        Slider {
                            id: sl
                            width: parent.width
                            height: 20
                            snapMode: Slider.SnapAlways
                            onMoved: parent.moved(value)
                            background: Rectangle {
                                x: sl.leftPadding; y: sl.topPadding + sl.availableHeight / 2 - 2
                                width: sl.availableWidth; height: 4; radius: 2
                                color: Theme.dark ? "#3a3a3a" : "#c9d3df"
                                Rectangle { width: sl.visualPosition * parent.width; height: parent.height; radius: 2; color: Theme.dark ? "#d8d8d8" : "#2f7fd8" }
                            }
                            handle: Rectangle {
                                x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
                                y: sl.topPadding + sl.availableHeight / 2 - height / 2
                                width: 12; height: 12; radius: 6
                                color: sl.pressed ? (Theme.dark ? "#ffffff" : "#e8f2ff") : (Theme.dark ? "#cfcfcf" : "#ffffff")
                                border.color: Theme.dark ? "#888888" : "#6d8db3"
                            }
                        }
                    }
                    contentItem: Column {
                        spacing: 10
                        Opt {
                            label: "Size"
                            valueText: Math.round(tv.sc * 100) + "%"
                            from: 0.8; to: 1.6; stepSize: 0.05
                            value: tv.sc
                            onMoved: (v) => tv.setScale(v)
                        }
                        Opt {
                            label: "Spacing"
                            valueText: tv.gap + " px"
                            from: 0; to: 24; stepSize: 2
                            value: tv.gap
                            onMoved: (v) => ui.rowGap = Math.round(v)
                        }
                        Item {
                            width: parent.width; height: 16
                            Text { text: "Ctrl + scroll also changes the size"; font.family: Theme.font; font.pixelSize: 11; color: Theme.wmpSub2 }
                        }
                        Text {
                            text: "Reset"
                            font.family: Theme.font
                            font.pixelSize: 12
                            font.underline: rm.containsMouse
                            color: Theme.wmpHilight
                            MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ui.rowScale = 1.0; ui.rowGap = 0; } }
                        }
                    }
                }
            }
        }
        Item { width: 1; height: 10 }
    }

    // Ctrl + mouse wheel: change the row size
    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: (e) => tv.setScale(tv.sc + (e.angleDelta.y > 0 ? 0.05 : -0.05))
    }

    delegate: Rectangle {
        id: row
        required property var modelData
        required property int index
        readonly property bool isPlaying: store.track !== null && store.track.id === modelData.id
        readonly property bool isSel: tv.selected === index
        width: tv.width - 14
        height: Math.round(32 * tv.sc) + tv.gap
        color: isSel ? (Theme.dark ? "#3d3d3d" : "#cce8ff") : (ma.containsMouse ? (Theme.dark ? "#303030" : "#e5f3fb") : "transparent")
        border.color: isSel ? (Theme.dark ? "#666666" : "#99d1ff") : (ma.containsMouse ? (Theme.dark ? "#454545" : "#cde9f8") : "transparent")
        readonly property color mainCol: isPlaying ? (Theme.dark ? "#ffffff" : "#29a3ec") : Theme.wmpText
        Row {
            x: 8
            height: parent.height
            Item {
                width: tv.colNum
                height: parent.height
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.isPlaying
                    text: row.index + 1
                    font.family: Theme.font
                    font.pixelSize: Math.round(16 * tv.sc)
                    color: Theme.wmpSub
                }
                Row {           // playing mark: three small bars
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.isPlaying
                    spacing: 1
                    Repeater {
                        model: [9, 13, 7, 11]
                        Rectangle { required property var modelData; width: 2; height: modelData; anchors.bottom: parent.bottom; color: Theme.dark ? "#ffffff" : "#1db954" }
                    }
                }
            }
            Item {              // small cover before the title
                width: Math.round(34 * tv.sc)
                height: parent.height
                Art {
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(26 * tv.sc); height: width
                    source: row.modelData.image || ""
                }
            }
            Text {
                width: tv.colTitle - Math.round(34 * tv.sc)
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 6
                rightPadding: 8
                text: row.modelData.name
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: Math.round(16 * tv.sc)
                font.bold: row.isPlaying && Theme.dark
                color: row.mainCol
            }
            Text {
                width: tv.colArtist
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 6
                rightPadding: 8
                text: row.modelData.artists
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: Math.round(13 * tv.sc)
                color: Theme.wmpText
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
            }
            Text {
                width: tv.colAlbum
                visible: tv.showAlbum
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 6
                rightPadding: 8
                text: row.modelData.album
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: Math.round(13 * tv.sc)
                color: Theme.wmpText
            }
            Item {
                width: tv.colHeart
                height: parent.height
                Canvas {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    property bool on: store.isLiked(row.modelData.id)
                    visible: on || ma.containsMouse
                    onOnChanged: requestPaint()
                    onPaint: Glyphs.paint(getContext("2d"), on ? "heartfull" : "heart", width, height, on ? (Theme.dark ? "#ffffff" : "#1fa3f5") : Theme.wmpSub2)
                }
            }
            Text {
                width: tv.colTime
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                rightPadding: 12
                text: Theme.msToTime(row.modelData.durationMs)
                font.family: Theme.font
                font.pixelSize: Math.round(13 * tv.sc)
                color: Theme.wmpText
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => {
                tv.selected = row.index;
                if (m.button === Qt.RightButton) {
                    ctx.row = row.modelData;
                    ctx.index = row.index;
                    ctx.popup();
                } else if (m.x > row.width - tv.colTime - tv.colHeart && m.x < row.width - tv.colTime) {
                    store.setLiked(row.modelData, !store.isLiked(row.modelData.id));
                }
            }
            onDoubleClicked: tv.play(row.index)
        }
    }

    Menu {
        id: ctx
        property var row: null
        property int index: -1
        MenuItem { text: "Play"; onTriggered: tv.play(ctx.index) }
        MenuItem { text: "Add to queue"; onTriggered: store.addToQueue(ctx.row) }
        MenuItem { text: "Go to song radio"; onTriggered: store.songRadio(ctx.row) }
        Menu {
            id: addMenu
            title: "Add to playlist"
            MenuItem { text: "New playlist\u2026"; onTriggered: newPl.open(ctx.row) }
            MenuSeparator {}
            Instantiator {
                model: store.myPlaylists()
                delegate: MenuItem {
                    required property var modelData
                    text: modelData.name
                    onTriggered: store.addToPlaylist(ctx.row, modelData)
                }
                onObjectAdded: (i, o) => addMenu.insertItem(i + 2, o)
                onObjectRemoved: (i, o) => addMenu.removeItem(o)
            }
        }
        MenuItem {
            text: "Remove from this playlist"
            visible: tv.playlistId !== "" && store.ownsPlaylist(tv.playlistId)
            height: visible ? implicitHeight : 0
            onTriggered: { var r = ctx.row; store.removeFromPlaylist(r, tv.playlistId, function () { tv.removed(r.id); }); }
        }
        MenuItem {
            text: ctx.row && store.isLiked(ctx.row.id) ? "Remove from Liked Songs" : "Save to Liked Songs"
            onTriggered: store.setLiked(ctx.row, !store.isLiked(ctx.row.id))
        }
        MenuSeparator {}
        MenuItem { text: "Go to album"; enabled: ctx.row && ctx.row.albumId !== ""; onTriggered: store.go({ kind: "album", id: ctx.row.albumId, title: ctx.row.album }) }
        MenuItem { text: "Go to artist"; enabled: ctx.row && ctx.row.artistId !== ""; onTriggered: store.go({ kind: "artist", id: ctx.row.artistId, title: ctx.row.artists }) }
        MenuSeparator {}
        MenuItem { text: "Copy song link"; onTriggered: store.copyLink("https://open.spotify.com/track/" + ctx.row.id) }
    }

    footer: Item {
        width: tv.width
        height: tv.count === 0 ? 120 : 30
        Text {
            anchors.centerIn: parent
            visible: tv.count === 0
            text: tv.emptyText
            font.family: Theme.font
            font.pixelSize: 13
            color: Theme.wmpSub
        }
    }
}
