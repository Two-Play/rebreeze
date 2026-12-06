#!/usr/bin/env bash
# Build and install the ReBreeze file manager (apps/files).
#
#   ./files.sh install     build in the toolbox and install to ~/.local
#   ./files.sh run         build, install and start it
#   ./files.sh uninstall   remove it again
#
# Built in a toolbox (default: rebreeze-dev, change with TOOLBOX=name) that
# has the same Fedora release and package versions as this system; the
# result runs directly on the host. Setting up the toolbox once:
#   toolbox create -i registry.fedoraproject.org/fedora-toolbox:<release> rebreeze-dev
#   toolbox run -c rebreeze-dev sudo dnf -y upgrade
#   toolbox run -c rebreeze-dev sudo dnf -y install cmake ninja-build gcc-c++ \
#       extra-cmake-modules gettext qt6-qtbase-devel qt6-qtdeclarative-devel \
#       kf6-kconfig-devel kf6-kcoreaddons-devel kf6-ki18n-devel kf6-kio-devel \
#       kf6-solid-devel kf6-kservice-devel kf6-kfilemetadata-devel
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/files-build"

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of $0." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/files' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

case "${1:-}" in
    install)
        build
        # installing only copies files into ~/.local, no toolbox needed for that
        cmake --install "$BUILD" >/dev/null
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        echo "• ReBreeze Files installed: $PREFIX/bin/rebreeze-files"
        ;;
    run)
        build
        # installed too: the desktop portal only accepts the app with its
        # .desktop file (else "Could not register app ID")
        cmake --install "$BUILD" >/dev/null
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        exec "$PREFIX/bin/rebreeze-files" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-files" \
              "$PREFIX/share/applications/org.kde.rebreeze.files.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-files.mo"
        echo "• ReBreeze Files removed"
        ;;
    *) sed -n '2,6p' "$0"; exit 1 ;;
esac
