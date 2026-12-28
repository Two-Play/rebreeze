#!/usr/bin/env bash
# ReBreeze Setup – the installation assistant with a window (apps/installer).
#
#   ./setup.sh           build the assistant (first time only) and start it
#   ./setup.sh --dry-run start it, but only show what it would do
#   ./setup.sh test      run its tests in a throw-away session
#
# The assistant asks for the colours, accent, sounds, panel, taskbar, start
# menu and apps, finds out what this system already has, and then runs the
# scripts of this folder (install.sh, taskbar.sh, files.sh install …) for
# you, with a progress view and their output.
#
# Like the apps it is built in a toolbox (default: rebreeze-dev, change with
# TOOLBOX=name, see settings.sh). If there is none yet, setup.sh offers to
# set it up – a download of about 1 GB, once. Without one: ./install.sh.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
# one build folder per checkout (a worktree builds apart from the main folder)
BUILD=$(rebreeze_build_dir installer)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir installer)
PACKAGES="cmake ninja-build gcc-c++ extra-cmake-modules gettext
    qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qttools-devel
    kf6-kcmutils-devel kf6-kconfig-devel kf6-kcoreaddons-devel kf6-ki18n-devel
    kf6-kio-devel kf6-kservice-devel kf6-solid-devel kf6-kwindowsystem-devel
    kf6-kfilemetadata-devel kf6-kcolorscheme-devel kf6-kguiaddons-devel
    kf6-kstatusnotifieritem-devel kf6-kwidgetsaddons-devel zlib-ng-compat-devel
    kf6-kcalendarcore-devel kf6-kholidays-devel"

# yes/no: in the terminal when there is one, else as a KDE dialog
ask() {
    if [[ -t 0 ]]; then
        local answer
        read -r -p "$1 [y/N] " answer
        [[ "$answer" =~ ^[yYjJ]$ ]]
    elif command -v kdialog >/dev/null; then
        kdialog --title "ReBreeze Setup" --yesno "$1"
    else
        return 1
    fi
}
say() {
    if [[ -t 1 ]] || ! command -v kdialog >/dev/null; then
        echo "$1" >&2
    else
        kdialog --title "ReBreeze Setup" --sorry "$1"
    fi
}

make_toolbox() {
    if ! command -v toolbox >/dev/null || ! command -v podman >/dev/null; then
        say "The setup assistant is built in a toolbox, but toolbox or podman is missing.
Install the theme without it: ./install.sh (see README.md)."
        exit 1
    fi
    local release
    # the toolbox image and its packages (dnf) are Fedora's
    if [[ "$(. /etc/os-release && echo "${ID:-}")" != fedora ]]; then
        say "The toolbox of the setup assistant is made for Fedora (this system: $(. /etc/os-release && echo "${PRETTY_NAME:-unknown}")).
Install the theme without it: ./install.sh (see README.md)."
        exit 1
    fi
    release=$(. /etc/os-release && echo "${VERSION_ID:-}")
    ask "The setup assistant and the ReBreeze apps are built in a toolbox (\"$TOOLBOX\", Fedora $release).
Set it up now? This downloads about 1 GB once; your system itself is not changed." || {
        say "Without a toolbox: install the theme with ./install.sh (see README.md)."
        exit 1
    }
    toolbox create -y -i "registry.fedoraproject.org/fedora-toolbox:$release" "$TOOLBOX"
    toolbox run -c "$TOOLBOX" sudo dnf -y upgrade
    # shellcheck disable=SC2086  # one argument per package
    toolbox run -c "$TOOLBOX" sudo dnf -y install $PACKAGES
}

# build [folder ON|OFF]: the assistant itself never with the test switches
build() {
    local build=${1:-$BUILD} hooks=${2:-OFF} ui
    podman container exists "$TOOLBOX" 2>/dev/null || make_toolbox
    mkdir -p "$(dirname "$build")"
    echo "• Building the setup assistant …"
    # the shared library first (apps/common), into its own build folder;
    # the assistant finds it there, nothing is installed
    ui=$(rebreeze_ui_dir)
    ( rebreeze_ui_build ) >"$ui.build.log" 2>&1 || {
        say "The shared library could not be built – see $ui.log and $ui.build.log"
        exit 1
    }
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/installer' -B '$build' -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_PREFIX_PATH='$ui' -DREBREEZE_TEST_HOOKS=$hooks >'$build.log' 2>&1 &&
        cmake --build '$build' ${REBREEZE_JOBS:+--parallel $REBREEZE_JOBS} >>'$build.log' 2>&1" || {
        say "The setup assistant could not be built – see $build.log"
        exit 1
    }
}

case "${1:-}" in
    ""|--dry-run)
        build
        [[ "${1:-}" == --dry-run ]] && export REBREEZE_INSTALLER_DRYRUN=1
        REBREEZE_REPO="$PWD" TOOLBOX="$TOOLBOX" exec "$BUILD/rebreeze-installer"
        ;;
    test)
        build "$TEST_BUILD" ON
        exec apps/installer/tests/run.sh "$TEST_BUILD/rebreeze-installer" "${@:2}"
        ;;
    -h|--help) sed -n '2,15p' "$0" ;;
    *) sed -n '2,15p' "$0"; exit 1 ;;
esac
