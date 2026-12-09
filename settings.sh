#!/usr/bin/env bash
# Build and install the ReBreeze settings app (apps/settings).
#
#   ./settings.sh install     build in the toolbox and install to ~/.local
#   ./settings.sh run         build and start it from the build folder
#   ./settings.sh uninstall   remove it again
#
# Built in a toolbox (default: rebreeze-dev, change with TOOLBOX=name) that
# has the same Fedora release and package versions as this system; the
# result runs directly on the host. Setting up the toolbox once:
#   toolbox create -i registry.fedoraproject.org/fedora-toolbox:<release> rebreeze-dev
#   toolbox run -c rebreeze-dev sudo dnf -y upgrade
#   toolbox run -c rebreeze-dev sudo dnf -y install cmake ninja-build gcc-c++ \
#       extra-cmake-modules gettext qt6-qtbase-devel qt6-qtdeclarative-devel \
#       kf6-kcmutils-devel kf6-kconfig-devel kf6-kcoreaddons-devel kf6-ki18n-devel
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/settings-build"

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of $0." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/settings' -B '$BUILD' -G Ninja \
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
        echo "• ReBreeze settings installed: $PREFIX/bin/rebreeze-settings"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-settings" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-settings" \
              "$PREFIX/share/applications/org.kde.rebreeze.settings.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-settings.mo"
        echo "• ReBreeze settings removed"
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
