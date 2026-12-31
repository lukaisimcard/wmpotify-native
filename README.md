<div align="center">

<img src="assets/png/wmpotify-native-128.png" width="112" alt="wmpotify-native icon">

# wmpotify-native

**A native Spotify client for Linux and Windows, written in Rust, that looks like Windows Media Player 11 / 12.**

It started life as [WMPotify](https://github.com/Ingan121/WMPotify), a theme for
[Spicetify](https://spicetify.app/) by **Ingan121**. wmpotify-native rebuilds that theme
as its own lightweight app: no Electron, no web view, no Spotify desktop client.

[![License: MIT](https://img.shields.io/badge/license-MIT-2b7a78.svg)](LICENSE)
![Rust](https://img.shields.io/badge/Rust-2024-b7410e?logo=rust&logoColor=white)
![Qt 6](https://img.shields.io/badge/Qt-6-41cd52?logo=qt&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-KDE%20Plasma-1d6fa5?logo=linux&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078d4?logo=windows&logoColor=white)
![Spotify Premium](https://img.shields.io/badge/needs-Spotify%20Premium-1db954)

</div>

---

<p align="center">
  <img src="docs/screenshots/album-light.png" width="49%" alt="Album page, light theme">
  <img src="docs/screenshots/album-dark.png" width="49%" alt="Album page, dark theme">
</p>
<p align="center">
  <img src="docs/screenshots/now-playing.png" width="62%" alt="Now Playing with the visualizer">
  <img src="docs/screenshots/mini-player.png" width="34%" alt="Mini player, square layout">
</p>

## From theme to native app

[WMPotify](https://github.com/Ingan121/WMPotify) restyles the official Spotify desktop
app (via Spicetify) so it looks like the classic Windows Media Player. It's a great
theme, but it still runs on top of Spotify's Chromium-based client.

wmpotify-native takes the same design and re-creates it from scratch as a **native
application**:

- **Rust** for the app logic and the playback engine
- **Qt 6 / QML** for the interface, drawn on the GPU
- **librespot** (through a modified [spotify_player](https://github.com/aome510/spotify-player))
  for streaming, Spotify Connect and media keys

The layout, sizes, colours and behaviour were rebuilt from WMPotify's stylesheets, and
the real WMPotify skin bitmaps are used for the buttons, tabs and transport capsule.

## Lightweight

Measured on the author's laptop with a large library loaded and music playing:

| | Memory | CPU while playing |
|---|---|---|
| App (UI) | ~280 MB | ~2.5 % |
| Engine (playback) | ~90 MB | ~1.5 % |

Binaries are about 4 MB (app) and 31 MB (engine). Playback controls talk to the local
player directly, so play, pause, skip and seek react instantly and don't spend Spotify
Web API requests.

## Features

- **WMPotify Aero layout**: tab bar, the glass transport capsule, right-hand queue pane
- **Light theme** and a glossy **black-and-white dark theme**
- **See-through glass** player bar (KWin blur on KDE Plasma, Aero blur / Acrylic on Windows)
- **Home, Search, Library** (playlists, albums, artists, Liked Songs, Top Tracks)
- **Playlist, album and artist pages** with a blurred cover banner, cover thumbnails,
  in-list search and adjustable row size / spacing (*View* menu or `Ctrl` + scroll)
- **Now Playing** with a spectrum visualizer or large album art
- **Synced lyrics** that follow the song, scale with the window, and seek when clicked
  (Spotify's lyrics, with [LRCLIB](https://lrclib.net/) as a fallback)
- **Mini player** that changes layout with its shape: a strip, a square card with big
  cover art, or a compact bar
- **Media keys and desktop widgets** through MPRIS, with instant updates
- **Discord status**: "Listening to" with cover art, title, artist and a progress bar
  (turn it off under *Options → Show on Discord*)
- **Settings** for the app and for Spotify playback (audio quality, normalization,
  autoplay, disk cache, Spotify Connect name)
- **Spotify Connect**: switch playback between this computer, your phone and other devices
- **Shuffle and Smart Shuffle**: Smart Shuffle mixes a recommended song in after every three of yours
- **Your library**: save albums, follow artists and playlists, add songs to your playlists or a new one,
  remove songs from your own playlists, song radio, recently played on Home
- **Sleep timer**: stop after 15 to 60 minutes or at the end of the song
- **Closes cleanly**: closing the window stops playback and the engine; nothing stays in the background
- **Your colors**: accent, background and window frame colors with presets (Settings > Colors),
  including a solid frame for systems without glass
- **Updates itself**: checks GitHub for new versions and installs them after a checksum check
- Opens straight to Home, with no splash screen

## Sign in and Discord

<p align="center">
  <img src="docs/screenshots/sign-in.png" width="70%" alt="Sign-in screen">
</p>

On first start you sign in once with your Spotify Premium account. Your browser opens
Spotify's own sign-in page, so your password never reaches wmpotify-native.

While a song plays, your Discord profile shows **Listening to wmpotify** with the cover
art, title, artist and a live progress bar. It clears when you pause, needs no setup
(just have the Discord app open), and can be turned off under *Options → Show on
Discord*. Discord's desktop, Flatpak, Snap and Vesktop installs are supported.

<p align="center">
  <img src="docs/screenshots/discord.png" width="420" alt="Discord status: Listening to wmpotify">
</p>

## Requirements

**All platforms:** a **Spotify Premium** account (needed for streaming through librespot).

**Windows:** Windows 10 or 11, 64-bit. Everything else is included in the download.

**Linux:**

- x86_64. Made for **KDE Plasma 6** (glass blur uses KWin); other desktops work
  without the blur.
- The prebuilt release needs glibc 2.39 or newer (Arch / CachyOS, Fedora 40+,
  Ubuntu 24.04+). On older systems, build from source.
- Qt 6 (base, declarative, svg), KDE Frameworks 6 KWindowSystem, OpenSSL 3,
  PulseAudio or PipeWire, `curl` and `tar`
- Optional: the *Segoe UI* font for the most authentic look

On Arch / CachyOS:

```bash
sudo pacman -S qt6-base qt6-declarative qt6-svg kwindowsystem curl tar
```

## Install

### Windows

1. Download `wmpotify-native-<version>-windows-x64.zip` from [Releases](../../releases).
2. Unzip it to a folder you own, for example `%LOCALAPPDATA%\Programs\wmpotify-native`
   or your Documents folder. (Not *Program Files*: the built-in updater can't write
   there.)
3. Open `wmpotify-native.exe` and sign in to Spotify in the browser window that opens.
   The first start downloads the WMPotify skin (about 2 MB).

Windows may warn that the app is from an unknown publisher, because it isn't
code-signed. Click *More info → Run anyway*. Settings live in
`%APPDATA%\wmpotify-native`, sign-in and caches in `%LOCALAPPDATA%\wmpotify-native`.

### Linux

1. Download `wmpotify-native-<version>-x86_64-linux.tar.gz` from
   [Releases](../../releases) and unpack it.
2. Run the installer (installs to `~/.local`, no root needed):

   ```bash
   ./install.sh
   ```

3. Open **wmpotify-native** from your app menu and sign in to Spotify in the browser
   window that opens.

### From source (Linux)

You need a Rust toolchain (1.85 or newer) and the Qt 6 / KF6 development packages.

```bash
git clone https://github.com/lukaisimcard/wmpotify-native.git
cd wmpotify-native
(cd engine && cargo build --release --locked --no-default-features \
    --features daemon,pulseaudio-backend,media-control)
(cd app && cargo build --release --locked)
./install.sh
```

To uninstall: `./install.sh --remove` (your settings and sign-in are kept).

## The skin images

WMPotify's skin images are derived from Windows Media Player and are **not** covered by
WMPotify's open-source licence, so they are **not included** here. On first start (or
when `install.sh` runs) wmpotify-native downloads them from the
[WMPotify repository](https://github.com/Ingan121/WMPotify) into your own data folder,
and makes the black-and-white copy for the dark theme locally.

To fetch them again by hand:

```bash
wmpotify-native --fetch-skin
```

## Usage

| | |
|---|---|
| `Space` | Play / pause |
| `Ctrl` + scroll | Row size in song lists |
| Double-click a song | Play it |
| Right-click a song | Queue, like, song radio, add to playlist, go to album / artist, copy link |
| Click a lyric line | Jump to it |

```text
wmpotify-native               open the player
wmpotify-native --quit        stop the playback engine (closing the window also does)
wmpotify-native --fetch-skin  download the WMPotify skin and exit
```

Settings are in `~/.config/wmpotify-native`. Sign-in, caches and the skin are in
`~/.local/share/wmpotify-native` (set `WMPOTIFY_NATIVE_DATA` to use another folder).

## Project layout

```text
app/       the client: Rust + CXX-Qt, QML interface in app/qml
engine/    playback engine: modified spotify_player 0.25.1 (librespot), runs as a daemon
assets/    icon
packaging/ Linux desktop entry, Windows icon resource
install.sh per-user Linux installer
.github/   Windows build (GitHub Actions)
```

The Windows version is built by GitHub Actions (`.github/workflows/windows.yml`) with
Qt 6 for MSVC; see that file to build it yourself.

The app talks to the engine over a local UDP socket. Changes made to spotify_player are
marked with `wmpotify-native:` comments.

## Credits

wmpotify-native would not exist without these projects:

- **[WMPotify](https://github.com/Ingan121/WMPotify)** by **Ingan121**: the original
  Spicetify theme, its design and its skin images. This project is a native re-creation
  of it.
- **[spotify_player](https://github.com/aome510/spotify-player)** by **Thang Pham
  (aome510)**: the playback engine this app's engine is built from.
- **[librespot](https://github.com/librespot-org/librespot)**: Spotify streaming and
  Spotify Connect.
- **[souvlaki](https://github.com/Sinono3/souvlaki)** by **Sinono3**: media keys and
  MPRIS.
- **[ncspot](https://github.com/hrkfdn/ncspot)**: its public Spotify client ID is used
  for sign-in, as in spotify_player.
- **[CXX-Qt](https://github.com/KDAB/cxx-qt)** by **KDAB**, **[Qt](https://www.qt.io/)**
  and **[KDE Frameworks](https://develop.kde.org/products/frameworks/)**.
- **[LRCLIB](https://lrclib.net/)** for open synced lyrics.
- **Microsoft** for the original Windows Media Player look.

Full licence details are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Disclaimer

wmpotify-native is an independent fan project. It is not affiliated with, endorsed by or
connected to Spotify AB, Microsoft Corporation or the WMPotify project. Spotify is a
trademark of Spotify AB; Windows and Windows Media Player are trademarks of Microsoft
Corporation. The app icon is a fan-made Frutiger Aero redesign of the Spotify logo. Use it with your own Spotify Premium account and in line with Spotify's
terms of use.

## Licence

[MIT](LICENSE) © lukaisimcard. The engine (`engine/`) and the bundled souvlaki copy keep
their own MIT licences. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
