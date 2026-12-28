#!/bin/sh
# Downloads the official Voxel Tools GDExtension release (https only: curl, or gh when curl is missing)
# and verifies its SHA-256 BEFORE unzipping.
# The hash was recorded on 2026-12-27 from the GitHub release asset digest
# (the project itself publishes no separate checksum file). Nothing is executed
# from the archive; it is only unzipped into ./addons/.
#   setup.sh              install here (the lab and the contract backends)
#   setup.sh --game       also copy the addon into ../../game/addons/ (git-ignored) so the game can use it
# The game runs without the addon (it falls back to the hand-made backend); nothing requires this script.
set -eu
cd "$(dirname "$0")"
TAG=v1.7x
SHA=600737572a5e25541ba6f503e842a3717ba19afafa5474510a6ceff995a1d2d8
if [ -d addons/zylann.voxel ]; then
  echo "already installed"
else
  tmp=$(mktemp -d)
  if command -v curl >/dev/null 2>&1; then
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL --retry 3 \
      -o "$tmp/GodotVoxelExtension.zip" "https://github.com/Zylann/godot_voxel/releases/download/$TAG/GodotVoxelExtension.zip"
  else
    gh release download "$TAG" -R Zylann/godot_voxel -p GodotVoxelExtension.zip -D "$tmp"
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    echo "$SHA  $tmp/GodotVoxelExtension.zip" | sha256sum -c -
  else
    echo "$SHA  $tmp/GodotVoxelExtension.zip" | shasum -a 256 -c -
  fi
  unzip -q "$tmp/GodotVoxelExtension.zip" -d .
  rm -rf "$tmp"
  echo "installed addons/zylann.voxel ($TAG)"
fi
if [ "${1:-}" = "--game" ]; then
  mkdir -p ../../game/addons
  rm -rf ../../game/addons/zylann.voxel
  cp -R addons/zylann.voxel ../../game/addons/zylann.voxel
  echo "copied into game/addons/zylann.voxel"
fi
