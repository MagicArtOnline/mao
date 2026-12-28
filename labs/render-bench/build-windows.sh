#!/usr/bin/env bash
# Build the Windows x64 zip of the render bench: labs/render-bench/dist/MAO-Render-Bench-<gitsha>-windows-x64.zip
# Uses the Godot editor and export templates pinned in scripts/godot-pin.sh (SHA-512 checked) and the same
# download cache as scripts/build-windows.sh. The project has no C#, so the .NET SDK is not needed.
# Needs: bash, curl, unzip, zip, sha512sum, sha256sum, git.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$ROOT/scripts/godot-pin.sh"
CACHE="${MAO_BUILD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mao-build}"
SHA="$(git -C "$ROOT" rev-parse --short=8 HEAD 2>/dev/null || echo nogit)"
[[ -z "$(git -C "$ROOT" status --porcelain -- "$HERE" 2>/dev/null)" ]] || SHA="$SHA-dirty"
NAME="MAO-Render-Bench-${SHA}-windows-x64"
DIST="$HERE/dist"

for tool in curl unzip zip sha512sum sha256sum; do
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

# Own Godot user dirs: only the one template this export needs is unpacked, and the caller's profile is untouched.
export XDG_DATA_HOME="$CACHE/render-bench/data" XDG_CONFIG_HOME="$CACHE/render-bench/config"
EDITOR_DIR="$CACHE/render-bench/godot-$GODOT_VERSION"
TPL="$XDG_DATA_HOME/godot/export_templates/$GODOT_TEMPLATE_DIR"
rm -rf "$EDITOR_DIR" "$TPL"; mkdir -p "$EDITOR_DIR" "$TPL"
unzip -q "$CACHE/dl/$EDITOR_ZIP" -d "$EDITOR_DIR"
unzip -qj "$CACHE/dl/$TEMPLATES_TPZ" templates/version.txt templates/windows_release_x86_64.exe -d "$TPL"
[[ "$(cat "$TPL/version.txt")" == "$GODOT_TEMPLATE_DIR" ]] || { echo "template version mismatch" >&2; exit 1; }
GODOT="$(find "$EDITOR_DIR" -type f -name 'Godot_v*_mono_linux.x86_64' | head -n1)"
[[ -n "$GODOT" ]] || { echo "Godot binary not found" >&2; exit 1; }
chmod +x "$GODOT"

rm -rf "$DIST"; mkdir -p "$DIST/$NAME"
touch "$DIST/.gdignore"
LOG="$DIST/export.log"
timeout 600 "$GODOT" --headless --path "$HERE" --export-release "Windows Desktop" "$DIST/$NAME/MAO-Render-Bench.exe" 2>&1 | tee "$LOG"

# Godot exits 0 even when an export step failed, so check the result itself.
if grep -q 'SCRIPT ERROR\|SHADER ERROR' "$LOG"; then echo "export log has errors" >&2; exit 1; fi
[[ -s "$DIST/$NAME/MAO-Render-Bench.exe" && -s "$DIST/$NAME/MAO-Render-Bench.pck" ]] || { echo "export produced no exe/pck" >&2; exit 1; }
[[ "$(head -c2 "$DIST/$NAME/MAO-Render-Bench.exe")" == MZ ]] || { echo "not a Windows program" >&2; exit 1; }
# Windows line endings, whatever git checked out
for f in "$HERE"/launch/*; do sed 's/\r$//; s/$/\r/' "$f" > "$DIST/$NAME/$(basename "$f")"; done

( cd "$DIST" && zip -qr -X "$NAME.zip" "$NAME" && sha256sum "$NAME.zip" > "$NAME.zip.sha256" )
( cd "$DIST/$NAME" && command ls -l )
rm -f "$LOG"
( cd "$DIST" && command ls -l "$NAME.zip" && cat "$NAME.zip.sha256" )
