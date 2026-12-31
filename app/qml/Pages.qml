import QtQuick
import QtQuick.Controls.Basic

// Main view: picks the page for store.page.kind.
Rectangle {
    id: pages
    color: Theme.wmpMain

    Loader {
        id: loader
        anchors.fill: parent
        property var page: store.page
        onPageChanged: show()
        Component.onCompleted: show()
        function show() {
            sourceComponent = null;
            var k = page.kind;
            if (k === "home")
                sourceComponent = homePage;
            else if (k === "search")
                sourceComponent = searchPage;
            else if (k === "library" || k === "playlists" || k === "albums" || k === "artists")
                sourceComponent = libraryPage;
            else if (k === "artist")
                sourceComponent = artistPage;
            else if (k === "settings")
                sourceComponent = settingsPage;
            else
                sourceComponent = listPage;
        }
    }

    component SectionTitle: Item {
        property string text: ""
        property string action: ""
        signal actionClicked
        width: parent ? parent.width : 400
        height: 52
        Text {
            x: 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            text: parent.text
            font.family: Theme.font
            font.pixelSize: 24
            font.bold: true
            color: Theme.wmpText
        }
        Text {
            visible: parent.action !== ""
            anchors.right: parent.right
            anchors.rightMargin: 40
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 13
            text: parent.action
            font.family: Theme.font
            font.pixelSize: 13
            font.bold: true
            color: Theme.wmpSub
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.actionClicked() }
        }
    }

    component CardRow: Flickable {
        id: cr
        property var items: []
        property int limit: 12
        width: parent ? parent.width : 400
        height: 196
        contentWidth: crow.width + 48
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        Row {
            id: crow
            x: 24
            spacing: 22
            Repeater {
                model: cr.items.slice(0, cr.limit)
                Card { required property var modelData; item: modelData; onActivated: store.openItem(modelData) }
            }
        }
    }

    // ---------------------------------------------------------------- Home
    Component {
        id: homePage
        Flickable {
            id: hf
            contentHeight: hcol.height + 30
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBarXP {}
            Component.onCompleted: { store.ensure("albums"); store.ensure("artists"); store.ensure("top"); store.loadRecent(); }
            readonly property var shortcuts: [{ kind: "liked", id: "", name: "Liked Songs", image: "", liked: true }].concat(store.playlists.slice(0, 7))
            Column {
                id: hcol
                width: hf.width
                Item { width: 1; height: 8 }
                Grid {
                    x: 18
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 6
                    Repeater {
                        model: hf.shortcuts
                        Rectangle {
                            required property var modelData
                            width: (hf.width - 36 - 10) / 2
                            height: 44
                            radius: 3
                            color: sm.containsMouse ? Theme.wmpCardHover : Theme.wmpCard
                            Item {
                                id: sArt
                                x: 6; y: 4
                                width: 36; height: 36
                                Rectangle {
                                    anchors.fill: parent
                                    visible: !!modelData.liked
                                    gradient: Gradient { orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Theme.dark ? "#2e2e2e" : "#4a17f5" } GradientStop { position: 1; color: Theme.dark ? "#a0a0a0" : "#8fd1d6" } }
                                    Canvas { anchors.centerIn: parent; width: 16; height: 16; onPaint: Glyphs.paint(getContext("2d"), "heartfull", width, height, "#ffffff") }
                                }
                                Art { anchors.fill: parent; visible: !modelData.liked; source: modelData.image || "" }
                            }
                            Text {
                                anchors.left: sArt.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name
                                elide: Text.ElideRight
                                font.family: Theme.font
                                font.pixelSize: 13
                                font.bold: true
                                color: Theme.wmpText
                            }
                            MouseArea {
                                id: sm
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: modelData.liked ? store.go({ kind: "liked", title: "Liked Songs" }) : store.openItem(modelData)
                                onDoubleClicked: modelData.liked ? store.playUris(store.liked, 0) : store.playContext("playlist", modelData.id, "")
                            }
                        }
                    }
                }
                SectionTitle { text: "Recently played"; visible: store.recent.length > 0 }
                CardRow {
                    visible: store.recent.length > 0
                    items: store.recent.slice(0, 20).map(function (t) { return { kind: "album", id: t.albumId, name: t.name, sub: t.artists, image: t.image }; })
                }
                SectionTitle { text: "Your playlists"; action: "Show all"; visible: store.playlists.length > 0; onActionClicked: store.go({ kind: "playlists", title: "Playlists" }) }
                CardRow { items: store.playlists; visible: store.playlists.length > 0 }
                SectionTitle { text: "Saved albums"; action: "Show all"; visible: store.albums.length > 0; onActionClicked: store.go({ kind: "albums", title: "Albums" }) }
                CardRow { items: store.albums; visible: store.albums.length > 0 }
                SectionTitle { text: "Artists you follow"; action: "Show all"; visible: store.artists.length > 0; onActionClicked: store.go({ kind: "artists", title: "Artists" }) }
                CardRow { items: store.artists; visible: store.artists.length > 0 }
                SectionTitle { text: "Your top tracks"; action: "Show all"; visible: store.top.length > 0; onActionClicked: store.go({ kind: "top", title: "Top Tracks" }) }
                CardRow {
                    visible: store.top.length > 0
                    items: store.top.map(function (t) { return { kind: "album", id: t.albumId, name: t.name, sub: t.artists, image: t.image }; })
                }
            }
        }
    }

    // ---------------------------------------------------------------- Search
    Component {
        id: searchPage
        Flickable {
            id: sf
            property var res: null
            property string err: ""
            property bool busy: false
            contentHeight: scol.height + 30
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBarXP {}
            function run(q) {
                sf.res = null; sf.err = ""; sf.busy = true;
                store.request({ Search: { query: q } }, function (ok, d, raw) {
                    sf.busy = false;
                    if (!ok || !d) { sf.err = store.friendly(raw); return; }
                    sf.res = { tracks: store.rows(d.tracks), artists: store.cards("artist", d.artists),
                               albums: store.cards("album", d.albums), playlists: store.cards("playlist", d.playlists) };
                });
            }
            Component.onCompleted: { if (store.page.query) { box.text = store.page.query; run(store.page.query); } box.forceActiveFocus(); }
            Column {
                id: scol
                width: sf.width
                Item {
                    width: parent.width
                    height: 64
                    WmpSearch {
                        id: box
                        x: 24
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(420, parent.width - 48)
                        height: 26
                        placeholder: "What do you want to listen to?"
                        onAccepted: (q) => { store.page.query = q; sf.run(q); }
                    }
                }
                Text {
                    visible: sf.res === null && (sf.busy || sf.err !== "")
                    leftPadding: 24
                    text: sf.err !== "" ? sf.err : "Searching\u2026"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.wmpSub
                }
                SectionTitle { text: "Songs"; visible: sf.res !== null && sf.res.tracks.length > 0 }
                SongTable {
                    x: 16
                    width: sf.width - 32
                    height: contentHeight
                    interactive: false
                    visible: sf.res !== null
                    rows: sf.res ? sf.res.tracks.slice(0, 10) : []
                    emptyText: ""
                }
                SectionTitle { text: "Artists"; visible: sf.res !== null && sf.res.artists.length > 0 }
                CardRow { items: sf.res ? sf.res.artists : []; visible: sf.res !== null && sf.res.artists.length > 0 }
                SectionTitle { text: "Albums"; visible: sf.res !== null && sf.res.albums.length > 0 }
                CardRow { items: sf.res ? sf.res.albums : []; visible: sf.res !== null && sf.res.albums.length > 0 }
                SectionTitle { text: "Playlists"; visible: sf.res !== null && sf.res.playlists.length > 0 }
                CardRow { items: sf.res ? sf.res.playlists : []; visible: sf.res !== null && sf.res.playlists.length > 0 }
            }
        }
    }

    // ---------------------------------------------------------------- Settings
    Component {
        id: settingsPage
        SettingsPage {}
    }

    // ---------------------------------------------------------------- Library
    Component {
        id: libraryPage
        LibraryPage {}
    }

    // ------------------------------------------------- playlist / album / liked / top
    Component {
        id: listPage
        SongTable {
            id: lt
            property var meta: null
            property var all: []
            property string q: ""
            readonly property string kind: store.page.kind
            contextKind: kind
            contextId: store.page.id || ""
            onRemoved: (id) => { all = all.filter(function (r) { return r.id !== id; }); }
            showAlbum: kind !== "album" && width > 620
            emptyText: meta === null ? "Loading\u2026" : (q !== "" ? "No matches." : "This list is empty.")
            rows: q === "" ? all : all.filter(function (r) { var s = (r.name + " " + r.artists + " " + r.album).toLowerCase(); return s.indexOf(q.toLowerCase()) >= 0; })
            function total(trs) { var t = 0; for (var i = 0; i < trs.length; i++) t += trs[i].durationMs; return t; }
            function fromLocal(list, title) {
                all = list;
                meta = { kind: "Playlist", title: title, owner: store.userName, details: list.length + " songs", image: "" };
            }
            Connections {
                target: store
                function onLikedChanged() { if (lt.kind === "liked") lt.fromLocal(store.liked, "Liked Songs"); }
                function onTopChanged() { if (lt.kind === "top") lt.fromLocal(store.top, "Top Tracks"); }
            }
            Component.onCompleted: {
                if (kind === "liked") { if (store.likedLoaded) fromLocal(store.liked, "Liked Songs"); return; }
                if (kind === "top") { store.ensure("top"); if (store.top.length) fromLocal(store.top, "Top Tracks"); return; }
                var req = { Get: { Item: [kind === "playlist" ? "Playlist" : "Album", { Id: store.page.id }] } };
                store.request(req, function (ok, d, raw) {
                    if (typeof store === "undefined")    // page was left before the reply came
                        return;
                    if (!ok || !d) { lt.emptyText = store.friendly(raw); return; }
                    var c = d.Playlist || d.Album || d;
                    var trs = store.rows(c.tracks);
                    var m = c.playlist || c.album;
                    if (kind === "album")
                        for (var i = 0; i < trs.length; i++)
                            if (!trs[i].image) trs[i].image = m.image || "";
                    var mins = Math.round(lt.total(trs) / 60000);
                    lt.meta = {
                        kind: kind === "playlist" ? "Playlist" : "Album",
                        title: m.name,
                        owner: kind === "playlist" ? (m.owner ? m.owner[0] : "") : Theme.artistNames(m.artists),
                        details: (kind === "album" && m.release_date ? String(m.release_date).substring(0, 4) + " \u2022 " : "") + trs.length + " songs, " + (mins >= 60 ? Math.floor(mins / 60) + " hr " + (mins % 60) + " min" : mins + " min"),
                        image: m.image || (trs.length ? trs[0].image : "")
                    };
                    lt.all = trs;
                });
            }
            headerContent: Component {
                PageHeader {
                    kind: lt.meta ? lt.meta.kind : (lt.kind === "album" ? "Album" : "Playlist")
                    title: lt.meta ? lt.meta.title : (store.page.title || "")
                    owner: lt.meta ? lt.meta.owner : ""
                    details: lt.meta ? lt.meta.details : ""
                    image: lt.meta ? lt.meta.image : ""
                    liked: lt.kind === "liked"
                    onPlay: (lt.kind === "playlist" || lt.kind === "album") ? store.playContext(lt.kind, store.page.id, "") : store.playUris(lt.all, 0)
                    canSmartShuffle: lt.all.length > 0
                    onSmartShuffle: store.smartShuffle(lt.all)
                    saveKind: lt.kind === "album" || (lt.kind === "playlist" && !store.ownsPlaylist(store.page.id || "")) ? lt.kind : ""
                    saveId: store.page.id || ""
                    onShufflePlay: {
                        if (!store.shuffle) store.toggleShuffle();
                        if (lt.kind === "playlist" || lt.kind === "album") store.playContext(lt.kind, store.page.id, "");
                        else store.playUris(lt.all, Math.floor(Math.random() * lt.all.length));
                    }
                    onFilter: (q) => lt.q = q
                }
            }
        }
    }

    // ---------------------------------------------------------------- Artist
    Component {
        id: artistPage
        Flickable {
            id: af
            property var topTracks: []
            property var albums: []
            property var related: []
            property string image: ""
            property bool loaded: false
            contentHeight: acol.height + 30
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBarXP {}
            Component.onCompleted: {
                store.request({ Get: { Item: ["Artist", { Id: store.page.id }] } }, function (ok, d) {
                    af.loaded = true;
                    var a = d ? (d.Artist || d) : null;
                    if (!ok || !a || !a.artist) return;
                    af.image = a.artist.image || "";
                    af.topTracks = store.rows(a.top_tracks);
                    af.albums = store.cards("album", a.albums);
                    af.related = store.cards("artist", a.related_artists);
                });
            }
            Column {
                id: acol
                width: af.width
                PageHeader {
                    width: af.width
                    kind: "Artist"
                    title: store.page.title || ""
                    details: af.loaded ? af.albums.length + " releases" : "Loading\u2026"
                    image: af.image
                    round: true
                    showSearch: false
                    saveKind: "artist"
                    saveId: store.page.id || ""
                    onPlay: store.playContext("artist", store.page.id, "")
                    onShufflePlay: { if (!store.shuffle) store.toggleShuffle(); store.playContext("artist", store.page.id, ""); }
                }
                SectionTitle { text: "Popular" }
                SongTable {
                    x: 16
                    width: af.width - 32
                    height: contentHeight
                    interactive: false
                    rows: af.topTracks
                    emptyText: af.loaded ? "" : "Loading\u2026"
                }
                SectionTitle { text: "Discography"; visible: af.albums.length > 0 }
                CardRow { items: af.albums; visible: af.albums.length > 0; limit: 30 }
                SectionTitle { text: "Fans also like"; visible: af.related.length > 0 }
                CardRow { items: af.related; visible: af.related.length > 0; limit: 20 }
            }
        }
    }
}
