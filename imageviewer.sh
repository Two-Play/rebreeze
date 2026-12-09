#!/usr/bin/env bash
# Build and install the ReBreeze image viewer "Photos" (apps/imageviewer).
#
#   ./imageviewer.sh install     build in the toolbox, install to ~/.local
#                                (start menu entry, opens pictures)
#   ./imageviewer.sh run [file]  build and start it from the build folder
#   ./imageviewer.sh uninstall   remove it again
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/imageviewer-build"
DESKTOP=org.kde.rebreeze.imageviewer.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/imageviewer' -B '$BUILD' -G Ninja \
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

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze image viewer installed: $PREFIX/bin/rebreeze-imageviewer"
        echo "  To open pictures with it by default: right-click a picture › Open with › Photos › Always"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-imageviewer" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-imageviewer" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-imageviewer.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze image viewer removed"
        ;;
    *) sed -n '2,7p' "$0"; exit 1 ;;
esac
