#!/usr/bin/env bash
# Checks that need no graphics card. Exit 0 = all passed.   GODOT=/path/to/godot labs/render-bench/selftest.sh
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_DATA_HOME="$(mktemp -d)"; export XDG_DATA_HOME
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
# A script that does not parse would leave Godot running without quitting, so the time limit is part of the check.
exec 3>&1
out="$(timeout "${LIMIT:-180}" "${GODOT:-godot}" --headless --path "$HERE" -- --selftest 2>&1 | tee /dev/fd/3)"
if grep -q 'SCRIPT ERROR\|SHADER ERROR' <<<"$out"; then echo "script or shader error" >&2; exit 1; fi
grep -q '^selftest: [0-9]* checks, 0 failed$' <<<"$out"
