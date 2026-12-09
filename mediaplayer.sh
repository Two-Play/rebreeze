#!/usr/bin/env bash
# Build and install the ReBreeze media player (apps/mediaplayer).
#
#   ./mediaplayer.sh install     build in the toolbox, install to ~/.local
#                                (program, start menu entry for audio and
#                                video files, German translation)
#   ./mediaplayer.sh run [files] build and start it from the build folder
#   ./mediaplayer.sh uninstall   remove it again
#
# Built in the same toolbox as the settings app (see settings.sh). Playback
# needs the QtMultimedia QML module on the host (qt6-qtmultimedia).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/mediaplayer-build"
DESKTOP=org.kde.rebreeze.mediaplayer.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/mediaplayer' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() {
    if command -v cmake >/dev/null; then
        cmake --install "$BUILD" >/dev/null
    else
        toolbox run -c "$TOOLBOX" cmake --install "$BUILD" >/dev/null
    fi
}
check_multimedia() {
    if [ ! -d /usr/lib64/qt6/qml/QtMultimedia ] && [ ! -d /usr/lib/qt6/qml/QtMultimedia ]; then
        echo "Note: the QtMultimedia QML module is missing – install qt6-qtmultimedia to play media." >&2
    fi
}

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        check_multimedia
        echo "• ReBreeze media player installed: $PREFIX/bin/rebreeze-mediaplayer"
        echo "  To open audio and video files with it: right-click a file › Open with › Media Player › Always"
        ;;
    run)
        build
        check_multimedia
        exec "$BUILD/rebreeze-mediaplayer" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-mediaplayer" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-mediaplayer.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze media player removed (settings stay in ~/.config/rebreeze-mediaplayerrc)"
        ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
