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

# set up (when needed) and build in the toolbox: rebreeze_build apps/settings "$BUILD"
rebreeze_build() {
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
            -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$PREFIX" >"$build.log" 2>&1; then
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
# rebreeze_install "$BUILD"
rebreeze_install() {
    if command -v cmake >/dev/null; then
        cmake --install "$1" >/dev/null
    else
        toolbox run -c "$TOOLBOX" cmake --install "$1" >/dev/null
    fi
}
