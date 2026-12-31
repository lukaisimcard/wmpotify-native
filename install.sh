#!/usr/bin/env bash
# Installs wmpotify-native for the current user (no root needed).
#
#   ./install.sh            install from a release folder or a source build
#   ./install.sh --remove   uninstall (keeps your settings and sign-in)
#
# Paths can be changed with PREFIX (default ~/.local).
set -euo pipefail

PREFIX="${PREFIX:-$HOME/.local}"
BIN="$PREFIX/bin"
APPS="$PREFIX/share/applications"
ICONS="$PREFIX/share/icons/hicolor"
here="$(cd "$(dirname "$0")" && pwd)"

if [[ "${1:-}" == "--remove" ]]; then
    "$BIN/wmpotify-native" --quit 2>/dev/null || true
    rm -f "$BIN/wmpotify-native" "$BIN/wmpotify-native-engine" "$APPS/wmpotify-native.desktop"
    find "$ICONS" -name 'wmpotify-native.*' -delete 2>/dev/null || true
    echo "Removed. Settings stay in ~/.config/wmpotify-native, data in ~/.local/share/wmpotify-native."
    exit 0
fi

# release folder layout: bin/ next to this script; source layout: cargo target dirs
find_bin() {
    for p in "$here/bin/$1" "$here/$2"; do
        [[ -x "$p" ]] && { echo "$p"; return; }
    done
    echo "Could not find $1. Build it first (see README) or use a release download." >&2
    exit 1
}
app="$(find_bin wmpotify-native app/target/release/wmpotify-native)"
engine="$(find_bin wmpotify-native-engine engine/target/release/spotify_player)"

install -Dm755 "$app" "$BIN/wmpotify-native"
install -Dm755 "$engine" "$BIN/wmpotify-native-engine"
install -Dm644 "$here/packaging/wmpotify-native.desktop" "$APPS/wmpotify-native.desktop"
install -Dm644 "$here/assets/wmpotify-native.svg" "$ICONS/scalable/apps/wmpotify-native.svg"
for s in 16 22 24 32 48 64 128 256; do
    png="$here/assets/png/wmpotify-native-$s.png"
    [[ -f "$png" ]] && install -Dm644 "$png" "$ICONS/${s}x${s}/apps/wmpotify-native.png"
done

command -v update-desktop-database >/dev/null && update-desktop-database -q "$APPS" || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$ICONS" 2>/dev/null || true
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true

echo "Downloading the WMPotify skin (about 2 MB, from github.com/Ingan121/WMPotify)..."
"$BIN/wmpotify-native" --fetch-skin

echo
echo "Installed. Start \"wmpotify-native\" from your app menu."
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Note: $BIN is not on your PATH." ;; esac
