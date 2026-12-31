import QtQuick

// Spectrum bars fed by the engine's FFT of the audio actually playing.
// Polls about 25 times a second while visible and playing; bars glide between
// samples, each band has its own automatic gain so the treble side moves too,
// and a mirrored reflection sits under a glowing floor line (WMP "Bars" look).
Item {
    id: vis
    property bool active: visible && store.playing
    property var bands: []
    property var peaks: []
    property var gains: []
    property var peakHold: []
    property bool busy: false
    property int barCount: 40
    readonly property real floorY: height * 0.78     // baseline: bars above, reflection below
    readonly property real maxBar: floorY - 8

    function shape(raw) {
        var n = barCount, out = [], g = gains.length === n ? gains.slice() : [];
        // Spotify streams are cut off around 16 kHz: leave the empty top bands out
        var step = raw.length * 0.85 / n;
        for (var i = 0; i < n; i++) {
            // loudest source band that falls into this bar
            var a = Math.floor(i * step), b = Math.max(a + 1, Math.floor((i + 1) * step)), s = 0;
            for (var k = a; k < b; k++)
                s = Math.max(s, raw[k] || 0);
            // per-band auto gain: remember each band's recent loudest level
            var gi = g.length === n ? g[i] : 0.3;
            gi = Math.max(s, gi * 0.996, 0.06);
            g[i] = gi;
            var v = 0.3 * s + 0.7 * (s / gi);
            // gentle tilt so the right side is not starved
            v *= 0.82 + 0.3 * (i / n);
            out.push(Math.min(1, Math.pow(v, 1.15)));
        }
        gains = g;
        return out;
    }

    function updatePeaks(out) {
        var n = barCount;
        var p = peaks.length === n ? peaks.slice() : out.slice();
        var h = peakHold.length === n ? peakHold.slice() : out.map(function () { return 0; });
        for (var j = 0; j < n; j++) {
            if (out[j] >= p[j]) {
                p[j] = out[j];
                h[j] = 8;                 // hold the cap for ~8 frames
            } else if (h[j] > 0) {
                h[j] -= 1;
            } else {
                p[j] = Math.max(out[j], p[j] - 0.018);
            }
        }
        peaks = p;
        peakHold = h;
    }

    Timer {
        interval: 40
        repeat: true
        running: vis.active && backend.engineState === "ready"
        onTriggered: {
            if (vis.busy)
                return;
            vis.busy = true;
            store.request("Vis", function (ok, d) {
                vis.busy = false;
                if (!ok || !d || !d.bands || d.bands.length === 0)
                    return;
                var out = vis.shape(d.bands);
                vis.updatePeaks(out);
                vis.bands = out;
            });
        }
    }
    // let the bars fall when paused
    Timer {
        interval: 40
        repeat: true
        running: vis.visible && !store.playing && vis.bands.length > 0
        onTriggered: {
            var b = vis.bands.map(function (x) { return x * 0.82; });
            vis.updatePeaks(b);
            var done = b.every(function (x) { return x < 0.01; });
            vis.bands = done ? [] : b;
            if (done)
                vis.peaks = [];
        }
    }

    Row {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 4
        property real bw: Math.max(3, (vis.width - (vis.barCount - 1) * spacing) / vis.barCount)
        Repeater {
            model: vis.barCount
            Item {
                id: cell
                required property int index
                property real level: vis.bands[index] || 0
                property real peak: vis.peaks[index] || 0
                width: row.bw
                height: vis.height

                // bar
                Rectangle {
                    id: barRect
                    y: vis.floorY - height
                    width: parent.width
                    height: Math.max(2, cell.level * vis.maxBar)
                    Behavior on height { NumberAnimation { duration: 70 } }
                    radius: 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.bar0 }
                        GradientStop { position: 0.3; color: Theme.bar1 }
                        GradientStop { position: 1.0; color: Theme.bar2 }
                    }
                    // glassy highlight down the left half
                    Rectangle {
                        width: parent.width * 0.45
                        height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.32) }
                            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.0) }
                        }
                    }
                }
                // peak cap
                Rectangle {
                    width: parent.width
                    height: 2
                    y: vis.floorY - Math.max(4, cell.peak * vis.maxBar) - 4
                    Behavior on y { NumberAnimation { duration: 70 } }
                    color: Theme.barPeak
                    visible: cell.peak > 0.02
                }
                // reflection
                Rectangle {
                    y: vis.floorY + 3
                    width: parent.width
                    height: Math.min(vis.height - vis.floorY - 3, barRect.height * 0.45)
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.31, 0.72, 0.95, 0.30) }
                        GradientStop { position: 1.0; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.0) : Qt.rgba(0.31, 0.72, 0.95, 0.0) }
                    }
                }
            }
        }
    }

    // glowing floor line
    Rectangle {
        y: vis.floorY + 1
        width: parent.width
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.75) : Qt.rgba(0.6, 0.88, 1, 0.75) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: vis.floorY - height - 30
        visible: vis.bands.length === 0 && !store.playing
        text: "Play something to see the visualization"
        color: Theme.stageDim
        font.family: Theme.font
        font.pixelSize: 13
    }
}
