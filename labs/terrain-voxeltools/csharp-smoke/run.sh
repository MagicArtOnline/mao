#!/bin/sh
# Builds and runs the C# smoke test in a throwaway copy (so no .csproj/.godot lands in the repo
# and the GDScript prototype project stays free of a .NET assembly).
# Usage: ./run.sh   (needs ../setup.sh done, godot-mono on PATH, DOTNET_ROOT set if dotnet is not global)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
cp -r "$here"/Smoke.cs "$here"/Smoke.tscn "$here"/VoxelCsSmoke.csproj "$here"/project.godot "$tmp"/
cp -r "$here/../game" "$here/../addons" "$tmp"/
cd "$tmp"
DOTNET_CLI_TELEMETRY_OPTOUT=1 dotnet build >/dev/null
XDG_DATA_HOME="$(mktemp -d)" timeout 120 godot-mono --headless --path . --import >/dev/null 2>&1 || true
XDG_DATA_HOME="$(mktemp -d)" timeout 120 godot-mono --headless --path . 
