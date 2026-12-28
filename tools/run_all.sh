#!/usr/bin/env bash
# Everything that needs only dotnet + python (what CI runs), then the Godot-dependent parts if Godot exists.
#   tools/run_all.sh          CI subset
#   tools/run_all.sh --godot  also: parity --live --bridge, the game's headless tests, terrain backends live
# Every suite runs even if an earlier one fails; the exit status is non-zero when any suite fails (a pipe to
# grep/tail would otherwise hide the exit code of the check behind the exit code of the filter).
set -uo pipefail
cd "$(dirname "$0")/.."
PY=python3
command -v python3 >/dev/null 2>&1 || PY=python   # Git Bash on Windows

failed=0
# step NAME FILTER CMD...   FILTER is "last" (print the last line) or an extended regex (print matching lines).
step() {
  local name=$1 filter=$2 out rc=0
  shift 2
  out=$("$@" 2>&1) || rc=$?
  if [ "$filter" = last ]; then printf '%s\n' "$out" | tail -n 1; else printf '%s\n' "$out" | grep -E "$filter" || true; fi
  if [ "$rc" -ne 0 ]; then
    echo "FAILED: $name (exit $rc)"
    printf '%s\n' "$out" | grep -E '^(FAIL|Unhandled|.*error )' | head -n 8 || true
    failed=$((failed + 1))
  fi
}

step architecture last "$PY" scripts/checks/architecture.py
step architecture-selftest last "$PY" scripts/checks/architecture.py --selftest
step links last "$PY" scripts/checks/links.py
step core-checks '^(RESULT|LEGACY|GRAPH|SCENARIOS)' dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release
step terrain-checks last dotnet run --project core/MAO.Terrain.Checks/MAO.Terrain.Checks.csproj -c Release
step source-ledger-checks last dotnet run --project core/MAO.SourceLedger.Checks/MAO.SourceLedger.Checks.csproj -c Release -- contracts/source-queue/source-queue.json
step source-queue-fixtures last "$PY" tools/source-queue/check_fixtures.py
step parity last "$PY" tools/parity/run.py
step terrain-contract last "$PY" tools/terrain/compare.py
if [ "${1:-}" = "--godot" ]; then
  step parity-live last "$PY" tools/parity/run.py --live --bridge
  step game-build last dotnet build game/MAO.WorldLab.csproj -v q
  for t in test_world test_graph_bridge test_graph_persist test_spell_workbench test_terrain_backends; do
    step "$t" last env XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script "res://tests/$t.gd"
  done
  step terrain-backends last tools/terrain/run_all.sh
fi

if [ "$failed" -ne 0 ]; then
  echo "run_all: $failed suite(s) FAILED"
  exit 1
fi
echo "run_all: all suites passed"
