#!/usr/bin/env bash
# Leave the game in every way there is and fail when the engine finds something that was not given back ("leaked at exit", "still in use at
# exit"). What is left over depends on the moment the sound thread is in, so every way is tried several times (TRIES, default 2).
# Needs the game built once, like tools/ci/godot_tests.sh, and GODOT_MONO or godot-mono on PATH.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
G="${GODOT_MONO:-godot-mono}"
command -v "$G" >/dev/null 2>&1 || [[ -x "$G" ]] || { echo "godot binary not found: $G (set GODOT_MONO)" >&2; exit 2; }
XDG_DATA_HOME="$(mktemp -d)"
export XDG_DATA_HOME
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
runs=0 bad=0
look() { # name, arguments...
  local name="$1" out code=0; shift
  runs=$((runs + 1))
  out="$(timeout 120 "$G" --headless --path game "$@" 2>&1)" || code=$?
  if [[ $code -ne 0 ]] || grep -qE 'leaked at exit|still in use at exit|SCRIPT ERROR' <<<"$out" || { [[ $name != stopped ]] && ! grep -q "LEAVING $name" <<<"$out"; }; then
    bad=$((bad + 1)); echo "NOT CLEAN: $name (exit code $code)"; tail -n 5 <<<"$out"
  fi
}
for ((i = 0; i < ${TRIES:-2}; i++)); do
  look stopped --quit-after 400
  for way in title menu window loading deed cut; do look "$way" --script res://tests/leaving.gd -- "$way"; done
done
echo "RESULT $((runs - bad))/$runs checks passed"
[[ $bad -eq 0 ]]
