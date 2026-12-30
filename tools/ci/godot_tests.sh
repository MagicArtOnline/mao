#!/usr/bin/env bash
# Run the twenty-two headless game tests and fail on anything that is not exactly the expected result.
#
#   tools/ci/godot_tests.sh                   # addon optional
#   tools/ci/godot_tests.sh --require-addon   # fail if the git-ignored Voxel Tools addon is absent
#
# Needs: the game built once (`dotnet build game/MAO.WorldLab.csproj`, Debug: Godot loads that assembly),
# and GODOT_MONO or godot-mono on PATH. Every test gets a throwaway XDG_DATA_HOME, so no save is touched.
#
# A suite passes only when it exits 0, prints no FAIL line, prints no "SCRIPT ERROR", and its final line
# is exactly "RESULT N/N checks passed" with the N below. test_terrain_backends.gd runs 152 checks with
# the addon and 85 without, test_sky_light.gd 41 and 27; the difference is announced as SKIPPED, never hidden behind a green run.
# EXPECTED holds the numbers: change them here together with CLAUDE.md when a suite gains checks.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 2

require_addon=0
[[ "${1:-}" == "--require-addon" ]] && require_addon=1
G="${GODOT_MONO:-godot-mono}"
command -v "$G" >/dev/null 2>&1 || [[ -x "$G" ]] || { echo "godot binary not found: $G (set GODOT_MONO)" >&2; exit 2; }

EXPECTED_WORLD=24 EXPECTED_MOVEMENT=45 EXPECTED_BRIDGE=61 EXPECTED_PERSIST=49 EXPECTED_WORKBENCH=115 EXPECTED_LOOKS=70 EXPECTED_HUD=27 EXPECTED_FX=89 EXPECTED_INSPECT=32 EXPECTED_FOCUS=46 EXPECTED_VIEW=82 EXPECTED_MOTION=178 EXPECTED_TRAVELLER=69 EXPECTED_GROUND=23 EXPECTED_OBJECTS=171 EXPECTED_LAND=39 EXPECTED_SHELL=70 EXPECTED_SCREENS=45 EXPECTED_CULTIVATION=72 EXPECTED_SOUND=55 EXPECTED_ITEMS=95
EXPECTED_SKY_NO_ADDON=27 EXPECTED_SKY_ADDON=41
EXPECTED_TERRAIN_NO_ADDON=85 EXPECTED_TERRAIN_ADDON=152

if [[ -d game/addons/zylann.voxel ]]; then
  mode="addon present"; terrain=$EXPECTED_TERRAIN_ADDON; sky=$EXPECTED_SKY_ADDON; skipped=0
else
  mode="addon missing"; terrain=$EXPECTED_TERRAIN_NO_ADDON; sky=$EXPECTED_SKY_NO_ADDON
  skipped=$((EXPECTED_TERRAIN_ADDON - EXPECTED_TERRAIN_NO_ADDON + EXPECTED_SKY_ADDON - EXPECTED_SKY_NO_ADDON))
fi
echo "voxel-tools: $mode"
if [[ $skipped -gt 0 ]]; then
  echo "SKIPPED $skipped checks of test_terrain_backends and test_sky_light (addon missing: voxeltools and hybrid backends not run)"
  if [[ $require_addon -eq 1 ]]; then echo "FAILED: --require-addon given but game/addons/zylann.voxel is absent" >&2; exit 1; fi
fi

failed=0
run() { # name expected_count
  local name=$1 want=$2 out rc=0 last
  out=$(XDG_DATA_HOME="$(mktemp -d)" timeout 300 "$G" --headless --path game --script "res://tests/$name.gd" 2>&1) || rc=$?
  last=$(printf '%s\n' "$out" | grep -E '^RESULT ' | tail -n 1)
  if [[ $rc -ne 0 || "$last" != "RESULT $want/$want checks passed" ]] \
     || printf '%s\n' "$out" | grep -qE '^(FAIL|SCRIPT ERROR)|ERROR: .*FAIL'; then
    echo "FAILED: $name (exit $rc, expected 'RESULT $want/$want checks passed', got '${last:-no RESULT line}')"
    printf '%s\n' "$out" | grep -E '^(FAIL|SCRIPT ERROR)|ERROR:' | head -n 8
    failed=$((failed + 1))
  else
    echo "ok: $name  $last"
  fi
}
run test_world "$EXPECTED_WORLD"
run test_movement "$EXPECTED_MOVEMENT"
run test_graph_bridge "$EXPECTED_BRIDGE"
run test_graph_persist "$EXPECTED_PERSIST"
run test_spell_workbench "$EXPECTED_WORKBENCH"
run test_looks "$EXPECTED_LOOKS"
run test_smooth_ground "$EXPECTED_GROUND"
run test_hud "$EXPECTED_HUD"
run test_fx "$EXPECTED_FX"
run test_inspect "$EXPECTED_INSPECT"
run test_focus "$EXPECTED_FOCUS"
run test_view "$EXPECTED_VIEW"
run test_motion "$EXPECTED_MOTION"
run test_traveller "$EXPECTED_TRAVELLER"
run test_sky_light "$sky"
run test_lab_objects "$EXPECTED_OBJECTS"
run test_open_land "$EXPECTED_LAND"
run test_cultivation "$EXPECTED_CULTIVATION"
run test_shell "$EXPECTED_SHELL"
run test_sound "$EXPECTED_SOUND"
run test_screens "$EXPECTED_SCREENS"
run test_items "$EXPECTED_ITEMS"
run test_terrain_backends "$terrain"

if [[ $failed -ne 0 ]]; then echo "godot_tests: $failed suite(s) FAILED"; exit 1; fi
echo "godot_tests: all suites passed ($mode, $skipped checks skipped)"
