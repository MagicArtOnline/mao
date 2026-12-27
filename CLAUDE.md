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
# C#: 24 original checks, legacy-Cast golden (4480 rows), validator, runtime, 20 graph scenarios
dotnet run --project prototypes/magic-core-dotnet/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release
# parity (needs only dotnet + python); add --live / --bridge when Godot is available
python3 prototypes/parity/run.py
# world lab, .NET mode
python3 prototypes/world-lab/build.py --mode dotnet
(cd prototypes/world-lab/.build/dotnet && dotnet build -v q \
  && XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path . --script res://tests/test_world.gd)
# terrain: C# checks + contract against golden; with the addon, all three Godot backends live
prototypes/terrain-core-dotnet/run_all.sh        # run prototypes/terrain-voxeltools/setup.sh once first
```

Expected on 2026-12-27: core 24/24, graph scenarios 20/20, parity 0 unexpected (3 known divergences),
world-lab 24/24 (+ bridge 8/8), terrain C# 21/21, contract 74 steps with 0 divergences on three backends.

## Where things are

`prototypes/*/README.md` state what each experiment proves and does not. `prototypes/magic-graph/DESIGN.md`
section 12 lists the OPEN design items (temporary choices, not decisions).
