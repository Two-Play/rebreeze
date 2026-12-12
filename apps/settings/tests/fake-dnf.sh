#!/bin/sh
# dnf for the test sessions (tests/run.sh puts it first in PATH): answers
# the history questions of the "Update" page with made-up transactions and
# refuses everything else, so no test reads or changes the real system.
#
# SPDX-License-Identifier: GPL-2.0-or-later
[ "$1" = "-q" ] && shift
case "$*" in
    "history list --json")
        cat <<'JSON'
[
 {"id": 3, "command_line": "PackageKit: update", "start_time": 1796890320, "end_time": 1796890381, "user_id": 1000, "status": "Ok", "releasever": "45", "altered_count": 6, "actions": ["Upgrade", "Replaced"]},
 {"id": 2, "command_line": "dnf install rebreeze-fake-viewer", "start_time": 1796755200, "end_time": 1796755209, "user_id": 1000, "status": "Ok", "releasever": "45", "altered_count": 1, "actions": ["Install"]},
 {"id": 1, "command_line": "dnf upgrade mesa-dri-drivers", "start_time": 1796452200, "end_time": 1796452204, "user_id": 1000, "status": "Error", "releasever": "45", "altered_count": 2, "actions": ["Upgrade"]}
]
JSON
        ;;
    "history info 3 --json")
        cat <<'JSON'
[{"id": 3, "start_time": 1796890320, "status": "Ok", "packages": [
  {"nevra": "kernel-core-0:6.99.1-100.fc45.x86_64", "action": "Upgrade", "reason": "Dependency", "repository": "updates"},
  {"nevra": "kernel-core-0:6.98.4-200.fc45.x86_64", "action": "Replaced", "reason": "Dependency", "repository": "@System"},
  {"nevra": "plasma-workspace-0:6.9.0-1.fc45.x86_64", "action": "Upgrade", "reason": "User", "repository": "updates"},
  {"nevra": "rebreeze-fake-docs-1:1.2-1.fc45.noarch", "action": "Upgrade", "reason": "User", "repository": "updates"}
]}]
JSON
        ;;
    "history info "*" --json") echo "[]" ;;
    *) echo "test session: dnf $* is blocked" >&2; exit 1 ;;
esac
