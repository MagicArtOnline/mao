#!/bin/sh
# Everything runnable on this machine:
#   1. dotnet checks (MAO.Terrain + shared scenario)         needs .NET 10 SDK
#   2. contract: C# vs hand-made / Voxel Tools / hybrid      needs Godot 4.8 (GODOT, default godot-std) and
#      terrain-voxeltools/setup.sh (downloads the addon, SHA-256 verified)
#   3. terrain-voxeltools' own 20-check suite
# CI runs only: `dotnet run ...Checks` and `python3 tools/terrain/compare.py` (no Godot, no addon).
set -eu
cd "$(dirname "$0")/../.."
G=${GODOT:-godot-std}
dotnet run --project core/MAO.Terrain.Checks -c Release | tail -1
if command -v "$G" >/dev/null 2>&1 && [ -d labs/terrain-voxeltools/addons/zylann.voxel ]; then
  GODOT=$G python3 tools/terrain/compare.py --live
  labs/terrain-voxeltools/run_tests.sh "$G" 2>&1 | tail -1
else
  echo "Godot or the addon is missing: running the CI subset only (run labs/terrain-voxeltools/setup.sh for the rest)"
  python3 tools/terrain/compare.py
fi
