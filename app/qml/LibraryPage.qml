import QtQuick
import QtQuick.Controls.Basic

// WMPotify Library: WMP11 address bar (note icon, breadcrumb, sort, search),
// the tree pane (Library > Playlists, Albums, Artists, Liked, Top) and the
// details list with a list-view header and 66px rows.
Item {
    id: lib
    readonly property string section: store.page.kind === "albums" ? "albums" : store.page.kind === "artists" ? "artists" : "playlists"
    property string q: ""
    readonly property var items: {
        var src = section === "albums" ? store.albums : section === "artists" ? store.artists : store.playlists;
        if (q === "")
            return src;
        var ql = q.toLowerCase();
        return src.filter(function (x) { return (x.name + " " + (x.sub || "")).toLowerCase().indexOf(ql) >= 0; });
    }
    Component.onCompleted: store.ensure(section)
    onSectionChanged: store.ensure(section)

    // ---- address bar --------------------------------------------------------
    Rectangle {
        id: addr
        width: parent.width
        height: 28
        color: Theme.wmpWindow
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.wmpSepShadow }
        Row {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            Image { source: Theme.img("library/music.png"); width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: ["Music", lib.section === "albums" ? "Albums" : lib.section === "artists" ? "Artists" : "Playlists"]
                Row {
                    required property var modelData
                    spacing: 7
                    Text { text: "\u25B8"; font.pixelSize: 9; color: Theme.wmpText; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: parent.modelData; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpText }
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Row {
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter
                Canvas { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter
                         onPaint: Glyphs.paint(getContext("2d"), "list", width, height, Theme.wmpSub) }
                Text { text: "Recents  \u25BE"; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpText }
            }
            WmpSearch {
                width: 220
                placeholder: "Search in " + (lib.section === "albums" ? "Albums" : lib.section === "artists" ? "Artists" : "Playlists")
                onTextChanged: lib.q = text
            }
        }
    }

    // ---- tree pane ----------------------------------------------------------
    Rectangle {
        id: tree
        anchors.top: addr.bottom
        anchors.bottom: parent.bottom
        width: 172
        color: Theme.wmpWindow
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.wmpSepShadow }

        component Node: Item {
            id: nd
            property string label: ""
            property string icon: ""
            property int depth: 0
            property bool expander: false
            property bool open: true
            property bool selected: false
            signal activated
            signal toggled
            width: tree.width
            height: 18
            Image {
                visible: nd.expander
                x: 4 + nd.depth * 18
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.img("library/" + (nd.open ? (Theme.dark ? "chevron_dark" : "chevron") : (Theme.dark ? "chevron_collapsed_dark" : "chevron_collapsed")) + ".png")
                MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: nd.toggled() }
            }
            Rectangle {
                x: 18 + nd.depth * 18
                anchors.verticalCenter: parent.verticalCenter
                width: lbl.implicitWidth + 26
                height: 18
                radius: 2
                color: nd.selected ? (Theme.dark ? "#3d3d3d" : "#f5faff") : (nm.containsMouse ? (Theme.dark ? "#303030" : "#e5f3fb") : "transparent")
                border.color: nd.selected ? (Theme.dark ? "#666666" : "#7da2ce") : (nm.containsMouse ? (Theme.dark ? "#454545" : "#cde9f8") : "transparent")
                Image { x: 2; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: nd.icon !== "" ? Theme.img("library/" + nd.icon + ".png") : "" }
                Text { id: lbl; x: 22; anchors.verticalCenter: parent.verticalCenter; text: nd.label; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpText }
                MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; onClicked: nd.activated() }
            }
        }
        Column {
            y: 6
            Node { label: "Library"; icon: "library"; expander: true; open: true }
            Node { depth: 1; label: "Playlists"; icon: "playlist"; selected: lib.section === "playlists"; onActivated: store.go({ kind: "playlists", title: "Playlists" }) }
            Node { depth: 2; label: "Liked Songs"; icon: "song"; onActivated: store.go({ kind: "liked", title: "Liked Songs" }) }
            Node { depth: 2; label: "Top Tracks"; icon: "playlist_auto"; onActivated: store.go({ kind: "top", title: "Top Tracks" }) }
            Node { depth: 1; label: "Albums"; icon: "album"; selected: lib.section === "albums"; onActivated: store.go({ kind: "albums", title: "Albums" }) }
            Node { depth: 1; label: "Artists"; icon: "artist"; selected: lib.section === "artists"; onActivated: store.go({ kind: "artists", title: "Artists" }) }
        }
    }

    // ---- details list -------------------------------------------------------
    ListView {
        id: lv
        anchors.top: addr.bottom
        anchors.bottom: parent.bottom
        anchors.left: tree.right
        anchors.right: parent.right
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBarXP {}
        model: lib.items
        readonly property real colTitle: Math.max(200, width * 0.5)
        readonly property real colSub: Math.max(120, width - colTitle - 30)
        headerPositioning: ListView.OverlayHeader
        header: Item {
            z: 3
            width: lv.width
            height: 23
            BorderImage { anchors.fill: parent; source: Theme.img(Theme.dark ? "ui/listview_header_dark.png" : "ui/listview_header.png"); border.left: 2; border.right: 2; smooth: false }
            Row {
                Repeater {
                    model: [["Title", lv.colTitle], [lib.section === "artists" ? "Type" : (lib.section === "albums" ? "Artist" : "Owner"), lv.colSub]]
                    Item {
                        required property var modelData
                        width: modelData[1]; height: 23
                        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[0]; font.family: Theme.font; font.pixelSize: 12; color: Theme.wmpSub }
                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.dark ? "#3a3a3a" : "#dbe3ee" }
                    }
                }
            }
        }
        delegate: Rectangle {
            id: lr
            required property var modelData
            required property int index
            width: lv.width - 14
            height: 66
            color: lm.containsMouse ? (Theme.dark ? "#303030" : "#e5f3fb") : "transparent"
            border.color: lm.containsMouse ? (Theme.dark ? "#454545" : "#cde9f8") : "transparent"
            Art {
                id: la
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 48; height: 48
                round: lr.modelData.kind === "artist"
                source: lr.modelData.image || ""
            }
            Column {
                anchors.left: la.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: lv.colTitle - 80
                spacing: 2
                Text { width: parent.width; text: lr.modelData.name; elide: Text.ElideRight; font.family: Theme.font; font.pixelSize: 15
                       color: store.track && store.track.albumId === lr.modelData.id ? Theme.wmpHilight : Theme.wmpText }
                Text { width: parent.width; text: lr.modelData.kind === "playlist" ? (lr.modelData.sub || "").replace(/^by /, "") : (lr.modelData.kind === "album" ? "Album" : "Artist")
                       elide: Text.ElideRight; font.family: Theme.font; font.pixelSize: 13; color: Theme.wmpSub }
            }
            Text {
                x: lv.colTitle + 10
                anchors.verticalCenter: parent.verticalCenter
                width: lv.colSub - 20
                elide: Text.ElideRight
                text: lr.modelData.kind === "album" ? (lr.modelData.sub || "") : (lr.modelData.kind === "artist" ? "Artist" : (lr.modelData.sub || "").replace(/^by /, ""))
                font.family: Theme.font
                font.pixelSize: 13
                color: Theme.wmpSub
            }
            MouseArea {
                id: lm
                anchors.fill: parent
                hoverEnabled: true
                onClicked: store.openItem(lr.modelData)
                onDoubleClicked: store.playContext(lr.modelData.kind, lr.modelData.id, "")
            }
        }
        footer: Item {
            width: lv.width; height: 40
            Text { anchors.centerIn: parent; visible: lv.count === 0; text: "Loading\u2026"; font.family: Theme.font; font.pixelSize: 13; color: Theme.wmpSub }
        }
    }
}
