#!/usr/bin/env bash
# Build and install the ReBreeze terminal (apps/terminal).
#
#   ./terminal.sh install     build in the toolbox, install to ~/.local
#   ./terminal.sh run         build and start it from the build folder
#   ./terminal.sh uninstall   remove it again
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/terminal-build"
DESKTOP=org.kde.rebreeze.terminal.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/terminal' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

case "${1:-}" in
    install)
        build
        cmake --install "$BUILD" >/dev/null
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze terminal installed: $PREFIX/bin/rebreeze-terminal"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-terminal" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-terminal" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-terminal.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        echo "• ReBreeze terminal removed"
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
