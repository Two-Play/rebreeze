#!/usr/bin/env bash
# Build and install the ReBreeze store (apps/store).
#
#   ./store.sh install     build in the toolbox and install to ~/.local
#   ./store.sh run         build and start it from the build folder
#   ./store.sh uninstall   remove it again
#
# install also sets up the update watcher in the tray (rebreeze-store
# --notifier): started with every session from ~/.config/autostart, and
# right away so it need not wait for the next login.
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/org.kde.rebreeze.store.notifier.desktop"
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
        mkdir -p "$(dirname "$AUTOSTART")"
        cp "$BUILD/org.kde.rebreeze.store.notifier.desktop" "$AUTOSTART"
        # the new watcher instead of a running old one
        pkill -x -f "$PREFIX/bin/rebreeze-store --notifier" 2>/dev/null || true
        if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
            setsid -f "$PREFIX/bin/rebreeze-store" --notifier >/dev/null 2>&1 </dev/null || true
        fi
        echo "• ReBreeze store installed: $PREFIX/bin/rebreeze-store (with the update watcher in the tray)"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-store" "${@:2}"
        ;;
    uninstall)
        pkill -x -f "$PREFIX/bin/rebreeze-store --notifier" 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-store" "$AUTOSTART" \
              "$PREFIX/share/applications/org.kde.rebreeze.store.desktop" \
              "$PREFIX/share/applications/org.kde.rebreeze.store.notifier.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-store.mo"
        echo "• ReBreeze store removed"
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
