# CLAUDE.md

@AGENTS.md

## Toolchain

- .NET SDK 10 and Godot 4.8 (the standard build for GDScript, the **.NET** build for the game). Install them however
  your machine prefers; no path is assumed here.
- Two commands are expected on `PATH`: **`godot-std`** (standard build, GDScript) and **`godot-mono`** (.NET build).
  A wrapper must run the real binary by absolute path and set whatever .NET needs (`DOTNET_ROOT`) itself. To use another
  binary, set **`GODOT_MONO`** (the .NET build; `tools/run_all.sh` honours it) and **`GODOT`** (the standard build;
  `tools/terrain/run_all.sh` honours it). The commands below use `"${GODOT_MONO:-godot-mono}"`.
- **Always run Godot tests with a temp user dir**, so no save is touched:
  `XDG_DATA_HOME="$(mktemp -d)" godot-std --headless --path <project> --script res://tests/<file>.gd`.
  Some version managers' shims break when that variable is set; call the real binaries (or wrappers) instead.
  If `dotnet` cannot find its runtime, set `DOTNET_ROOT` to the SDK's root.
- No GPU or display: everything is `--headless`. Do not claim anything visual or performance-related from it.
- Where the toolchain lives on a given machine is not recorded in this public repo; keep that in your own notes.

## Commands

```sh
# C#: 24 original checks, legacy-Cast golden (4480 rows), validator, runtime, repeat/memory, spell editor model, persistence of a running spell, 30 graph scenarios
dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release
# parity (needs only dotnet + python); add --live / --bridge when Godot is available
python3 tools/parity/run.py
# game (Godot .NET project at game/, references core/ directly)
dotnet build game/MAO.WorldLab.csproj
XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script res://tests/test_world.gd
XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script res://tests/test_graph_bridge.gd
# F5/F9 with a running spell (lab save version 2, workbench resume, refusals change nothing)
XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script res://tests/test_graph_persist.gd
# the spell workbench (Tab in the lab): editor model via its bridge, the view tree driven by signals, lab wiring
XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script res://tests/test_spell_workbench.gd
# the lab on the Terrain port: backend choice, fallback, rules, saves; each Voxel Tools backend runs only if the addon is installed
labs/terrain-voxeltools/setup.sh --game     # once; git-ignored addon, SHA-256 verified; the game works without it
XDG_DATA_HOME="$(mktemp -d)" "${GODOT_MONO:-godot-mono}" --headless --path game --script res://tests/test_terrain_backends.gd
# terrain: C# checks + contract against golden; with the addon, all three Godot backends live
tools/terrain/run_all.sh        # run labs/terrain-voxeltools/setup.sh once first
# repo rules (also in CI)
python3 scripts/checks/architecture.py && python3 scripts/checks/links.py
tools/run_all.sh [--godot]      # everything above in one go
```

Expected on 2026-12-28: core 24/24, graph scenarios 30/30 (GRAPH-REPEAT-MEMORY 58/58, GRAPH-EDITOR 52/52, GRAPH-PERSIST 74/74, GRAPH-VALIDATOR 75/75, GRAPH-RUNTIME 47/47), parity 0 unexpected (3 known divergences), source ledger 9 scenarios / 26 rejection checks,
game 24/24 (+ bridge 41/41, running-spell saves 48/48, spell workbench 60/60, terrain seam 146/146 with the addon, 81/81 without), terrain C# 47/47, contract 74 steps with 0 divergences on three backends.

## Where things are

`labs/*/README.md` and `game/README.md` state what each experiment proves and does not. `docs/magic-graph/DESIGN.md`
section 12 lists the OPEN design items (temporary choices, not decisions). `docs/ARCHITECTURE.md` is the dependency
rule; `contracts/README.md` lists the shared data.
