#!/bin/sh
# Usage: contract/run_backend.sh <voxeltools|hybrid|handmade> <trace-out.json> [godot-binary]
# Runs the shared scenario on one Godot-side backend. Needs ../setup.sh for voxeltools/hybrid.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
labs=$(cd "$here/../.." && pwd)
repo=$(cd "$labs/.." && pwd)
b=$1; out=$2; G=${3:-godot-std}
case "$b" in handmade) project="$labs/terrain-sandbox";; *) project="$here/..";; esac
if [ "$b" != handmade ] && [ ! -f "$project/.godot/extension_list.cfg" ]; then
  XDG_DATA_HOME="$(mktemp -d)" timeout 120 "$G" --headless --path "$project" --import >/dev/null 2>&1 || true
fi
XDG_DATA_HOME="$(mktemp -d)" timeout 300 "$G" --headless --path "$project" --script "$here/run_contract.gd" -- \
  "$here/backend_$b.gd" "$repo/contracts/terrain/terrain-contract.json" "$out"
