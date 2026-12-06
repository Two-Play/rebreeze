#!/usr/bin/env bash
# Build and install the ReBreeze store (apps/store).
#
#   ./store.sh install     build in the toolbox and install to ~/.local
#   ./store.sh run         build and start it from the build folder
#   ./store.sh uninstall   remove it again
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/store-build"

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/store' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

case "${1:-}" in
    install)
        build
        # installing only copies files into ~/.local, no toolbox needed for that
        cmake --install "$BUILD" >/dev/null
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        echo "• ReBreeze store installed: $PREFIX/bin/rebreeze-store"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-store" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-store" \
              "$PREFIX/share/applications/org.kde.rebreeze.store.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-store.mo"
        echo "• ReBreeze store removed"
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
