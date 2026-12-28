# Shared by the app scripts (./settings.sh, ./files.sh, …; sourced, not run):
# where an app is built and how.
#
# The main checkout builds into ~/.cache/rebreeze/<app>-build. A git
# worktree (.claude/worktrees/<name>, git worktree add …) builds into
# ~/.cache/rebreeze/worktrees/<name>/<app>-build, so two folders never share
# one build folder. A build folder that was set up for another source folder
# (the checkout moved, an old build) is set up again instead of failing, and
# when something fails the script says what instead of quitting silently.
#
# Two builds per app: the normal one (<app>-build), the only one that is
# run and installed, and the test build (<app>-test-build, cmake
# -DREBREEZE_TEST_HOOKS=ON) for "<app>.sh test" and apps/<app>/tests/run.sh.
# Only the test build honours the test switches (REBREEZE_<APP>_TEST, …, see
# apps/common/src/testhooks.h); installing refuses it.
#
# The shared library (apps/common, ReBreezeUi) has one build per checkout,
# ui-build, without test switches: an app that asks for it
# (find_package(ReBreezeUi)) gets it built first and finds it there through
# CMAKE_PREFIX_PATH. Nothing is installed to build or test. Installing an
# app installs the library first; it is removed with the last app that
# used it (rebreeze_uninstalled).
#
# Needs TOOLBOX and PREFIX set by the script.

# the build folder of an app: rebreeze_build_dir settings
rebreeze_build_dir() {
    local base="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze" gitdir common
    if gitdir=$(git rev-parse --absolute-git-dir 2>/dev/null) &&
       common=$(cd "$(git rev-parse --git-common-dir)" && pwd -P) &&
       [ "$(cd "$gitdir" && pwd -P)" != "$common" ]; then
        base="$base/worktrees/$(basename "$(git rev-parse --show-toplevel)")"
    fi
    echo "$base/$1-build"
}

# the test build folder of an app (with the test switches): rebreeze_test_build_dir settings
rebreeze_test_build_dir() {
    local normal
    normal=$(rebreeze_build_dir "$1")
    echo "$(dirname "$normal")/$1-test-build"
}

# whether a build folder was set up with the test switches: rebreeze_has_test_hooks "$BUILD"
rebreeze_has_test_hooks() {
    local line
    [ -f "$1/CMakeCache.txt" ] || return 1
    while IFS= read -r line; do
        [ "$line" = "REBREEZE_TEST_HOOKS:BOOL=ON" ] && return 0
    done <"$1/CMakeCache.txt"
    return 1
}

# set up (when needed) and build in the toolbox: rebreeze_build apps/settings "$BUILD"
# – always without the test switches; more cmake arguments may follow
rebreeze_build() {
    rebreeze_configure_and_build "$1" "$2" -DREBREEZE_TEST_HOOKS=OFF "${@:3}"
}

# the same with the test switches, for the tests only:
# rebreeze_test_build apps/settings "$(rebreeze_test_build_dir settings)"
rebreeze_test_build() {
    rebreeze_configure_and_build "$1" "$2" -DREBREEZE_TEST_HOOKS=ON "${@:3}"
}

# the build folder of the shared library (apps/common)
rebreeze_ui_dir() {
    rebreeze_build_dir ui
}

# builds the shared library (when something changed): rebreeze_ui_build
rebreeze_ui_build() {
    rebreeze_cmake_build apps/common "$(rebreeze_ui_dir)"
}

rebreeze_configure_and_build() {
    local ui=()
    # an app that uses the shared library: build that first, from its own folder
    if grep -q '^find_package(ReBreezeUi' "$1/CMakeLists.txt" 2>/dev/null; then
        rebreeze_ui_build
        ui=(-DCMAKE_PREFIX_PATH="$(rebreeze_ui_dir)")
    fi
    rebreeze_cmake_build "$1" "$2" "${ui[@]}" "${@:3}"
}

# rebreeze_cmake_build <source folder> <build folder> [cmake arguments]
rebreeze_cmake_build() {
    local src build=$2 fresh=() was
    src="$(pwd -P)/$1"
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$build")"
    if [ -f "$build/CMakeCache.txt" ]; then
        was=$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$build/CMakeCache.txt")
        if [ -n "$was" ] && [ "$was" != "$src" ]; then
            echo "• $build was set up for $was – setting it up again for this folder" >&2
            fresh=(--fresh)
        fi
    fi
    if ! toolbox run -c "$TOOLBOX" cmake "${fresh[@]}" -S "$src" -B "$build" -G Ninja \
            -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$PREFIX" "${@:3}" >"$build.log" 2>&1; then
        echo "Setting up the build of $1 failed (all of it in $build.log):" >&2
        { grep -m1 -A12 "CMake Error" "$build.log" || tail -20 "$build.log"; } >&2
        exit 1
    fi
    # REBREEZE_JOBS limits the compilers running at once (each needs about
    # 0.5 GB); unset: as many as Ninja likes
    if ! toolbox run -c "$TOOLBOX" cmake --build "$build" ${REBREEZE_JOBS:+--parallel "$REBREEZE_JOBS"}; then
        echo "Building $1 failed – the errors are above." >&2
        exit 1
    fi
}

# installing only copies files into $PREFIX: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none:
# rebreeze_install "$BUILD". Never a test build: its programs would obey
# the test switches (load any QML file, use another helper, …).
#
# An app that uses the shared library gets the library installed first,
# from the build folder the app was built against, and is noted as its
# user ($PREFIX/share/rebreeze-ui/users/<app>, <app> from the name of the
# build folder) so that rebreeze_uninstalled knows when the last one goes.
rebreeze_install() {
    local uidir ui state
    if rebreeze_has_test_hooks "$1"; then
        echo "$1 is a test build (REBREEZE_TEST_HOOKS=ON) – it is never installed. Install from the normal build ($(basename "${1%-test-build}")-build)." >&2
        exit 1
    fi
    uidir=$(sed -n 's/^ReBreezeUi_DIR:PATH=//p' "$1/CMakeCache.txt" 2>/dev/null)
    if [ -n "$uidir" ]; then
        state="$PREFIX/share/rebreeze-ui"
        ui=${uidir%/lib/cmake/ReBreezeUi}
        # found in a build folder (not already installed somewhere)
        if [ "$ui" != "$uidir" ] && [ -f "$ui/CMakeCache.txt" ]; then
            rebreeze_cmake_install "$ui"
            mkdir -p "$state"
            # what was installed, also by earlier versions: for the removal
            if [ -f "$ui/install_manifest.txt" ]; then
                # (no list yet on the first installation: the app scripts run
                # with "set -e" and pipefail, a failing cat would end them here)
                { [ ! -f "$state/files" ] || cat "$state/files"; cat "$ui/install_manifest.txt"; echo; } | grep . | sort -u >"$state/files.new"
                mv "$state/files.new" "$state/files"
            fi
        fi
        mkdir -p "$state/users"
        ui=$(basename "$1"); : >"$state/users/${ui%-build}"
    fi
    rebreeze_cmake_install "$1"
}

rebreeze_cmake_install() {
    if command -v cmake >/dev/null; then
        cmake --install "$1" >/dev/null
    else
        toolbox run -c "$TOOLBOX" cmake --install "$1" >/dev/null
    fi
}

# after an app was removed: rebreeze_uninstalled <app>. Removes the shared
# library when no installed app uses it any more: only the files its
# installation listed, only below $PREFIX, and the folders of its own that
# are empty then. Without a name: only looks whether a user is left.
rebreeze_uninstalled() {
    local state="$PREFIX/share/rebreeze-ui" f d
    [ -d "$state" ] || return 0
    [ -n "${1:-}" ] && rm -f "$state/users/$1"
    # another app still uses it
    [ -n "$(ls -A "$state/users" 2>/dev/null)" ] && return 0
    if [ -f "$state/files" ]; then
        while IFS= read -r f; do
            case "$f" in *..*) continue ;; "$PREFIX"/*) ;; *) continue ;; esac
            { [ -f "$f" ] || [ -L "$f" ]; } && rm -f "$f"
            d=$(dirname "$f")
            # its own folders (…/qml/ReBreeze/Ui, …/cmake/ReBreezeUi, …/include/ReBreezeUi)
            while case "$d" in "$PREFIX"/*ReBreeze*) true ;; *) false ;; esac; do
                rmdir "$d" 2>/dev/null || break
                d=$(dirname "$d")
            done
        done <"$state/files"
        echo "• shared library (ReBreezeUi) removed: no installed app uses it any more"
    fi
    rm -f "$state/files"
    rmdir "$state/users" "$state" 2>/dev/null || true
}
