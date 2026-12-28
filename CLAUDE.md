# CLAUDE.md

@AGENTS.md

## Toolchain on the dev box (WSL2, Ubuntu 24.04)

- `dotnet` 10.0.405 and `godot` 4.8 (standard) via mise. **Godot 4.8 .NET** is unzipped from the official
  release into `~/.local/share/godot-mono-4.8/`; use the wrappers **`godot-std`** (GDScript) and
  **`godot-mono`** (.NET) from `~/.local/bin`.
- **Always run Godot tests with a temp user dir**, so no save is touched:
  `XDG_DATA_HOME="$(mktemp -d)" godot-std --headless --path <project> --script res://tests/<file>.gd`.
  With that variable set the mise shims (`godot`, `dotnet`) break ("not a valid shim"); the wrappers use
  absolute paths and set `DOTNET_ROOT` themselves. Outside Godot, if `dotnet` complains:
  `export DOTNET_ROOT=~/.local/share/mise/dotnet-root`.
- No GPU or display: everything is `--headless`. Do not claim anything visual or performance-related from it.

## Commands

```sh
# C#: 24 original checks, legacy-Cast golden (4480 rows), validator, runtime, repeat/memory, spell editor model, persistence of a running spell, 30 graph scenarios
dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release
# parity (needs only dotnet + python); add --live / --bridge when Godot is available
python3 tools/parity/run.py
# game (Godot .NET project at game/, references core/ directly)
dotnet build game/MAO.WorldLab.csproj
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_world.gd
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_bridge.gd
# F5/F9 with a running spell (lab save version 2, workbench resume, refusals change nothing)
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_persist.gd
# the spell workbench (Tab in the lab): editor model via its bridge, the view tree driven by signals, lab wiring
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_spell_workbench.gd
# the lab on the Terrain port: backend choice, fallback, rules, saves; each Voxel Tools backend runs only if the addon is installed
labs/terrain-voxeltools/setup.sh --game     # once; git-ignored addon, SHA-256 verified; the game works without it
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_terrain_backends.gd
# terrain: C# checks + contract against golden; with the addon, all three Godot backends live
tools/terrain/run_all.sh        # run labs/terrain-voxeltools/setup.sh once first
# repo rules (also in CI)
python3 scripts/checks/architecture.py && python3 scripts/checks/links.py
tools/run_all.sh [--godot]      # everything above in one go
```

Expected on 2026-12-28: core 24/24, graph scenarios 30/30 (GRAPH-REPEAT-MEMORY 58/58, GRAPH-EDITOR 52/52, GRAPH-PERSIST 51/51), parity 0 unexpected (3 known divergences),
game 24/24 (+ bridge 41/41, running-spell saves 44/44, spell workbench 60/60, terrain seam 146/146 with the addon, 81/81 without), terrain C# 22/22, contract 74 steps with 0 divergences on three backends.

## Where things are

`labs/*/README.md` and `game/README.md` state what each experiment proves and does not. `docs/magic-graph/DESIGN.md`
section 12 lists the OPEN design items (temporary choices, not decisions). `docs/ARCHITECTURE.md` is the dependency
rule; `contracts/README.md` lists the shared data.
