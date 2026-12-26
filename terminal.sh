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
. tools/build.sh
BUILD=$(rebreeze_build_dir terminal)
DESKTOP=org.kde.rebreeze.terminal.desktop

build() { rebreeze_build apps/terminal "$BUILD"; }

case "${1:-}" in
    install)
        build
        rebreeze_install "$BUILD"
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
        # the shared library goes with the last app that used it
        rebreeze_uninstalled terminal
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
