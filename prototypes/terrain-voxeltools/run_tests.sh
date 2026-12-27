#!/bin/sh
# Usage: ./run_tests.sh [godot-binary]   (default: godot). Needs ./setup.sh first.
set -eu
cd "$(dirname "$0")"
G=${1:-godot}
[ -f .godot/extension_list.cfg ] || XDG_DATA_HOME="$(mktemp -d)" timeout 120 "$G" --headless --path . --import >/dev/null 2>&1 || true
XDG_DATA_HOME="$(mktemp -d)" timeout 120 "$G" --headless --path . --script res://tests/test_terrain_voxeltools.gd
