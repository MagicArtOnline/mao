#!/usr/bin/env bash
# Voxel Tools helpers for the workflows (which may not mention labs/ themselves: architecture rule R4).
#   tools/ci/voxel-tools.sh install     fetch the pinned addon (https, SHA-256 verified before unzip) into labs and game
#   tools/ci/voxel-tools.sh lab-tests   run the addon's own 20-check suite with $GODOT_MONO
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 2
case "${1:-}" in
  install) exec labs/terrain-voxeltools/setup.sh --game ;;
  lab-tests) exec labs/terrain-voxeltools/run_tests.sh "${GODOT_MONO:?set GODOT_MONO}" ;;
  *) echo "usage: $0 install|lab-tests" >&2; exit 2 ;;
esac
