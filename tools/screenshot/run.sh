#!/usr/bin/env bash
# Render the lab's states to PNG under a virtual display and a software renderer. No network, no downloads.
#
#   tools/screenshot/run.sh [OUT_DIR]        # default OUT_DIR: tools/screenshot/out (git-ignored)
#   SHOT_ONLY=lab_idle,wb_empty tools/screenshot/run.sh
#   SHOT_SIZE=1920x1080 tools/screenshot/run.sh
#   SHOT_DRIVER=land tools/screenshot/run.sh              # the open land instead (land.gd says which places)
#   SHOT_RENDERER=forward_plus tools/screenshot/run.sh     # or compatibility (default)
#
# Fails when Godot ends up on another renderer than the one asked for (it falls back without an error of its own).
#
# Needs: xvfb-run, Mesa software GL (llvmpipe) or software Vulkan (lavapipe) for forward_plus, godot-mono (or GODOT_MONO), and the game built once in Debug
# (`dotnet build game/MAO.WorldLab.csproj`) and imported once (`godot-mono --headless --path game --import`).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-$ROOT/tools/screenshot/out}"
G="${GODOT_MONO:-godot-mono}"
command -v xvfb-run >/dev/null || { echo "xvfb-run not found (apt-get install xvfb)" >&2; exit 2; }
command -v "$G" >/dev/null 2>&1 || [[ -x "$G" ]] || { echo "godot binary not found: $G (set GODOT_MONO)" >&2; exit 2; }
SIZE="${SHOT_SIZE:-1280x720}"
RENDERER="${SHOT_RENDERER:-compatibility}"
case "$RENDERER" in
  compatibility) flags=(--rendering-driver opengl3) ;;
  forward_plus)
    # Lavapipe only, so the pictures do not depend on whatever GPU driver the machine has.
    icd="${SHOT_VULKAN_ICD:-$(find /usr/share/vulkan/icd.d -name 'lvp_icd*.json' 2>/dev/null | head -n 1)}"
    [[ -n "$icd" && -f "$icd" ]] || { echo "software Vulkan not found (apt-get install mesa-vulkan-drivers)" >&2; exit 2; }
    export VK_ICD_FILENAMES="$icd"
    flags=(--rendering-driver vulkan --rendering-method forward_plus) ;;
  *) echo "SHOT_RENDERER must be compatibility or forward_plus, not '$RENDERER'" >&2; exit 2 ;;
esac
mkdir -p "$OUT"
# With the software Vulkan the engine sometimes never ends after the last picture; SHOT_LIMIT (seconds) stops it, with exit code 124.
# A throwaway user dir keeps every save untouched; LIBGL_ALWAYS_SOFTWARE forces llvmpipe.
SHOT_OUT="$OUT" SHOT_SIZE="$SIZE" SHOT_RENDERER="$RENDERER" LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$(mktemp -d)" \
  xvfb-run -a -s "-screen 0 ${SIZE}x24" \
  timeout -k 5 "${SHOT_LIMIT:-900}" "$G" --path "$ROOT/game" "${flags[@]}" --fixed-fps 60 --resolution "$SIZE" -s "$ROOT/tools/screenshot/${SHOT_DRIVER:-driver}.gd"
