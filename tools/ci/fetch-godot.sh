#!/usr/bin/env bash
# Download the pinned Godot .NET editor (Linux x86_64), verify its SHA-512 and unpack it.
#
#   tools/ci/fetch-godot.sh            # prints the path of the Godot binary on the last line
#
# Version and hash come from scripts/godot-pin.sh (the same pin the Windows export uses). The download is
# https only; the archive is hashed BEFORE it is unzipped, and nothing from it runs except the verified
# editor binary. In GitHub Actions it also exports GODOT_MONO and GODOT (the .NET build runs GDScript too,
# so one binary serves tools/terrain/compare.py and labs/terrain-voxeltools/run_tests.sh).
# Cache directory: MAO_BUILD_CACHE (default ~/.cache/mao-build), shared with scripts/build-windows.sh.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/godot-pin.sh"
CACHE="${MAO_BUILD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mao-build}"

for tool in curl unzip sha512sum; do
  command -v "$tool" >/dev/null || { echo "missing tool: $tool" >&2; exit 1; }
done

f="$CACHE/dl/$EDITOR_ZIP"
mkdir -p "$CACHE/dl"
if [[ ! -f "$f" ]] || ! echo "$EDITOR_SHA512  $f" | sha512sum -c --status; then
  echo "downloading $EDITOR_ZIP" >&2
  curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --retry 3 -o "$f.part" "$BASE_URL/$EDITOR_ZIP"
  mv "$f.part" "$f"
fi
echo "$EDITOR_SHA512  $f" | sha512sum -c --status || { echo "SHA-512 mismatch for $EDITOR_ZIP; refusing to continue" >&2; rm -f "$f"; exit 1; }
echo "verified $EDITOR_ZIP" >&2

dir="$CACHE/godot-$GODOT_VERSION"
if [[ ! -f "$dir/.ok" ]]; then
  rm -rf "$dir"; mkdir -p "$dir"
  unzip -q "$f" -d "$dir"
  touch "$dir/.ok"
fi
bin="$(find "$dir" -type f -name 'Godot_v*_mono_linux.x86_64' | head -n1)"
[[ -n "$bin" ]] || { echo "Godot binary not found in $dir" >&2; exit 1; }
chmod +x "$bin"
if [[ -n "${GITHUB_ENV:-}" ]]; then
  { echo "GODOT_MONO=$bin"; echo "GODOT=$bin"; } >> "$GITHUB_ENV"
fi
echo "$bin"
