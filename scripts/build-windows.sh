#!/usr/bin/env bash
# Build the Windows x64 export of game/ (the World Lab) and zip it.
#
#   scripts/build-windows.sh            # -> dist/MAO-Lab-<gitsha>-windows-x64.zip
#
# Downloads (https only) the pinned Godot .NET editor and its export templates from the official
# godotengine/godot-builds release, checks both against the SHA-512 values below and
# refuses to continue on a mismatch. Nothing from the downloads runs except the
# verified Godot editor binary (which then reads the templates as data).
# Needs: bash, curl, unzip, zip, sha512sum, git and the .NET SDK 10 on PATH
# (set DOTNET_ROOT if dotnet is a version-manager shim).
# Idempotent: downloads are cached (MAO_BUILD_CACHE, default ~/.cache/mao-build) and
# dist/ is rebuilt from scratch on every run.
set -euo pipefail

# Version, file names and SHA-512 values: scripts/godot-pin.sh
. "$(dirname "${BASH_SOURCE[0]}")/godot-pin.sh"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="${MAO_BUILD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mao-build}"
DIST="$ROOT/dist"
SHA="$(git -C "$ROOT" rev-parse --short=8 HEAD 2>/dev/null || echo nogit)"
NAME="MAO-Lab-${SHA}-windows-x64"

for tool in curl unzip zip sha512sum dotnet; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 1; }
done

fetch() { # file expected_sha512
  local f="$CACHE/dl/$1"
  mkdir -p "$CACHE/dl"
  if [[ ! -f "$f" ]] || ! echo "$2  $f" | sha512sum -c --status; then
    echo "downloading $1"
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --retry 3 -o "$f.part" "$BASE_URL/$1"
    mv "$f.part" "$f"
  fi
  echo "$2  $f" | sha512sum -c --status || { echo "SHA-512 mismatch for $1; refusing to continue" >&2; rm -f "$f"; exit 1; }
  echo "verified $1"
}
fetch "$EDITOR_ZIP" "$EDITOR_SHA512"
fetch "$TEMPLATES_TPZ" "$TEMPLATES_SHA512"

# Private Godot user dirs so nothing leaks into (or depends on) the caller's profile.
export XDG_DATA_HOME="$CACHE/xdg/data" XDG_CONFIG_HOME="$CACHE/xdg/config"
GODOT_DIR="$CACHE/godot-$GODOT_VERSION"
if [[ ! -x "$GODOT_DIR/.ok" ]]; then
  rm -rf "$GODOT_DIR"; mkdir -p "$GODOT_DIR"
  unzip -q "$CACHE/dl/$EDITOR_ZIP" -d "$GODOT_DIR"
  touch "$GODOT_DIR/.ok"; chmod +x "$GODOT_DIR/.ok"
fi
GODOT="$(find "$GODOT_DIR" -type f -name 'Godot_v*_mono_linux.x86_64' | head -n1)"
[[ -n "$GODOT" ]] || { echo "Godot binary not found in $GODOT_DIR" >&2; exit 1; }
chmod +x "$GODOT"

TPL="$XDG_DATA_HOME/godot/export_templates/$GODOT_TEMPLATE_DIR"
if [[ ! -f "$TPL/windows_release_x86_64.exe" ]]; then
  rm -rf "$TPL" "$CACHE/tpl"; mkdir -p "$TPL" "$CACHE/tpl"
  unzip -q "$CACHE/dl/$TEMPLATES_TPZ" -d "$CACHE/tpl"
  cp -r "$CACHE/tpl/templates/." "$TPL/"
  [[ "$(cat "$TPL/version.txt")" == "$GODOT_TEMPLATE_DIR" ]] || { echo "template version mismatch" >&2; exit 1; }
fi

echo "dotnet $(dotnet --version); building game/"
dotnet build "$ROOT/game/MAO.WorldLab.csproj" --configuration Release --nologo -v q

rm -rf "$DIST"; mkdir -p "$DIST/$NAME"
"$GODOT" --headless --path "$ROOT/game" --export-release "Windows Desktop" "$DIST/$NAME/MAO-Lab.exe"

# Godot exits 0 even when an export step failed, so check the result itself.
[[ -s "$DIST/$NAME/MAO-Lab.exe" && -s "$DIST/$NAME/MAO-Lab.pck" ]] || { echo "export produced no exe/pck" >&2; exit 1; }
for dll in MAO.Core.dll MAO.WorldLab.dll; do
  compgen -G "$DIST/$NAME/data_*/$dll" >/dev/null || { echo "export is missing $dll" >&2; exit 1; }
done
cp "$ROOT/game/PLAY.md" "$DIST/$NAME/PLAY.md"

( cd "$DIST" && zip -qr -X "$NAME.zip" "$NAME" )
rm -rf "${DIST:?}/$NAME"
( cd "$DIST" && sha256sum "$NAME.zip" > "$NAME.zip.sha256" )
ls -l "$DIST"
