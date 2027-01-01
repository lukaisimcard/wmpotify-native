import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import QtCore
import com.glassplayer.app

Window {
    id: win
    // Closing the main window always ends the app (and with it the engine),
    // whatever other windows Qt still counts as open.
    onClosing: (close) => {
        ui.sync();            // save settings now: the process ends right after
        backend.quitApp();    // stops the engine and ends this process
    }
    width: ui.w
    height: ui.h
    minimumWidth: 780
    minimumHeight: 500
    visible: !ui.mini
    color: "transparent"
    title: store.playing && store.track ? store.track.name + " - wmpotify-native" : "wmpotify-native"

    onWidthChanged: if (visibility === Window.Windowed) ui.w = width
    onHeightChanged: if (visibility === Window.Windowed) ui.h = height

    Settings {
        id: ui
        category: "ui"
        property int w: 1150
        property int h: 680
        property bool listPane: true
        property string npMode: "bars"      // "art" or "bars"
        property bool npLyrics: false
        property bool mini: false
        property int tab: 1                 // 0 now playing, 1 library
        property string paneTab: "play"     // list pane: "play" or "lyrics"
        property string lastPage: "home"
        property bool discord: true         // Discord "Listening to" status
        property bool autoUpdate: true      // check GitHub for new versions
        property string themeMode: "system" // system, light, dark
        property real rowScale: 1.0         // song lists: size of rows and text
        property int rowGap: 0              // song lists: extra space between rows (px)
        // custom colors (Settings > Colors)
        property bool customColors: false
        property string accent: "#2871e9"
        property string background: "#242424"
        property string frame: "#0c1a2b"
        property real glassOpacity: -1      // -1: the theme's own glass
    }
    Binding { target: Theme; property: "custom"; value: ui.customColors }
    Binding { target: Theme; property: "accent"; value: ui.accent }
    Binding { target: Theme; property: "background"; value: ui.background }
    Binding { target: Theme; property: "frame"; value: ui.frame }
    Binding { target: Theme; property: "glassOpacity"; value: ui.glassOpacity }

    property string themeOverride: ""
    property string userOverride: ""          // --user=NAME (screenshots)
    Binding {
        target: Theme
        property: "dark"
        value: {
            var m = win.themeOverride !== "" ? win.themeOverride : ui.themeMode;
            if (m === "dark")
                return true;
            if (m === "light")
                return false;
            return Qt.styleHints.colorScheme === Qt.ColorScheme.Dark;
        }
    }

    Connections {
        target: Qt.application
        function onAboutToQuit() { backend.stopEngine(); }    // closing stops everything
    }

    Backend {
        id: backend
        onReply: (tag, ok, data) => store.handle(tag, ok, data)
        onEngineStateChanged: {
            if (engineState === "ready")
                store.onReady();
        }
    }

    // small button used by the update card and dialogs
    component CardButton: Rectangle {
        id: cb
        property string text: ""
        property bool primary: false
        signal clicked
        width: cbt.implicitWidth + 24
        height: 26
        radius: 3
        color: primary ? (cbm.containsMouse ? Qt.lighter(Theme.wmpHilight, 1.15) : Theme.wmpHilight)
                       : (cbm.containsMouse ? Theme.wmpCardHover : Theme.wmpCard)
        border.color: primary ? Theme.wmpHilight : Theme.wmpHeaderLine
        Text { id: cbt; anchors.centerIn: parent; text: cb.text; color: cb.primary ? Theme.wmpMain : Theme.text; font.family: Theme.font; font.pixelSize: 12 }
        MouseArea { id: cbm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cb.clicked() }
    }

    // ------------------------------------------------------------------
    // Shared state: playback, library data, navigation
    // ------------------------------------------------------------------
    QtObject {
        id: store
        property var cbs: ({})
        property int seq: 0

        // playback
        property bool hasPlayback: false
        property bool playing: false
        property var track: null          // { id, uri, name, artists, artistId, album, albumId, image, durationMs }
        property real progressMs: 0
        property real progressAt: 0       // Date.now() when progressMs was read
        property real progressRate: 1     // clock speed while easing out a small drift
        property int volume: 70
        property bool shuffle: false
        property string repeat: "off"
        property string contextUri: ""
        property string deviceName: ""
        property string lastTrackId: ""
        property real volumeHoldUntil: 0       // ms timestamps: real, an int overflows
        property real shuffleHoldUntil: 0      // ignore stale polls right after a shuffle change
        property real seekHoldUntil: 0
        property real startHoldUntil: 0        // a clicked song is shown before the engine reports it

        // library
        property var playlists: []
        property string userName: ""
        property var liked: []
        property var likedSet: ({})
        property bool likedLoaded: false
        property var albums: []
        property var artists: []
        property var top: []
        property var queue: []

        // navigation
        property var history: []
        property int histPos: -1
        property var page: ({ kind: "home", title: "Home" })

        property string toast: ""

        // Requests made before the engine is ready (a page opened at start)
        // wait here and are sent once it is, instead of failing silently.
        property var waiting: []
        function request(obj, cb) {
            if (backend.engineState !== "ready") {
                waiting.push([obj, cb]);
                return;
            }
            seq += 1;
            var tag = "r" + seq;
            if (cb)
                cbs[tag] = cb;
            backend.call(tag, typeof obj === "string" ? JSON.stringify(obj) : JSON.stringify(obj));
        }

        function handle(tag, ok, data) {
            var cb = cbs[tag];
            if (!cb)
                return;
            delete cbs[tag];
            var parsed = null;
            if (ok && data.length > 0) {
                try {
                    parsed = JSON.parse(data);
                } catch (e) {
                    parsed = data;
                }
            }
            cb(ok, parsed, data);
        }

        function say(msg) {
            toast = msg;
            toastTimer.restart();
        }

        // ---- updates (GitHub releases) ---------------------------------
        property var update: null           // { version, assetUrl, sumsUrl, asset, page }
        property string updateState: ""     // "", "available", "installing", "failed"
        property string updateError: ""
        function newer(a, b) {              // is version a newer than b?
            var x = a.split("."), y = b.split(".");
            for (var i = 0; i < 3; i++) {
                var d = (parseInt(x[i]) || 0) - (parseInt(y[i]) || 0);
                if (d !== 0)
                    return d > 0;
            }
            return false;
        }
        function checkUpdates(manual) {
            seq += 1;
            var tag = "r" + seq;
            cbs[tag] = function (ok, r) {
                if (!ok || !r || !r.tag_name) {
                    if (manual) say("Couldn't check for updates");
                    return;
                }
                var v = String(r.tag_name).replace(/^v/, "");
                if (!newer(v, backend.appVersion())) {
                    if (manual) say("wmpotify-native is up to date");
                    return;
                }
                var an = backend.updateAssetName(v), sn = backend.updateSumsName(), a = "", s = "";
                for (var i = 0; i < (r.assets || []).length; i++) {
                    if (r.assets[i].name === an) a = r.assets[i].browser_download_url;
                    if (r.assets[i].name === sn) s = r.assets[i].browser_download_url;
                }
                if (a === "" || s === "") {
                    if (manual) say("Version " + v + " isn't ready for this system yet");
                    return;
                }
                update = { version: v, assetUrl: a, sumsUrl: s, asset: an, page: r.html_url };
                updateState = "available";
            };
            backend.fetch(tag, "https://api.github.com/repos/lukaisimcard/wmpotify-native/releases/latest");
        }
        function installUpdate() {
            if (!update)
                return;
            updateState = "installing";
            seq += 1;
            var tag = "r" + seq;
            cbs[tag] = function (ok, p, raw) {
                if (ok) {
                    backend.relaunch();
                    Qt.quit();
                } else {
                    updateState = "failed";
                    updateError = raw;
                }
            };
            backend.installUpdate(tag, update.assetUrl, update.sumsUrl, update.asset);
        }

        // ---- Spotify Web API (library, playlists, profile) -------------
        property var me: null               // the signed-in user's profile
        function api(method, path, query, body, cb) {
            var q = [];
            for (var k in (query || {}))
                q.push([k, String(query[k])]);
            request({ WebApi: { method: method, path: path, query: q, body: body === undefined ? null : body } }, cb);
        }
        function loadMe() {
            api("GET", "me", {}, null, function (ok, d) {
                if (ok && d && d.id) {
                    me = d;
                    if (win.userOverride === "" && d.display_name)
                        userName = d.display_name;
                }
            });
        }
        property var recent: []             // recently played songs (newest first, no repeats)
        function loadRecent() {
            api("GET", "me/player/recently-played", { limit: 50 }, null, function (ok, d) {
                if (!ok || !d || !d.items)
                    return;
                var seen = {}, out = [];
                for (var i = 0; i < d.items.length; i++) {
                    var r = trackRow(d.items[i].track);
                    if (r && !seen[r.id]) {
                        seen[r.id] = true;
                        out.push(r);
                    }
                }
                recent = out;
            });
        }
        function ownsPlaylist(id) {
            if (!me)
                return false;
            for (var i = 0; i < playlists.length; i++)
                if (playlists[i].id === id)
                    return playlists[i].ownerId === me.id;
            return false;
        }
        function myPlaylists() {
            var out = [];
            for (var i = 0; i < playlists.length; i++)
                if (me && playlists[i].ownerId === me.id)
                    out.push(playlists[i]);
            return out;
        }
        function addToPlaylist(row, pl) {
            api("POST", "playlists/" + pl.id + "/tracks", {}, { uris: [row.uri] }, function (ok, d, raw) {
                say(ok ? "Added to " + pl.name : friendly(raw));
            });
        }
        function removeFromPlaylist(row, playlistId, done) {
            api("DELETE", "playlists/" + playlistId + "/tracks", {}, { tracks: [{ uri: row.uri }] }, function (ok, d, raw) {
                say(ok ? "Removed \u201c" + row.name + "\u201d" : friendly(raw));
                if (ok && done)
                    done();
            });
        }
        function createPlaylist(name, row) {
            if (!me)
                return;
            api("POST", "users/" + me.id + "/playlists", {}, { "name": name, "public": false }, function (ok, d, raw) {
                if (!ok || !d || !d.id) {
                    say(friendly(raw));
                    return;
                }
                say("Created " + name);
                if (row)
                    addToPlaylist(row, { id: d.id, name: name });
                loadLibrary();
            });
        }
        // Save / follow: kind is "album", "artist" or "playlist"
        function libraryPath(kind, id) {
            return kind === "album" ? ["me/albums", { ids: id }]
                 : kind === "artist" ? ["me/following", { type: "artist", ids: id }]
                 : ["playlists/" + id + "/followers", {}];
        }
        function isSaved(kind, id, cb) {
            var p = kind === "album" ? ["me/albums/contains", { ids: id }]
                  : kind === "artist" ? ["me/following/contains", { type: "artist", ids: id }]
                  : ["playlists/" + id + "/followers/contains", {}];
            api("GET", p[0], p[1], null, function (ok, d) { cb(ok && Array.isArray(d) && d[0] === true); });
        }
        function setSaved(kind, id, name, on, cb) {
            var p = libraryPath(kind, id);
            api(on ? "PUT" : "DELETE", p[0], p[1], kind === "playlist" ? {} : null, function (ok, d, raw) {
                if (!ok) {
                    say(friendly(raw));
                    return;
                }
                say((on ? (kind === "artist" ? "Following " : "Saved ") : (kind === "artist" ? "Unfollowed " : "Removed ")) + name);
                if (cb)
                    cb(on);
                albums = []; artists = []; ensure("albums"); ensure("artists");
                loadLibrary();
            });
        }
        function songRadio(row) {
            say("Starting radio for \u201c" + row.name + "\u201d\u2026");
            request({ Radio: { seed_uri: row.uri } }, function (ok, d, raw) {
                if (!ok || !Array.isArray(d) || !d.length) {
                    say("No radio for this song");
                    return;
                }
                var list = [row];
                for (var i = 0; i < d.length; i++) {
                    var r = trackRow(d[i]);
                    if (r && r.id !== row.id)
                        list.push(r);
                }
                playUris(list, 0);
            });
        }
        function copyLink(url) {
            clip.text = url;
            clip.selectAll();
            clip.copy();
            say("Link copied");
        }

        // ---- sleep timer ------------------------------------------------
        property real sleepAt: 0            // Date.now() to pause at; 0 = off
        property bool sleepEndOfSong: false
        property int sleepMinutes: 0        // what was chosen (for Settings)
        function setSleep(minutes) {        // 0 off, -1 end of song
            sleepMinutes = minutes;
            sleepEndOfSong = minutes === -1;
            sleepAt = minutes > 0 ? Date.now() + minutes * 60000 : 0;
            say(minutes === 0 ? "Sleep timer off" : minutes === -1 ? "Music stops after this song" : "Music stops in " + minutes + " minutes");
        }
        function sleepNow() {
            sleepAt = 0;
            sleepEndOfSong = false;
            sleepMinutes = 0;
            cmd("Pause");
            say("Sleep timer: music paused");
        }
        onLastTrackIdChanged: if (sleepEndOfSong && playing) sleepNow()

        // ---- Spotify Connect devices ----------------------------------
        property var devices: []
        // this computer's name in Spotify Connect (Settings > Device name)
        property string localName: JSON.parse(backend.deviceSettings()).name || "wmpotify-native"
        property bool devicesLoading: false
        function loadDevices() {
            devicesLoading = true;
            request({ Get: { Key: "Devices" } }, function (ok, d) {
                devicesLoading = false;
                devices = ok && Array.isArray(d) ? d : [];
            });
        }
        function connectDevice(d) {
            if (d.is_active || !d.id)
                return;
            say("Playing on " + d.name + "\u2026");
            request({ Connect: { Id: d.id } }, function (ok, r, raw) {
                if (!ok)
                    say("Couldn't switch to " + d.name);
                refreshSoon.restart();
                refreshLater.restart();
            });
        }

        // ---- conversions --------------------------------------------
        function trackRow(t) {
            if (!t)
                return null;
            var id = Theme.bareId(t.id);
            return {
                id: id,
                uri: "spotify:track:" + id,
                name: t.name || "",
                artists: Theme.artistNames(t.artists),
                artistId: t.artists && t.artists.length ? Theme.bareId(t.artists[0].id) : "",
                album: t.album ? t.album.name : "",
                albumId: t.album ? Theme.bareId(t.album.id) : "",
                image: t.album ? (t.album.image || Theme.bestImage(t.album.images, 300)) : "",
                durationMs: t.duration_ms !== undefined ? t.duration_ms : Theme.durMs(t.duration),
                explicit: !!t.explicit
            };
        }
        function rows(list) {
            var out = [];
            if (!list)
                return out;
            for (var i = 0; i < list.length; i++) {
                var r = trackRow(list[i]);
                if (r)
                    out.push(r);
            }
            return out;
        }
        function itemCard(kind, o) {
            var sub = "";
            if (kind === "album")
                sub = Theme.artistNames(o.artists) + (o.release_date ? " \u2022 " + String(o.release_date).substring(0, 4) : "");
            else if (kind === "playlist")
                sub = o.owner ? "by " + o.owner[0] : "";
            else if (kind === "artist")
                sub = "Artist";
            return { kind: kind, id: Theme.bareId(o.id), name: o.name || "", sub: sub, image: o.image || Theme.bestImage(o.images, 300),
                     ownerId: kind === "playlist" && o.owner ? String(o.owner[1] || "") : "" };
        }
        function cards(kind, list) {
            var out = [];
            if (!list)
                return out;
            for (var i = 0; i < list.length; i++)
                if (list[i])
                    out.push(itemCard(kind, list[i]));
            return out;
        }

        // ---- engine life cycle ---------------------------------------
        function onReady() {
            var w = waiting;
            waiting = [];
            for (var i = 0; i < w.length; i++)
                request(w[i][0], w[i][1]);
            pollPlayback();
            loadLibrary();
            loadMe();
            // load all of Home now, so it is complete when shown
            ensure("albums");
            ensure("artists");
            ensure("top");
            loadRecent();
        }

        function loadLibrary() {
            request({ Get: { Key: "UserPlaylists" } }, function (ok, d) {
                if (ok && d) {
                    var list = [];
                    for (var i = 0; i < d.length; i++) {
                        var p = d[i].Playlist ? d[i].Playlist : d[i];
                        if (p && p.id)
                            list.push(itemCard("playlist", p));
                    }
                    playlists = list;
                    // the most common playlist owner (other than Spotify) is the user
                    var counts = {}, best = "", bn = 0;
                    for (var k = 0; k < d.length; k++) {
                        var pl = d[k].Playlist ? d[k].Playlist : d[k];
                        var o = pl && pl.owner ? pl.owner[0] : "";
                        if (o && o !== "Spotify") {
                            counts[o] = (counts[o] || 0) + 1;
                            if (counts[o] > bn) { bn = counts[o]; best = o; }
                        }
                    }
                    userName = win.userOverride !== "" ? win.userOverride : best;
                }
            });
            request({ Get: { Key: "UserLikedTracks" } }, function (ok, d) {
                if (ok && d) {
                    liked = rows(d);
                    var s = {};
                    for (var i = 0; i < liked.length; i++)
                        s[liked[i].id] = true;
                    likedSet = s;
                    likedLoaded = true;
                }
            });
        }

        property var loading: ({})          // kinds with a request in flight
        function ensure(kind, retry) {
            var key = kind === "albums" ? "UserSavedAlbums" : kind === "artists" ? "UserFollowedArtists"
                    : kind === "top" ? "UserTopTracks" : "";
            var have = kind === "albums" ? albums : kind === "artists" ? artists : top;
            if (key === "" || have.length > 0 || loading[kind])
                return;
            loading[kind] = true;
            request({ Get: { Key: key } }, function (ok, d) {
                loading[kind] = false;
                if (ok && d) {
                    if (kind === "albums") albums = cards("album", d);
                    else if (kind === "artists") artists = cards("artist", d);
                    else top = rows(d);
                } else if (!retry) {            // try once more a little later
                    retryLater.kinds.push(kind);
                    retryLater.restart();
                }
            });
        }

        // ---- playback -------------------------------------------------
        property bool pollBusy: false
        function pollPlayback() {
            if (pollBusy || backend.engineState !== "ready")
                return;
            pollBusy = true;
            var sentAt = Date.now();
            request({ Get: { Key: "Playback" } }, function (ok, p) {
                pollBusy = false;
                if (!ok) {
                    return;
                }
                applyPlayback(p, sentAt);
            });
        }

        // Set the local playback clock from a poll without it ever running
        // backwards: a small difference (the reply's travel time, timer
        // jitter) is eased out over the next two seconds by running the clock
        // a little faster or slower. Only a real jump (seek, pause, resume,
        // new song, more than 1.5 s off) snaps it.
        function syncClock(reportedMs, nowPlaying, sentAt, newSong) {
            var now = Date.now();
            // the engine read the position about half way through the round trip
            var at = sentAt ? (sentAt + now) / 2 : now;
            var target = reportedMs + (nowPlaying ? now - at : 0);
            var shown = position();
            var err = target - shown;
            if (!nowPlaying || !playing || newSong || Math.abs(err) > 1500) {
                progressMs = target;
                progressRate = 1;
            } else {
                progressMs = shown;
                progressRate = Math.max(0.85, Math.min(1.15, 1 + err / 2000));
            }
            progressAt = now;
        }

        function applyPlayback(p, sentAt) {
            if (!p || typeof p !== "object") {
                hasPlayback = false;
                playing = false;
                return;
            }
            // the engine still reports the previous song for a moment after a click
            if (Date.now() < startHoldUntil && (!p.item || Theme.bareId(p.item.id) !== lastTrackId))
                return;
            startHoldUntil = 0;
            hasPlayback = true;
            var nowPlaying = !!p.is_playing;
            if (Date.now() > seekHoldUntil) {
                var rep = p.progress_ms !== undefined && p.progress_ms !== null ? p.progress_ms : 0;
                var newId = p.item ? Theme.bareId(p.item.id) : "";
                syncClock(rep, nowPlaying, sentAt, newId !== "" && newId !== Theme.bareId(lastTrackId));
            }
            playing = nowPlaying;
            if (Date.now() > shuffleHoldUntil)
                shuffle = !!p.shuffle_state;
            repeat = p.repeat_state || "off";
            contextUri = p.context ? (p.context.uri || "") : "";
            if (p.device) {
                deviceName = p.device.name || "";
                if (Date.now() > volumeHoldUntil && p.device.volume_percent !== undefined && p.device.volume_percent !== null)
                    volume = p.device.volume_percent;
            }
            var t = p.item ? trackRow(p.item) : null;
            if (t && p.item.album && p.item.album.images)
                t.image = Theme.bestImage(p.item.album.images, 640);
            if (!t) {
                track = null;
                return;
            }
            if (t.id !== lastTrackId) {
                lastTrackId = t.id;
                track = t;
                refreshQueue();
            } else if (track && ((!track.image && t.image) || !track.durationMs)) {
                track = t;                       // fill in what a clicked row lacked
            }
        }

        function position() {
            if (!playing)
                return progressMs;
            var el = Math.max(0, Date.now() - progressAt);
            var eased = Math.min(el, 2000);       // the drift correction lasts 2 s at most
            var p = progressMs + eased * progressRate + (el - eased);
            return Math.min(track ? track.durationMs : 0, p);
        }

        function cmd(c, after) {
            request({ Playback: c }, function (ok, d, raw) {
                if (!ok)
                    say(friendly(raw));
                refreshSoon.restart();
                if (after)
                    after(ok);
            });
        }
        function friendly(raw) {
            if (!raw)
                return "Something went wrong.";
            if (raw.indexOf("no active playback") >= 0 || raw.indexOf("NO_ACTIVE_DEVICE") >= 0)
                return "Nothing is playing yet. Pick a song in the Library.";
            if (raw === "engine-down")
                return "The player engine is not running.";
            if (raw === "engine-timeout")
                return "Spotify is taking a long time to answer.";
            return raw.length > 160 ? raw.substring(0, 160) + "\u2026" : raw;
        }
        function playPause() {
            if (!hasPlayback && liked.length > 0) {
                playUris(liked, 0);
                return;
            }
            progressMs = position();
            progressAt = Date.now();
            progressRate = 1;
            playing = !playing;
            cmd("PlayPause");
        }
        function stop() {
            cmd("Pause", function () { cmd({ SeekTo: 0 }); });
            playing = false;
            progressMs = 0;
        }
        function skipReset() {
            progressMs = 0;
            progressAt = Date.now();
            progressRate = 1;
            seekHoldUntil = Date.now() + 800;
            refreshLater.restart();
        }
        function next() { skipReset(); cmd("Next"); }
        function previous() { skipReset(); cmd("Previous"); }
        // ---- shuffle: one button, Off -> Shuffle -> Smart Shuffle -> Off ----
        // Changing the mode never changes the current song: it keeps playing
        // where it is and only what comes next is reordered.
        // Smart Shuffle (as in Spotify): the list in random order with a
        // recommended song (Spotify radio, seeded by the list) after every three.
        property bool smartOn: false
        property var smartIds: ({})         // ids of the recommended songs
        property var playingList: []        // rows of what was started from a page, in order
        property var smartBase: []          // the list Smart Shuffle was made from, in order
        readonly property string shuffleMode: smartOn ? "smart" : (shuffle ? "shuffle" : "off")
        function toggleShuffle() { cycleShuffle(); }
        function cycleShuffle() {
            shuffleHoldUntil = Date.now() + 4000;
            if (smartOn) {                      // Smart Shuffle -> off: back to the list's order
                smartOn = false;
                shuffle = false;
                smartIds = ({});
                if (smartBase.length)
                    reloadKeepingSong(smartBase);
                cmd({ SetShuffle: false });
                say("Shuffle off");
            } else if (shuffle) {               // Shuffle -> Smart Shuffle
                currentList(function (list) {
                    if (!list.length) {
                        say("Smart Shuffle needs a playlist, album or song list playing");
                        return;
                    }
                    smartBase = list;
                    makeSmart(list, function (mixed) {
                        shuffle = false;            // the mixed order is already random
                        cmd({ SetShuffle: false });
                        smartOn = true;
                        reloadKeepingSong(mixed);
                    });
                });
            } else {                            // off -> Shuffle
                shuffle = true;
                cmd({ SetShuffle: true });
                say("Shuffle on");
            }
        }
        // the song list that is playing now, in order
        function currentList(cb) {
            var cu = contextUri;
            if (cu.indexOf("spotify:playlist:") === 0 || cu.indexOf("spotify:album:") === 0) {
                var kind = cu.indexOf("spotify:playlist:") === 0 ? "Playlist" : "Album";
                var id = cu.substring(cu.lastIndexOf(":") + 1);
                request({ Get: { Item: [kind, { Id: id }] } }, function (ok, d) {
                    var c = ok && d ? (d.Playlist || d.Album || d) : null;
                    cb(c && c.tracks ? rows(c.tracks) : fallbackList());
                });
                return;
            }
            cb(playingList.length ? playingList : fallbackList());
        }
        function fallbackList() {                // what is playing plus the queue
            var out = track ? [track] : [];
            for (var i = 0; i < queue.length; i++)
                out.push(queue[i]);
            return out;
        }
        function shuffled(list) {
            var a = list.slice();
            for (var i = a.length - 1; i > 0; i--) {
                var j = Math.floor(Math.random() * (i + 1));
                var t = a[i]; a[i] = a[j]; a[j] = t;
            }
            return a;
        }
        function makeSmart(list, done) {
            var own = shuffled(list);
            var have = {};
            for (var k = 0; k < own.length; k++)
                have[own[k].id] = true;
            var seeds = own.slice(0, Math.min(3, own.length));
            var recs = [], pending = seeds.length;
            say("Smart Shuffle: finding songs you might like\u2026");
            function finish() {
                recs = shuffled(recs);
                var mixed = [], ids = {};
                for (var n = 0; n < own.length && mixed.length < 1000; n++) {
                    mixed.push(own[n]);
                    if (n % 3 === 2 && recs.length) {
                        var r = recs.shift();
                        ids[r.id] = true;
                        mixed.push(r);
                    }
                }
                smartIds = ids;
                say(Object.keys(ids).length ? "Smart Shuffle on" : "Smart Shuffle: no recommendations found, shuffling");
                done(mixed);
            }
            for (var s = 0; s < seeds.length; s++) {
                request({ Radio: { seed_uri: seeds[s].uri } }, function (ok, d) {
                    if (ok && Array.isArray(d)) {
                        for (var m = 0; m < d.length; m++) {
                            var row = trackRow(d[m]);
                            if (row && !have[row.id]) {
                                have[row.id] = true;
                                recs.push(row);
                            }
                        }
                    }
                    pending -= 1;
                    if (pending === 0)
                        finish();
                });
            }
        }
        // play `list` next, keeping the current song playing at the same point
        function reloadKeepingSong(list) {
            if (!track) {
                playUris(list, 0, true);
                return;
            }
            var uris = [track.uri];
            for (var i = 0; i < list.length && uris.length < 1000; i++)
                if (list[i].id !== track.id)
                    uris.push(list[i].uri);
            var pos = Math.max(0, Math.round(position()));
            cmd({ StartUris: { uris: uris, offset_uri: track.uri, seek_ms: pos, paused: !playing } });
            if (deviceName !== "" && deviceName !== localName) {   // another device starts at 0
                seekBack.ms = pos;
                seekBack.restart();
            }
        }
        // start a page's list with the current shuffle mode
        function playList(list, startIndex) {
            if (!list || !list.length)
                return;
            if (smartOn) {
                smartBase = list;
                makeSmart(list, function (mixed) { playUris(mixed, 0, true); });
                return;
            }
            if (shuffle) {
                playUris(list, Math.floor(Math.random() * list.length));
                return;
            }
            playUris(list, startIndex || 0);
        }

        function cycleRepeat() {
            repeat = repeat === "off" ? "context" : (repeat === "context" ? "track" : "off");
            cmd("Repeat");
        }
        function seekTo(ms) {
            progressMs = ms;
            progressAt = Date.now();
            progressRate = 1;
            seekHoldUntil = Date.now() + 1500;
            cmd({ SeekTo: Math.round(ms) });
        }
        function setVolume(v) {
            volume = v;
            volumeHoldUntil = Date.now() + 2500;
            cmd({ Volume: { percent: v, is_offset: false } });
        }
        // while the slider is dragged: heard at once, at most one request per 60 ms
        property int pendingVol: -1
        function setVolumeLive(v) {
            volume = v;
            volumeHoldUntil = Date.now() + 2500;
            pendingVol = v;
            if (!volThrottle.running) {
                sendVolume();
                volThrottle.start();
            }
        }
        function sendVolume() {
            if (pendingVol < 0)
                return false;
            var v = pendingVol;
            pendingVol = -1;
            request({ Playback: { Volume: { percent: v, is_offset: false } } }, function () {});
            return true;
        }
        property int premute: 70
        function toggleMute() {
            if (volume > 0) {
                premute = volume;
                setVolume(0);
            } else {
                setVolume(premute > 0 ? premute : 50);
            }
        }

        function playContext(kind, id, offsetUri) {
            var ct = kind === "playlist" ? "Playlist" : (kind === "album" ? "Album" : "Artist");
            if (smartOn) {                      // a new context starts shuffled
                smartOn = false;
                shuffle = true;
            }
            playingList = [];
            var c = { StartContext: { context_type: ct, id_or_name: { Id: id }, shuffle: shuffle } };
            if (offsetUri)
                c.StartContext.offset_uri = offsetUri;
            cmd(c);
            say("Starting\u2026");
        }
        // play a list of rows starting at index; keeps the request under the engine's size limit
        function playUris(list, index, keepSmart) {
            if (!keepSmart) {
                if (smartOn) {
                    smartOn = false;
                    shuffle = true;
                    cmd({ SetShuffle: true });
                }
                playingList = list;
            }
            var start = Math.max(0, index - 200);
            var end = Math.min(list.length, start + 1200);
            var uris = [];
            for (var i = start; i < end; i++)
                uris.push(list[i].uri);
            cmd({ StartUris: { uris: uris, offset_uri: list[index] ? list[index].uri : null } });
            // show the new song at once; the engine's report confirms it shortly
            var row = list[index];
            if (row && row.id) {
                track = row;
                lastTrackId = row.id;
                playing = true;
                hasPlayback = true;
                progressMs = 0;
                progressAt = Date.now();
                progressRate = 1;
                seekHoldUntil = Date.now() + 1200;
                startHoldUntil = Date.now() + 4000;
                refreshQueue();
            }
            say("Starting\u2026");
        }
        function addToQueue(row) {
            request({ Queue: { uri: row.uri } }, function (ok, d, raw) {
                say(ok ? "Added \u201c" + row.name + "\u201d to the queue." : friendly(raw));
                if (ok)
                    refreshQueue();
            });
        }
        function isLiked(id) { return likedSet[id] === true; }
        function setLiked(row, save) {
            request({ SaveTrack: { id: row.id, save: save } }, function (ok, d, raw) {
                if (!ok) {
                    say(friendly(raw));
                    return;
                }
                var s = Object.assign({}, likedSet);
                if (save) {
                    s[row.id] = true;
                    var l = liked.slice();
                    l.unshift(row);
                    liked = l;
                } else {
                    delete s[row.id];
                    liked = liked.filter(function (r) { return r.id !== row.id; });
                }
                likedSet = s;
            });
        }

        function refreshQueue() {
            request({ Get: { Key: "Queue" } }, function (ok, q) {
                if (ok && q && q.queue)
                    queue = rows(q.queue.slice(0, 50));
            });
        }

        // ---- navigation -----------------------------------------------
        function go(p) {
            var h = history.slice(0, histPos + 1);
            h.push(p);
            if (h.length > 50)
                h.shift();
            history = h;
            histPos = h.length - 1;
            page = p;
            ui.tab = 1;
            if (["home", "liked", "albums", "artists", "top", "playlists"].indexOf(p.kind) >= 0)
                ui.lastPage = p.kind;
        }
        function back() {
            if (histPos > 0) {
                histPos -= 1;
                page = history[histPos];
            }
        }
        function forward() {
            if (histPos < history.length - 1) {
                histPos += 1;
                page = history[histPos];
            }
        }
        function openItem(card) {
            go({ kind: card.kind, id: card.id, title: card.name });
        }
    }

    Timer {
        id: pollTimer
        running: backend.engineState === "ready"
        repeat: true
        interval: store.playing ? 1000 : 3000
        triggeredOnStart: true
        onTriggered: store.pollPlayback()
    }
    Timer {
        id: volThrottle
        interval: 60
        onTriggered: if (store.sendVolume()) restart()
    }
    Timer {
        id: refreshSoon
        interval: 250
        onTriggered: store.pollPlayback()
    }
    Timer {
        id: refreshLater
        interval: 900
        onTriggered: store.pollPlayback()
    }
    Timer {                                     // second try for Home lists that failed
        id: retryLater
        property var kinds: []
        interval: 3000
        onTriggered: { var k = kinds; kinds = []; for (var i = 0; i < k.length; i++) store.ensure(k[i], true); }
    }
    Timer {                                     // another device: return to the song's position
        id: seekBack
        property real ms: 0
        interval: 1200
        onTriggered: store.cmd({ SeekTo: Math.round(ms) })
    }
    Timer {                                     // sleep timer
        interval: 5000
        repeat: true
        running: store.sleepAt > 0
        onTriggered: if (Date.now() >= store.sleepAt) store.sleepNow()
    }
    Timer {                                     // update check: soon after start, then every 6 h
        interval: 8000
        running: ui.autoUpdate
        repeat: true
        onTriggered: { interval = 6 * 3600 * 1000; store.checkUpdates(false); }
    }
    Timer {
        id: toastTimer
        interval: 3500
        onTriggered: store.toast = ""
    }

    // debug aid: `wmpotify-native --snapshot=/path/prefix` saves window images every 4 s
    Timer {
        id: snapTimer
        property string prefix: ""
        property int n: 0
        interval: 4000
        repeat: true
        onTriggered: {
            n += 1;
            var f = prefix + n + ".png";
            var ok = (ui.mini ? miniWin : win).contentItem.grabToImage(function (r) { console.log("snapshot", f, r.saveToFile(f)); });
            if (!ok)
                console.log("snapshot failed: window not exposed");
            if (n >= 12)
                stop();
        }
    }

    Component.onCompleted: {
        backend.setDiscord(ui.discord);
        var args = Qt.application.arguments;
        var tabArg = -1;
        for (var a = 0; a < args.length; a++) {
            if (args[a].indexOf("--theme=") === 0)
                win.themeOverride = args[a].substring(8);
            if (args[a].indexOf("--user=") === 0)
                win.userOverride = args[a].substring(7);
            if (args[a] === "--mini")
                ui.mini = true;
            if (args[a].indexOf("--mini=") === 0) {      // --mini=WxH (testing)
                var wh = args[a].substring(7).split("x");
                miniResize.w = parseInt(wh[0]);
                miniResize.h = parseInt(wh[1]);
                ui.mini = true;
                miniResize.start();                     // resize once the window is up
            }
            if (args[a].indexOf("--tab=") === 0)
                tabArg = parseInt(args[a].substring(6));
            if (args[a].indexOf("--snapshot=") === 0) {
                snapTimer.prefix = args[a].substring(11);
                snapTimer.start();
            }
        }
        var titles = { home: "Home", liked: "Liked Songs", albums: "Albums", artists: "Artists", top: "Top Tracks", playlists: "Playlists" };
        var keepTab = tabArg >= 0 ? tabArg : 1;
        store.go({ kind: "home", title: "Home" });
        for (var o = 0; o < args.length; o++)          // --open=kind:id (testing)
            if (args[o].indexOf("--open=") === 0) {
                var kv = args[o].substring(7).split(":");
                store.go({ kind: kv[0], id: kv[1], title: "" });
            }
        ui.tab = keepTab;
        backend.startEngine();
    }

    // ------------------------------------------------------------------
    // Layout (WMPotify Aero): top bar, main view + right pane, glass player bar
    // ------------------------------------------------------------------
    Item {
        anchors.fill: parent
        focus: true
        Keys.onSpacePressed: store.playPause()

        TopBar {
            id: topBar
            anchors.left: parent.left
            anchors.right: parent.right
        }

        Item {
            id: mainArea
            anchors.top: topBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: playerBar.top

            Pages {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: side.visible ? side.left : parent.right
                visible: ui.tab === 1
            }
            NowPlayingStage {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: side.visible ? side.left : parent.right
                visible: ui.tab !== 1
                lyrics: ui.tab === 2
            }
            SidePane {
                id: side
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 282
                visible: ui.listPane && win.width > 860
            }
            // dark outline where the client area meets the glass
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.wmpFrameLine }
        }

        // Aero glass behind the player bar, like the window frame: KWin blurs
        // the desktop under it, a light smoke tint, a soft sheen on the upper
        // half, a bright edge on top and a dark one at the window bottom.
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: playerBar.height
            Rectangle { anchors.fill: parent; color: Theme.glassTint }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                height: parent.height * 0.48
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.10 : 0.22) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.03 : 0.06) }
                }
            }
            Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.18 : 0.55) }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(0, 0, 0, 0.35) }
        }
        PlayerBar {
            id: playerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
        }

        // toast message
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: playerBar.top
            anchors.bottomMargin: 12
            visible: store.toast !== ""
            width: toastText.implicitWidth + 28
            height: 26
            radius: 3
            border.color: Theme.tipEdge
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.tip0 }
                GradientStop { position: 1; color: Theme.tip1 }
            }
            Text { id: toastText; anchors.centerIn: parent; text: store.toast; font.family: Theme.font; font.pixelSize: 12; color: Theme.tipText }
        }

        // clipboard helper (QML has no clipboard API of its own)
        TextEdit { id: clip; visible: false }

        // "New playlist" name prompt (from a song's Add to playlist menu)
        MouseArea {
            anchors.fill: parent
            visible: newPl.visible
            z: 59
            onClicked: newPl.visible = false
        }
        Rectangle {
            id: newPl
            property var row: null
            function open(r) { row = r; nameField.text = ""; visible = true; nameField.forceActiveFocus(); }
            function create() {
                if (nameField.text.trim() === "")
                    return;
                store.createPlaylist(nameField.text.trim(), row);
                visible = false;
            }
            visible: false
            z: 60
            anchors.centerIn: parent
            width: 320
            height: 132
            radius: 4
            color: Theme.menu
            border.color: Theme.menuEdge
            Column {
                x: 16; y: 14
                width: parent.width - 32
                spacing: 10
                Text { text: "New playlist"; font.family: Theme.font; font.pixelSize: 14; font.bold: true; color: Theme.text }
                TextField {
                    id: nameField
                    width: parent.width
                    height: 28
                    placeholderText: "Playlist name"
                    color: Theme.wmpText
                    font.family: Theme.font
                    font.pixelSize: 13
                    selectByMouse: true
                    background: Rectangle { color: Theme.wmpSearchInner; border.color: nameField.activeFocus ? Theme.wmpHilight : Theme.wmpHeaderLine }
                    onAccepted: newPl.create()
                    Keys.onEscapePressed: newPl.visible = false
                }
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    CardButton { text: "Cancel"; onClicked: newPl.visible = false }
                    CardButton { primary: true; text: "Create"; onClicked: newPl.create() }
                }
            }
        }

        // update available / installing / failed
        Rectangle {
            id: updateCard
            visible: store.updateState !== ""
            z: 40
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.bottom: playerBar.top
            anchors.bottomMargin: 12
            width: 300
            height: ucol.implicitHeight + 24
            radius: 4
            color: Theme.menu
            border.color: Theme.menuEdge
            Column {
                id: ucol
                x: 12
                y: 12
                width: parent.width - 24
                spacing: 8
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.text
                    text: store.updateState === "installing" ? "Updating to " + store.update.version + "\u2026"
                        : store.updateState === "failed" ? "The update didn't work"
                        : store.update ? "wmpotify-native " + store.update.version + " is available" : ""
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.font
                    font.pixelSize: 12
                    color: Theme.textDim
                    text: store.updateState === "installing" ? "wmpotify-native restarts by itself when it's done."
                        : store.updateState === "failed" ? store.updateError
                        : "Music stops for a moment while it updates."
                }
                Row {
                    spacing: 8
                    visible: store.updateState !== "installing"
                    CardButton { primary: true; text: store.updateState === "failed" ? "Try again" : "Update now"; onClicked: store.installUpdate() }
                    CardButton { text: "What's new"; onClicked: Qt.openUrlExternally(store.update.page) }
                    CardButton { text: "Later"; onClicked: store.updateState = "" }
                }
            }
        }

        // Spotify Connect: pick the device that plays (opened from the player bar)
        MouseArea {
            anchors.fill: parent
            visible: devicesMenu.visible
            z: 49
            onClicked: devicesMenu.visible = false
        }
        Rectangle {
            id: devicesMenu
            visible: false
            z: 50
            x: parent.width - width - 8
            y: playerBar.y - height + 6
            width: 270
            height: devCol.implicitHeight + 6
            color: Theme.menu
            border.color: Theme.menuEdge
            function open() {
                store.loadDevices();
                visible = true;
            }
            Column {
                id: devCol
                anchors.fill: parent
                anchors.margins: 3
                Text {
                    x: 8
                    height: 26
                    verticalAlignment: Text.AlignVCenter
                    text: "Connect to a device"
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.bold: true
                    color: Theme.text
                }
                Repeater {
                    model: store.devices
                    MenuItemLite {
                        required property var modelData
                        mark: modelData.is_active ? "radio" : ""
                        text: modelData.name + "   \u00b7 " + ({ computer: "Computer", smartphone: "Phone", speaker: "Speaker", tablet: "Tablet", tv: "TV", castvideo: "Cast", castaudio: "Cast", game_console: "Console", automobile: "Car" }[String(modelData._type).toLowerCase()] || "Device")
                        onClicked: { store.connectDevice(modelData); devicesMenu.visible = false; }
                    }
                }
                Text {
                    x: 8
                    width: parent.width - 16
                    visible: store.devices.length <= 1
                    topPadding: 4
                    bottomPadding: 6
                    wrapMode: Text.WordWrap
                    text: store.devicesLoading ? "Looking for devices\u2026" : "To see more devices, open Spotify on your phone or another computer on the same account."
                    font.family: Theme.font
                    font.pixelSize: 11
                    color: Theme.textDim
                }
            }
        }

        // options menu under the user button
        MouseArea {
            anchors.fill: parent
            visible: optionsMenu.visible
            z: 49
            onClicked: optionsMenu.visible = false
        }
        Rectangle {
            id: optionsMenu
            visible: false
            z: 50
            x: parent.width - width - 8
            y: topBar.height - 2
            width: 250
            height: optCol.implicitHeight + 6
            color: Theme.menu
            border.color: Theme.menuEdge
            Column {
                id: optCol
                anchors.fill: parent
                anchors.margins: 3
                MenuItemLite { text: "Settings\u2026"; onClicked: { store.go({ kind: "settings" }); optionsMenu.visible = false; } }
                MenuItemLite { mark: ui.themeMode === "system" ? "radio" : ""; text: "Theme: follow system"; onClicked: { ui.themeMode = "system"; optionsMenu.visible = false; } }
                MenuItemLite { mark: ui.themeMode === "light" ? "radio" : ""; text: "Theme: Aero light"; onClicked: { ui.themeMode = "light"; optionsMenu.visible = false; } }
                MenuItemLite { mark: ui.themeMode === "dark" ? "radio" : ""; text: "Theme: Aero dark"; onClicked: { ui.themeMode = "dark"; optionsMenu.visible = false; } }
                Rectangle { width: parent.width; height: 1; color: Theme.divider }
                MenuItemLite { mark: ui.listPane ? "check" : ""; text: "Show list pane"; onClicked: { ui.listPane = !ui.listPane; optionsMenu.visible = false; } }
                MenuItemLite { text: "Switch to mini player"; onClicked: { ui.mini = true; optionsMenu.visible = false; } }
                MenuItemLite { mark: ui.discord ? "check" : ""; text: "Show on Discord"; onClicked: { ui.discord = !ui.discord; backend.setDiscord(ui.discord); optionsMenu.visible = false; } }
                Rectangle { width: parent.width; height: 1; color: Theme.divider }
                MenuItemLite { text: "Refresh library"; onClicked: { store.albums = []; store.artists = []; store.top = []; store.loadLibrary(); store.ensure(store.page.kind); optionsMenu.visible = false; } }
                MenuItemLite { text: "Restart player engine"; onClicked: { backend.restartEngine(); optionsMenu.visible = false; } }
                MenuItemLite { text: "Sign out"; onClicked: { backend.signOut(); optionsMenu.visible = false; } }
                MenuItemLite { text: "Stop music and quit"; onClicked: { backend.stopEngine(); Qt.quit(); } }
            }
        }

        SignInView {
            anchors.fill: parent
            visible: ["signin", "authenticating", "error", "stopped"].indexOf(backend.engineState) >= 0
            z: 100
        }
    }

    Timer {
        id: miniResize
        property int w: 0
        property int h: 0
        interval: 1200
        onTriggered: { miniWin.width = w; miniWin.height = h; }
    }

    MiniPlayer {
        id: miniWin
        visible: ui.mini
        onRestore: ui.mini = false
    }
}
