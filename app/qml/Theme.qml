pragma Singleton
import QtQuick

// Two Windows 7 / Frutiger Aero palettes.
//  light: sky-blue glass chrome, aqua orb, white content, sky stage with bubbles
//  dark:  glossy black glass chrome, blue glows, deep blue-grey content
QtObject {
    id: t
    property bool dark: false

    function pick(l, d) { return dark ? d : l; }

    // ---- custom colors (Settings > Colors) ----------------------------
    // Off by default. When on, the accent, background and window-frame
    // colors below replace the matching groups of the built-in palette;
    // text turns black or white to stay readable on the background.
    property bool custom: false
    property color accent: "#2871e9"
    property color background: "#242424"
    property color frame: "#0c1a2b"
    // glass opacity (Settings > Colors), for the built-in and custom colors:
    // 0 = clear glass, 1 = solid frame; -1 = the theme's own value
    property real glassOpacity: -1
    readonly property real glassA: glassOpacity >= 0 ? glassOpacity : (custom ? 0.6 : (dark ? 0.50 : 0.22))
    function lum(c) { return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b; }
    function cc(def, v) { return custom ? v : def; }
    readonly property bool bgLight: lum(background) > 0.5
    readonly property bool frameLight: lum(frame) * glassA + 0.15 * (1 - glassA) > 0.5
    readonly property color cText: bgLight ? "#000000" : "#ececec"
    readonly property color cSub: bgLight ? "#454c53" : "#a8a8a8"
    readonly property color cSub2: bgLight ? "#6f7378" : "#8a8a8a"
    readonly property color cCard: bgLight ? Qt.darker(background, 1.06) : Qt.lighter(background, 1.25)
    readonly property color cCardHover: bgLight ? Qt.darker(background, 1.12) : Qt.lighter(background, 1.45)
    readonly property color cPane: Qt.darker(background, 1.12)
    // the frame's hue at a mid lightness: used to recolor the skin bitmaps so
    // they match the frame tint (colorization keeps each pixel's shading)
    readonly property color frameHue: Qt.hsla(frame.hslHue < 0 ? 0 : frame.hslHue,
                                              frame.hslHue < 0 ? 0 : Math.max(frame.hslSaturation, 0.45), 0.62, 1)
    readonly property color cSel: Qt.rgba(accent.r, accent.g, accent.b, 0.35)

    // ---- Aero glass (top of the window, blurred by KWin) ----------------------
    readonly property color glassTint0: pick(Qt.rgba(0.66, 0.80, 0.94, 0.38), Qt.rgba(0.10, 0.14, 0.19, 0.55))
    readonly property color glassTint1: pick(Qt.rgba(0.50, 0.68, 0.88, 0.30), Qt.rgba(0.03, 0.05, 0.08, 0.62))
    readonly property color glassEdge: pick(Qt.rgba(0.36, 0.47, 0.60, 0.85), Qt.rgba(0, 0, 0, 0.9))
    readonly property color glassHi: pick(Qt.rgba(1, 1, 1, 0.55), Qt.rgba(1, 1, 1, 0.10))
    readonly property color glassText: pick("#000000", "#ffffff")
    readonly property color glassGlow: pick("#ffffff", "#000000")
    readonly property color glassDim: pick("#1c3149", "#d3d3d3")

    // Win7 command bar under the glass
    readonly property color cmd0: pick("#fdfeff", "#333333")
    readonly property color cmd1: pick("#eef3fa", "#282828")
    readonly property color cmd2: pick("#dde7f3", "#202020")
    readonly property color cmdEdge: pick("#a0afc3", "#090909")
    readonly property color cmdText: pick("#1e395b", "#e6e6e6")
    readonly property color cmdHot0: pick("#fbfdff", "#494949")
    readonly property color cmdHot1: pick("#e3effb", "#373737")
    readonly property color cmdHotEdge: pick("#99bbe0", "#737373")

    // ---- transport bar, mini player, orb: WMP12 dark glass in both themes -----
    // transport bar / mini player glass: WMP12 light glass or WMP11 black glass
    readonly property color chrome0: pick(Qt.rgba(0.97, 0.99, 1.0, 0.42), Qt.rgba(0.30, 0.33, 0.37, 0.50))
    readonly property color chrome1: pick(Qt.rgba(0.86, 0.92, 0.98, 0.30), Qt.rgba(0.10, 0.11, 0.13, 0.55))
    readonly property color chrome2: pick(Qt.rgba(0.78, 0.86, 0.95, 0.30), Qt.rgba(0.02, 0.025, 0.03, 0.62))
    readonly property color chrome3: pick(Qt.rgba(0.86, 0.92, 0.99, 0.40), Qt.rgba(0.07, 0.08, 0.10, 0.58))
    readonly property color chromeEdge: pick(Qt.rgba(0.42, 0.52, 0.64, 0.85), "#000000")
    readonly property color chromeHi: pick(Qt.rgba(1, 1, 1, 0.75), Qt.rgba(1, 1, 1, 0.16))
    readonly property color chromeText: pick("#0c1c2e", "#f4f4f4")
    readonly property color chromeDim: pick("#3d5470", "#a8a8a8")
    readonly property color chromeAccent: cc(pick("#1a5ea8", "#c4c4c4"), accent)

    // transport capsule
    readonly property color cap0: pick(Qt.rgba(1, 1, 1, 0.55), Qt.rgba(0.32, 0.35, 0.40, 0.55))
    readonly property color cap1: pick(Qt.rgba(0.92, 0.95, 0.99, 0.35), Qt.rgba(0.10, 0.11, 0.13, 0.55))
    readonly property color cap2: pick(Qt.rgba(0.85, 0.91, 0.98, 0.45), Qt.rgba(0.04, 0.05, 0.06, 0.60))
    readonly property color capEdge: pick(Qt.rgba(0.45, 0.56, 0.70, 0.85), Qt.rgba(0, 0, 0, 0.95))
    readonly property color capHi: pick(Qt.rgba(1, 1, 1, 0.85), Qt.rgba(1, 1, 1, 0.12))
    readonly property color capSep: pick(Qt.rgba(0.45, 0.56, 0.70, 0.5), Qt.rgba(1, 1, 1, 0.14))
    readonly property color capHover0: pick(Qt.rgba(0.75, 0.88, 1, 0.9), Qt.rgba(0.36, 0.70, 1, 0.35))
    readonly property color capHover1: pick(Qt.rgba(0.55, 0.78, 1, 0.5), Qt.rgba(0.10, 0.40, 0.75, 0.25))
    readonly property color capGlyph: pick("#2a5a92", "#e0e0e0")
    readonly property color capGlyphHot: pick("#0f3f78", "#ffffff")
    readonly property color capGlyphOn: cc(pick("#0a74da", "#acacac"), accent)
    readonly property color capGlyphOff: pick("#9aa9b8", "#555555")
    readonly property color pill0: pick("#ffffff", "#616161")
    readonly property color pill1: pick("#e4edf7", "#262626")
    readonly property color pill2: pick("#d3e1f0", "#0b0b0b")
    readonly property color pill3: pick("#e9f2fb", "#1e1e1e")
    readonly property color chromeShadow: pick("#000000", "#000000")

    readonly property color btn0: pick("#5a626b", "#616161")
    readonly property color btn1: pick("#272c32", "#2b2b2b")
    readonly property color btn2: pick("#0d0f12", "#0f0f0f")
    readonly property color btn3: pick("#1d2227", "#212121")
    readonly property color btnHot3: pick("#1b4a72", "#414141")
    readonly property color btnEdge: pick("#000000", "#000000")
    readonly property color btnGlyph: pick("#d7dee5", "#dddddd")
    readonly property color btnGlyphHot: pick("#ffffff", "#ffffff")

    readonly property color glow: cc(pick("#5cc4ff", "#acacac"), accent)
    readonly property color glowDeep: pick("#1d77c9", "#656565")
    readonly property color glowSoft: pick("#a9e0ff", "#d3d3d3")

    readonly property color orb0: pick("#b5e2ff", "#b5b5b5")
    readonly property color orb1: pick("#3d93dc", "#696969")
    readonly property color orb2: pick("#0f5aa8", "#3b3b3b")
    readonly property color orb3: pick("#3b9ce8", "#6f6f6f")
    readonly property color orb3Hot: pick("#62bdff", "#9e9e9e")
    readonly property color orbRim: pick(Qt.rgba(1, 1, 1, 0.85), Qt.rgba(0.55, 0.8, 1, 0.8))
    readonly property color orbEdge: pick("#1b4f86", "#000000")
    readonly property color orbGlyph: pick("#ffffff", "#ffffff")

    readonly property color groove: pick("#0b0d0f", "#0d0d0d")
    readonly property color grooveEdge: pick("#3d4650", "#444444")
    readonly property color fill0: pick("#b6e8ff", "#dcdcdc")
    readonly property color fill1: cc(pick("#1c7fd6", "#6b6b6b"), accent)

    // tabs on the glass (Play / Lyrics)
    readonly property color tabOn0: pick(Qt.rgba(1, 1, 1, 0.85), Qt.rgba(1, 1, 1, 0.22))
    readonly property color tabOn1: pick(Qt.rgba(1, 1, 1, 0.55), Qt.rgba(1, 1, 1, 0.10))
    readonly property color tabOnEdge: pick(Qt.rgba(0.25, 0.38, 0.55, 0.75), Qt.rgba(1, 1, 1, 0.30))
    readonly property color tabHover0: pick(Qt.rgba(1, 1, 1, 0.45), Qt.rgba(1, 1, 1, 0.12))
    readonly property color tabHover1: pick(Qt.rgba(1, 1, 1, 0.20), Qt.rgba(1, 1, 1, 0.05))

    // ---- library (content) area ----------------------------------------------
    readonly property color content: cc(pick("#EEF3FA", "#222222"), background)
    readonly property color rowAlt: cc(pick("#EEF3FA", "#222222"), background)
    readonly property color rowHover: cc(pick("#e5f3fb", "#303030"), cCard)
    readonly property color selTop: cc(pick("#dcebfc", "#3d3d3d"), cSel)
    readonly property color selLow: cc(pick("#c1dcfc", "#343434"), cSel)
    readonly property color selBorder: cc(pick("#7da2ce", "#666666"), accent)
    readonly property color hoverTop: cc(pick("#f8fbfe", "#333333"), cCard)
    readonly property color hoverLow: cc(pick("#e8f2fd", "#2c2c2c"), cCard)
    readonly property color hoverBorder: pick("#cde9f8", "#454545")
    readonly property color text: cc(pick("#000000", "#e4e4e4"), cText)
    readonly property color textDim: cc(pick("#434E54", "#a4a4a4"), cSub)
    readonly property color textFaint: cc(pick("#77797d", "#848484"), cSub2)
    readonly property color link: cc(pick("#2871e9", "#949494"), accent)
    readonly property color header: cc(pick("#003399", "#cdcdcd"), accent)
    readonly property color playingText: cc(pick("#2871e9", "#949494"), accent)
    readonly property color heart: pick("#d9365a", "#909090")
    readonly property color divider: pick("#a6b9dd", "#424242")

    readonly property color paneTop: cc(pick("#f5faff", "#202020"), background)
    readonly property color paneLow: cc(pick("#ddeaf6", "#161616"), cPane)
    readonly property color paneBorder: pick("#a9b7c9", "#111111")
    readonly property color paneGlyph: cc(pick("#2f6ea8", "#b5b5b5"), cSub)

    readonly property color addr0: cc(pick("#fdfeff", "#303030"), cCard)
    readonly property color addr1: cc(pick("#d6e6f4", "#1b1b1b"), cPane)
    readonly property color addrEdge: pick("#9fb7cc", "#060606")

    readonly property color colHead0: cc(pick("#ffffff", "#333333"), cCard)
    readonly property color colHead1: cc(pick("#f1f6fa", "#282828"), cCard)
    readonly property color colHead2: cc(pick("#e0e9f1", "#212121"), cPane)
    readonly property color colHeadEdge: pick("#bfcdda", "#3e3e3e")
    readonly property color colHeadText: cc(pick("#41607e", "#b9b9b9"), cSub)

    readonly property color hero0: cc(pick("#ffffff", "#242424"), background)
    readonly property color hero1: cc(pick("#e6f2fb", "#151515"), cPane)

    // light-area push buttons
    readonly property color push0: pick("#f2f2f2", "#444444")
    readonly property color push1: pick("#ebebeb", "#313131")
    readonly property color push2: pick("#dddddd", "#242424")
    readonly property color push3: pick("#cfcfcf", "#2f2f2f")
    readonly property color pushEdge: pick("#707070", "#0c0c0c")
    readonly property color pushText: cc(pick("#1b1b1b", "#eaeaea"), cText)

    // fields, menus, tooltips
    readonly property color field: pick("#ffffff", "#101010")
    readonly property color fieldEdge: pick("#8ea6bd", "#484848")
    readonly property color fieldFocus: cc(pick("#3d7bad", "#909090"), accent)
    readonly property color menu: cc(pick("#f7f9fb", "#212121"), background)
    readonly property color menuEdge: pick("#97a5b3", "#494949")
    readonly property color menuHot0: cc(pick("#f2f9fd", "#3d3d3d"), cCardHover)
    readonly property color menuHot1: cc(pick("#cfe8f7", "#343434"), cCardHover)
    readonly property color menuHotEdge: pick("#a8d8eb", "#777777")
    readonly property color tip0: cc(pick("#ffffff", "#363636"), cCard)
    readonly property color tip1: cc(pick("#e4ecf5", "#212121"), cPane)
    readonly property color tipEdge: pick("#767676", "#656565")
    readonly property color tipText: cc(pick("#3b3b3b", "#e6e6e6"), cText)

    // scroll bars
    readonly property color sbTrack: pick("#f0f3f6", "#181818")
    readonly property color sbTrackEdge: pick("#e1e7ec", "#232323")
    readonly property color sb0: pick("#f6f7f8", "#404040")
    readonly property color sb1: pick("#e4e7ea", "#333333")
    readonly property color sb2: pick("#d2d7dc", "#292929")
    readonly property color sbEdge: pick("#9ea6ae", "#555555")
    readonly property color sbHot0: pick("#e3f4fc", "#5d5d5d")
    readonly property color sbHot1: pick("#bfe4f8", "#4d4d4d")
    readonly property color sbHot2: pick("#9dd5f3", "#3f3f3f")
    readonly property color sbHotEdge: cc(pick("#3c7fb1", "#9b9b9b"), accent)

    // art placeholder
    readonly property color art0: pick("#eef5fb", "#363636")
    readonly property color art1: pick("#c8d9e8", "#0f0f0f")
    readonly property color artEdge: pick("#a3b8cb", "#000000")
    readonly property color artGlyph: pick("#93aec6", "#606060")

    // Now Playing stage: dark in both themes, like WMP12
    readonly property color stage0: pick("#10161c", "#151515")
    readonly property color stage1: pick("#05070a", "#070707")
    readonly property color stage2: pick("#000000", "#000000")
    readonly property color stageText: pick("#ffffff", "#ffffff")
    readonly property color stageDim: pick("#9aa7b4", "#a5a5a5")
    readonly property color bar0: pick("#d4f3ff", "#ebebeb")
    readonly property color bar1: pick("#4fb8f2", "#9f9f9f")
    readonly property color bar2: pick("#0d3a6c", "#323232")
    readonly property color barPeak: pick("#e9f8ff", "#f4f4f4")

    // lyrics (in the list pane they follow the content colours)
    readonly property color lyricNow: cc(pick("#0b4f94", "#ffffff"), accent)
    readonly property color lyricNowGlow: pick(Qt.rgba(0.6, 0.82, 1, 0.9), "#656565")
    readonly property color lyricNext: pick("#36506a", "#b2b2b2")
    readonly property color lyricPast: pick("#9aabbb", "#6d6d6d")


    // ---- WMPotify (Aero) values ----------------------------------------------
    readonly property color wmpWindow: cc(pick("#EEF3FA", "#1c1c1c"), background)
    readonly property color wmpMain: cc(pick("#EEF3FA", "#242424"), background)
    readonly property color wmpText: cc(pick("#000000", "#e4e4e4"), cText)
    readonly property color wmpSub: cc(pick("#434E54", "#a2a2a2"), cSub)
    readonly property color wmpSub2: cc(pick("#77797d", "#8a8a8a"), cSub2)
    readonly property color wmpHilight: cc(pick("#2871e9", "#f2f2f2"), accent)
    readonly property color wmpHeader: cc(pick("#003399", "#e6e6e6"), cText)
    readonly property color wmpHeaderLine: pick("#a6b9dd", "#3a3a3a")
    readonly property color wmpSepShadow: pick("#a9b7c9", "#111111")
    readonly property color wmpSepLight: pick("#f2f7fc", "#424242")
    readonly property color wmpQueueHover: pick("#d7dbe1", "#4b4b4b")
    readonly property color wmpSearchOuter: cc(pick("#f4f7fc", "#222222"), background)
    readonly property color wmpSearchInner: pick("#ffffff", "#121212")
    readonly property color wmpSearchTop: pick("#5e5f61", "#3d3d3d")
    readonly property color wmpSearchLow: pick("#c0c3c6", "#4d4d4d")
    readonly property color wmpSearchFace: pick("#f6f9fc", "#121212")
    readonly property color wmpCard: cc(pick("#e3e9f2", "#2a2a2a"), cCard)
    readonly property color wmpCardHover: cc(pick("#d6e2f1", "#353535"), cCardHover)
    readonly property color wmpFrameLine: Qt.rgba(0, 0, 0, 0.55)
    // Aero glass under the player bar (KWin blurs behind it)
    readonly property color glassTint: custom ? Qt.rgba(frame.r, frame.g, frame.b, glassA)
                                              : (dark ? Qt.rgba(0.04, 0.04, 0.04, glassA) : Qt.rgba(0.40, 0.58, 0.74, glassA))
    readonly property color glassTextC: cc(pick("#000000", "#ffffff"), (frameLight ? "#000000" : "#ffffff"))
    readonly property color glassGlowC: cc(pick("#ffffff", "#000000"), (frameLight ? "#ffffff" : "#000000"))
    // skin folders are set by the app at start (downloaded WMPotify skin)
    readonly property string skin: dark ? skinRootMono : skinRoot
    function img(p) { return skin + p; }

    readonly property string font: "Segoe UI"

    function msToTime(ms) {
        if (ms === undefined || ms === null || isNaN(ms) || ms < 0)
            return "0:00";
        var s = Math.floor(ms / 1000);
        var h = Math.floor(s / 3600);
        var m = Math.floor((s % 3600) / 60);
        var sec = s % 60;
        var ss = (sec < 10 ? "0" : "") + sec;
        if (h > 0)
            return h + ":" + (m < 10 ? "0" : "") + m + ":" + ss;
        return m + ":" + ss;
    }

    // spotify_player serialises std::time::Duration as {secs, nanos}
    function durMs(d) {
        if (d === undefined || d === null)
            return 0;
        if (typeof d === "number")
            return d;
        return (d.secs || 0) * 1000 + Math.floor((d.nanos || 0) / 1000000);
    }

    // ids may come as bare ids or as spotify:type:id URIs
    function bareId(id) {
        if (!id)
            return "";
        var s = String(id);
        var i = s.lastIndexOf(":");
        return i >= 0 ? s.substring(i + 1) : s;
    }

    function artistNames(list) {
        if (!list)
            return "";
        var out = [];
        for (var i = 0; i < list.length; i++)
            out.push(list[i].name);
        return out.join(", ");
    }

    function bestImage(images, want) {
        if (!images || images.length === 0)
            return "";
        var best = images[0];
        var target = want || 300;
        for (var i = 1; i < images.length; i++) {
            var w = images[i].width || target;
            var bw = best.width || target;
            if (Math.abs(w - target) < Math.abs(bw - target))
                best = images[i];
        }
        return best.url || "";
    }
}
