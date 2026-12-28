#!/usr/bin/env bash
# Render the lab's states to PNG under a virtual display and software OpenGL. No network, no downloads.
#
#   tools/screenshot/run.sh [OUT_DIR]        # default OUT_DIR: tools/screenshot/out (git-ignored)
#   SHOT_ONLY=lab_idle,wb_empty tools/screenshot/run.sh
#   SHOT_SIZE=1920x1080 tools/screenshot/run.sh
#
# Needs: xvfb-run, Mesa software GL (llvmpipe), godot-mono (or GODOT_MONO), and the game built once in Debug
# (`dotnet build game/MAO.WorldLab.csproj`) and imported once (`godot-mono --headless --path game --import`).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-$ROOT/tools/screenshot/out}"
G="${GODOT_MONO:-godot-mono}"
command -v xvfb-run >/dev/null || { echo "xvfb-run not found (apt-get install xvfb)" >&2; exit 2; }
command -v "$G" >/dev/null 2>&1 || [[ -x "$G" ]] || { echo "godot binary not found: $G (set GODOT_MONO)" >&2; exit 2; }
SIZE="${SHOT_SIZE:-1280x720}"
mkdir -p "$OUT"
# A throwaway user dir keeps every save untouched; LIBGL_ALWAYS_SOFTWARE forces llvmpipe.
SHOT_OUT="$OUT" SHOT_SIZE="$SIZE" LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$(mktemp -d)" \
  xvfb-run -a -s "-screen 0 ${SIZE}x24" \
  "$G" --path "$ROOT/game" --rendering-driver opengl3 --resolution "$SIZE" -s "$ROOT/tools/screenshot/driver.gd"
