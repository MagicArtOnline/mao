#!/bin/sh
# Everything that needs only dotnet + python (what CI runs), then the Godot-dependent parts if Godot exists.
#   tools/run_all.sh          CI subset
#   tools/run_all.sh --godot  also: parity --live --bridge, the game's headless tests, terrain backends live
set -eu
cd "$(dirname "$0")/.."
python3 scripts/checks/architecture.py
python3 scripts/checks/links.py
dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release | grep -E '^(RESULT|LEGACY|GRAPH|SCENARIOS)'
dotnet run --project core/MAO.Terrain.Checks/MAO.Terrain.Checks.csproj -c Release | tail -1
python3 tools/parity/run.py | tail -1
python3 tools/terrain/compare.py | tail -1
if [ "${1:-}" = "--godot" ]; then
  python3 tools/parity/run.py --live --bridge | tail -1
  dotnet build game/MAO.WorldLab.csproj -v q | tail -1
  for t in test_world test_graph_bridge test_graph_persist test_spell_workbench test_terrain_backends; do
    XDG_DATA_HOME="$(mktemp -d)" ${GODOT_MONO:-godot-mono} --headless --path game --script res://tests/$t.gd | tail -1
  done
  tools/terrain/run_all.sh
fi
