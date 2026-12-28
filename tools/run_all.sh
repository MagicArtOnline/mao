#!/usr/bin/env bash
# Thin wrapper: the real runner is tools/run_all.py (works on Windows, macOS and Linux).
#   tools/run_all.sh          CI subset
#   tools/run_all.sh --godot  also the Godot-dependent parts
cd "$(dirname "$0")/.." || exit 1
if command -v python3 >/dev/null 2>&1; then exec python3 tools/run_all.py "$@"; fi
exec python tools/run_all.py "$@"   # Git Bash on Windows
