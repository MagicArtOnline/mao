#!/usr/bin/env bash
# Bakes one character of the character lab into a file the game loads (game/body/presets/NAME.scn). See README.md.
#
#   tools/body-preset/bake.sh [NAME] [WHO] [LAB_REF]
#
# WHO is a preset number of the lab's People.cs with changes ("10+top_length:30"). LAB_REF is the git ref that holds labs/character.
# Works in a throwaway copy; needs xvfb-run, dotnet and godot-mono (or GODOT_MONO), as tools/screenshot does.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
NAME="${1:-traveller}"
WHO="${2:-$(cat "$HERE/traveller.txt")}"
REF="${3:-origin/dev/character-lab}"
G="${GODOT_MONO:-godot-mono}"
COPY="$(mktemp -d)"
trap 'rm -rf "$COPY"' EXIT
git -C "$ROOT" archive "$REF" labs/character | tar x -C "$COPY"
LAB="$COPY/labs/character"
cp "$HERE/Bake.cs" "$LAB/view/Bake.cs"
printf '%s\n' '[gd_scene load_steps=2 format=3]' '[ext_resource type="Script" path="res://view/Bake.cs" id="1"]' '[node name="bake" type="Node3D"]' 'script = ExtResource("1")' > "$LAB/bake.tscn"
# the file the game's additions include, at the path it has in the game
mkdir -p "$LAB/look/station/shaders"
cp "$ROOT/game/look/station/shaders/sky_light.gdshaderinc" "$LAB/look/station/shaders/"
dotnet build "$LAB/MAO.CharacterLab.csproj" -v q >"$COPY/build.log" 2>&1 || { cat "$COPY/build.log" >&2; exit 1; }
export XDG_DATA_HOME="$COPY/user"
mkdir -p "$XDG_DATA_HOME"
"$G" --headless --path "$LAB" --import >/dev/null 2>&1
FROM="labs/character at $(git -C "$ROOT" rev-parse --short "$REF")"
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a "$G" --path "$LAB" --rendering-driver opengl3 res://bake.tscn -- "out=$ROOT/game/body/presets/$NAME.scn" "who=$WHO" "from=$FROM" >"$COPY/bake.log" 2>&1 \
  || { cat "$COPY/bake.log" >&2; exit 1; }
grep '^BAKED ' "$COPY/bake.log"
# a shader that does not compile is drawn as nothing at all, so it must not pass quietly
if grep -A2 -E 'SHADER ERROR|SCRIPT ERROR' "$COPY/bake.log" >&2; then exit 1; fi
ls -l "$ROOT/game/body/presets/$NAME.scn"
