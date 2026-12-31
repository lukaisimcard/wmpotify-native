import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects

// Synced lyrics: Spotify's own lyrics through the engine first, then LRCLIB.
// The current line is highlighted and kept centred; click a line to jump there.
Rectangle {
    id: ly
    property bool active: visible
    property bool onStage: true           // false inside the light/dark list pane
    property bool compact: false          // overlay on Now Playing: no background, smaller
    property bool big: false              // WMPotify full lyrics: transparent, big bold left-aligned lines
    property var lines: []                // [{ ms, text }]
    property bool synced: false
    property string state_: "idle"        // idle, loading, ok, none
    property string source: ""
    property string loadedFor: ""
    property int current: -1

    color: "transparent"
    gradient: compact || big ? null : bg
    Gradient {
        id: bg
        GradientStop { position: 0; color: Theme.stage0 }
        GradientStop { position: 0.6; color: Theme.stage1 }
        GradientStop { position: 1; color: Theme.stage2 }
    }

    function load() {
        var t = store.track;
        if (!active || !t || loadedFor === t.id)
            return;
        loadedFor = t.id;
        lines = [];
        current = -1;
        state_ = "loading";
        var want = t.id;
        store.request({ LyricsSynced: { id: t.id } }, function (ok, d) {
            if (want !== loadedFor)
                return;
            if (ok && d && d.length > 0) {
                var out = [];
                var anyTime = false;
                for (var i = 0; i < d.length; i++) {
                    out.push({ ms: d[i][0], text: d[i][1] });
                    if (d[i][0] > 0)
                        anyTime = true;
                }
                ly.synced = anyTime;
                ly.lines = out;
                ly.source = "Spotify";
                ly.state_ = "ok";
            } else {
                lrclib(t, want);
            }
        });
    }

    function parseLrc(txt) {
        var out = [];
        var re = /^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/;
        var rows = txt.split("\n");
        for (var i = 0; i < rows.length; i++) {
            var m = re.exec(rows[i].trim());
            if (m)
                out.push({ ms: Math.round((parseInt(m[1]) * 60 + parseFloat(m[2])) * 1000), text: m[3].trim() || "\u266A" });
        }
        return out;
    }

    function lrclib(t, want) {
        var artist = t.artists.split(",")[0].trim();
        var url = "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist) + "&track_name=" + encodeURIComponent(t.name)
            + "&album_name=" + encodeURIComponent(t.album) + "&duration=" + Math.round(t.durationMs / 1000);
        var x = new XMLHttpRequest();
        x.onreadystatechange = function () {
            if (x.readyState !== XMLHttpRequest.DONE || want !== ly.loadedFor)
                return;
            if (x.status === 200) {
                try {
                    var j = JSON.parse(x.responseText);
                    if (j.syncedLyrics) {
                        ly.lines = parseLrc(j.syncedLyrics);
                        ly.synced = true;
                    } else if (j.plainLyrics) {
                        ly.lines = j.plainLyrics.split("\n").map(function (s) { return { ms: 0, text: s }; });
                        ly.synced = false;
                    }
                } catch (e) {}
            }
            ly.source = "LRCLIB";
            ly.state_ = ly.lines.length > 0 ? "ok" : "none";
        };
        x.open("GET", url);
        x.send();
    }

    onActiveChanged: load()
    Connections {
        target: store
        function onTrackChanged() { ly.load(); }
    }
    Component.onCompleted: load()

    Timer {
        interval: 200
        repeat: true
        running: ly.active && ly.synced && ly.lines.length > 0
        onTriggered: {
            var p = store.position() + 250;
            var i = ly.current;
            if (i < 0 || i >= ly.lines.length || ly.lines[i].ms > p)
                i = 0;
            while (i + 1 < ly.lines.length && ly.lines[i + 1].ms <= p)
                i++;
            if (ly.lines.length && ly.lines[0].ms > p)
                i = -1;
            if (i !== ly.current) {
                ly.current = i;
                ly.follow();
            }
        }
    }

    // big view text size: scales with the stage (about 26 px small, up to 64 px)
    readonly property int bigFont: Math.round(Math.max(26, Math.min(64, Math.min(width / 26, height / 13))))

    // keep the current line in the middle unless the user is scrolling
    property bool userScrolled: false
    function follow() {
        if (current < 0 || lv.moving || userScrolled)
            return;
        lv.positionViewAtIndex(current, ListView.Center);
    }
    Timer {
        id: resumeFollow
        interval: 2500
        onTriggered: { ly.userScrolled = false; ly.follow(); }
    }

    // header (full view only)
    Column {
        id: head
        visible: !ly.compact && !ly.big
        x: 24
        y: 16
        spacing: 2
        Text { text: store.track ? store.track.name : ""; color: Theme.stageText; font.family: Theme.font; font.pixelSize: 18 }
        Text { text: store.track ? store.track.artists : ""; color: Theme.stageDim; font.family: Theme.font; font.pixelSize: 12 }
    }

    // big view: soft fade at the top and bottom edges
    Item {
        id: fadeMask
        anchors.fill: lv
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.18; color: "white" }
                GradientStop { position: 0.82; color: "white" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    ListView {
        id: lv
        anchors.fill: parent
        anchors.topMargin: ly.compact || ly.big ? 0 : 70
        anchors.bottomMargin: ly.compact || ly.big ? 0 : 20
        clip: true
        model: ly.lines
        spacing: ly.big ? Math.round(ly.bigFont * 0.55) : ly.compact ? 4 : 8
        interactive: !ly.compact
        highlightRangeMode: ListView.NoHighlightRange
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBarXP { visible: !ly.compact && !ly.big }
        header: Item { width: 1; height: lv.height / 2 - 24 }
        footer: Item { width: 1; height: lv.height / 2 }
        Behavior on contentY {
            enabled: !lv.moving
            NumberAnimation { duration: ly.big ? 520 : 260; easing.type: ly.big ? Easing.InOutCubic : Easing.OutCubic }
        }
        onMovementStarted: { ly.userScrolled = true; resumeFollow.stop(); }
        onMovementEnded: resumeFollow.restart()
        onHeightChanged: ly.follow()

        layer.enabled: ly.big
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            maskThresholdMin: 0.0
            maskSpreadAtMin: 1.0
        }

        // ListView resets each delegate's x, so every line is a full-width row
        // with the text centred inside it
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            width: lv.width
            height: line.height
            Text {
                id: line
                // distance from the current line drives size and brightness in the big view
                readonly property int dist: ly.synced && ly.current >= 0 ? Math.abs(row.index - ly.current) : 0
                // big view fills the stage: wide column, font follows the window size
                readonly property real colW: lv.width - 2 * Math.max(32, lv.width * 0.05)
                width: ly.big ? colW : lv.width - 40
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeight: ly.big ? 1.08 : 1.0
                text: row.modelData.text === "" && ly.big ? "\u266A" : row.modelData.text
                font.family: Theme.font
                font.pixelSize: ly.big ? ly.bigFont : ly.onStage ? (row.index === ly.current ? (ly.compact ? 20 : 24) : (ly.compact ? 15 : 18)) : (row.index === ly.current ? 14 : 12)
                font.bold: ly.big || row.index === ly.current
                scale: !ly.big || !ly.synced ? 1.0 : (dist === 0 ? 1.0 : 0.86)
                transformOrigin: Item.Center
                opacity: !ly.big ? 1.0 : !ly.synced ? 0.92 : (dist === 0 ? 1.0 : Math.max(0.22, 0.62 - (dist - 1) * 0.14))
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                layer.enabled: ly.big && dist === 0
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(1, 1, 1, 0.45)
                    shadowBlur: 0.6
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                }
                color: ly.big ? "#ffffff"
                     : ly.onStage
                       ? (!ly.synced ? "#d5e2ee" : (row.index === ly.current ? "#ffffff" : (row.index < ly.current ? "#5a7186" : "#9fb6cb")))
                       : (!ly.synced ? Theme.lyricNext : (row.index === ly.current ? Theme.lyricNow : (row.index < ly.current ? Theme.lyricPast : Theme.lyricNext)))
                style: ly.onStage && !ly.big ? Text.Outline : Text.Normal
                styleColor: row.index === ly.current && ly.onStage ? "#1d77c9" : "transparent"
                MouseArea {
                    anchors.fill: parent
                    enabled: ly.synced && (ly.big || !ly.compact || !ly.onStage)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: store.seekTo(row.modelData.ms)
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: ly.state_ !== "ok"
        text: !store.track ? "Play a song to see its lyrics."
            : (ly.state_ === "loading" ? "Looking for lyrics\u2026" : "No lyrics found for this song.")
        color: Theme.stageDim
        font.family: Theme.font
        font.pixelSize: ly.compact ? 12 : 14
    }
    Text {
        visible: !ly.compact && ly.state_ === "ok"
        anchors.right: ly.big ? undefined : parent.right
        anchors.horizontalCenter: ly.big ? parent.horizontalCenter : undefined
        anchors.bottom: parent.bottom
        anchors.margins: 8
        opacity: ly.big ? 0.6 : 1.0
        text: "Lyrics: " + ly.source + (ly.synced ? "" : " (not synced)")
        color: Theme.stageDim
        font.family: Theme.font
        font.pixelSize: 10
    }
}
