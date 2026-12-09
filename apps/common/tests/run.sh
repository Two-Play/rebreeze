#!/bin/bash
# Builds and runs the tests of ReBreeze.Ui in the toolbox (see settings.sh).
# The test uses its own configuration and no D-Bus, the real desktop is not
# touched.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/common-tests"
toolbox run -c "${TOOLBOX:-rebreeze-dev}" bash -c "
    mkdir -p '$BUILD' &&
    cmake -S '$HERE' -B '$BUILD' -G Ninja >'$BUILD.log' 2>&1 &&
    cmake --build '$BUILD' >>'$BUILD.log' 2>&1 &&
    '$BUILD/glasstest'" || { grep -E "error|Error" "$BUILD.log" | head -20; exit 1; }
