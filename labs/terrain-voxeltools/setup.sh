#!/bin/sh
# Downloads the official Voxel Tools GDExtension release and verifies its SHA-256.
# The hash was recorded on 2026-12-27 from the GitHub release asset digest
# (the project itself publishes no separate checksum file). Nothing is executed
# from the archive; it is only unzipped into ./addons/.
set -eu
cd "$(dirname "$0")"
TAG=v1.7x
SHA=600737572a5e25541ba6f503e842a3717ba19afafa5474510a6ceff995a1d2d8
[ -d addons/zylann.voxel ] && { echo "already installed"; exit 0; }
tmp=$(mktemp -d)
gh release download "$TAG" -R Zylann/godot_voxel -p GodotVoxelExtension.zip -D "$tmp"
echo "$SHA  $tmp/GodotVoxelExtension.zip" | sha256sum -c -
unzip -q "$tmp/GodotVoxelExtension.zip" -d .
rm -rf "$tmp"
echo "installed addons/zylann.voxel ($TAG)"
