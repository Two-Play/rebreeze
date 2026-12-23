#!/bin/bash
# Builds and runs the tests of ReBreeze.Ui in the toolbox (see settings.sh).
# The test uses its own configuration and no D-Bus, the real desktop is not
# touched. Builds like the apps (tools/build.sh: one build folder per
# checkout; REBREEZE_JOBS limits the compilers running at once).
set -eu
cd "$(dirname "$(readlink -f "$0")")/../../.."
TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir common-tests)
rebreeze_build apps/common/tests "$BUILD"
toolbox run -c "$TOOLBOX" "$BUILD/glasstest"
