#!/usr/bin/env bash
# Build and install the ReBreeze text editor (apps/editor).
#
#   ./editor.sh install     build in the toolbox, install to ~/.local
#   ./editor.sh run         build and start it from the build folder
#   ./editor.sh uninstall   remove it again
#   ./editor.sh test        build and run its tests in a throw-away session
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/editor-build"
DESKTOP=org.kde.rebreeze.editor.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/editor' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

case "${1:-}" in
    install)
        build
        cmake --install "$BUILD" >/dev/null
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze editor installed: $PREFIX/bin/rebreeze-editor"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-editor" "${@:2}"
        ;;
    test)
        build
        exec apps/editor/tests/run.sh "$BUILD/rebreeze-editor" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-editor" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-editor.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        echo "• ReBreeze editor removed"
        ;;
    *) sed -n '2,7p' "$0"; exit 1 ;;
esac
