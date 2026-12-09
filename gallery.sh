#!/usr/bin/env bash
# Build and start the ReBreeze UI Gallery (apps/gallery): every building
# block of ReBreeze.Ui and ReBreeze.Style, live and with its code.
#
#   ./gallery.sh run         build in the toolbox and start it from the build folder
#   ./gallery.sh install     build, install to ~/.local (start menu: "UI Gallery")
#   ./gallery.sh uninstall   remove it again
#   ./gallery.sh test        run its tests in a throw-away session
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/gallery-build"
DESKTOP=org.kde.rebreeze.gallery.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/gallery' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

case "${1:-}" in
    run)
        build
        exec "$BUILD/rebreeze-gallery" "${@:2}"
        ;;
    install)
        build
        if command -v cmake >/dev/null; then
            cmake --install "$BUILD" >/dev/null
        else
            toolbox run -c "$TOOLBOX" cmake --install "$BUILD" >/dev/null
        fi
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze UI Gallery installed: $PREFIX/bin/rebreeze-gallery"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-gallery" "$PREFIX/share/applications/$DESKTOP"
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze UI Gallery removed"
        ;;
    test)
        build
        exec apps/gallery/tests/run.sh "$BUILD/rebreeze-gallery" "${@:2}"
        ;;
    *)
        sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
