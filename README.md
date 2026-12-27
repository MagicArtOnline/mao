# MAO — Magic Art Online (code)

A game about researching and inventing magic in a persistent world. This repository holds the **code**:
the engine-independent C# core, the Godot adapters, the shared acceptance data and the experiments.
The **design** (plan, decisions, open questions; mostly Hebrew) lives in
[`MagicArtOnline/mao-plan`](https://github.com/MagicArtOnline/mao-plan). Both are private.

Phase: bounded technical experiments next to the design work (authorised 2026-12-26). Nothing here is a
product decision: engine, language and terrain choices are working assumptions until a D-record in
`mao-plan` says otherwise (D140 covers the terrain experiment's direction only).

## Layout today

| Folder | What it is |
|---|---|
| `prototypes/magic-core-dotnet` | `MAO.Core`: the magic model in C# (.NET Standard 2.1, no Godot, no NuGet), with its checks |
| `prototypes/magic-graph` | the spell-graph design, 20 executable scenarios; implemented inside `MAO.Core/Graph` |
| `prototypes/terrain-core-dotnet` | `MAO.Terrain`: the Terrain port and our delta list, shared contract scenario, comparator |
| `prototypes/terrain-voxeltools` | Voxel Tools GDExtension evaluation and backends (addon is git-ignored; `setup.sh` fetches it) |
| `prototypes/world-lab` | the integrated Godot .NET lab (magic + terrain, one save); `build.py` assembles it |
| `prototypes/parity` | cross-implementation parity: C# core vs the GDScript reference model |
| `prototypes/magic-sandbox`, `terrain-sandbox` | the first GDScript spikes, kept as historical references |

The target structure (`core/`, `contracts/`, `game/`, `labs/`) is described in
[REPO-AND-ARCHITECTURE-PROPOSAL.md](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/REPO-AND-ARCHITECTURE-PROPOSAL.md).

## Run the checks

Toolchain: .NET SDK 10, Godot 4.8 (standard for GDScript, .NET build for the lab), Python 3. See
[CLAUDE.md](CLAUDE.md) for commands and the environment gotchas.

```sh
dotnet run --project prototypes/magic-core-dotnet/MAO.Core.Checks -c Release   # 24 + graph + scenarios
python3 prototypes/parity/run.py                                               # C# vs GDScript golden
prototypes/terrain-core-dotnet/run_all.sh                                      # terrain port + contract
```

CI (`.github/workflows/magic-core-checks.yml`) runs the dotnet and Python parts on Linux and Windows. It never
downloads Godot or the Voxel Tools addon.
