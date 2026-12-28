#!/usr/bin/env bash
# Runs the whole benchmark for real on a software Vulkan driver, at a tiny size and with short segments.
# It proves the code path and the results file. Its timings mean nothing.
#   GODOT=/path/to/godot labs/render-bench/render-check.sh OUTPUT_DIR
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${1:?output folder}"; mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
XDG_DATA_HOME="$(mktemp -d)"; export XDG_DATA_HOME
trap 'rm -rf "$XDG_DATA_HOME"' EXIT
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
rm -f "$OUT"/mao-bench-*.json "$OUT"/mao-bench-*.txt
timeout "${LIMIT:-1500}" xvfb-run -a -s "-screen 0 640x360x24" "${GODOT:-godot}" --path "$HERE" \
  --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --resolution 320x180 \
  -- --run --quick --measure="${MEASURE:-1.5}" --settle=0.3 --res="${RES:-320x180}" --out="$OUT" --expect=vulkan
"${GODOT:-godot}" --headless --path "$HERE" -- --validate="$(ls "$OUT"/mao-bench-*.json | tail -n1)"
