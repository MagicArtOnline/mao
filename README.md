# MAO — Magic Art Online (code)

A game about researching and inventing magic in a persistent world. This repository holds the **code**:
the engine-independent C# core, the Godot adapters, the shared acceptance data and the experiments.
The **design** (plan, decisions, open questions; mostly Hebrew) lives in
[`MagicArtOnline/mao-plan`](https://github.com/MagicArtOnline/mao-plan). This repository is public; `mao-plan` is private, so links into it only work for the team.

Phase: bounded technical experiments next to the design work (authorised 2026-12-26). Nothing here is a
product decision: engine, language and terrain choices are working assumptions until a D-record in
`mao-plan` says otherwise (D140 covers the terrain experiment's direction only).

## Layout

| Folder | What it is |
|---|---|
| [`core/`](core/MAO.Core/README.md) | `MAO.Core` (the magic model and Magic Graph) and `MAO.Terrain` (the Terrain port and our delta list), .NET Standard 2.1, no Godot, no NuGet, with their `*.Checks` ([terrain](core/MAO.Terrain/README.md)) |
| [`contracts/`](contracts/README.md) | language-neutral data: spell-graph scenarios, terrain contract and goldens, parity scenarios; each folder states owner, version and consumers |
| [`game/`](game/README.md) | the integrated Godot .NET lab (magic + terrain, one save) as a real Godot project; it references `core/` by `ProjectReference`; adapters in `game/adapters` |
| [`tools/`](tools/parity/README.md) | the parity runner (C# core vs the GDScript reference model), the terrain contract comparator, `run_all` scripts |
| [`labs/`](labs/terrain-voxeltools/README.md) | frozen spikes: `magic-sandbox` (GDScript reference model), `terrain-sandbox`, `terrain-voxeltools` (backends + evaluation; addon is git-ignored, `setup.sh` fetches it) |
| [`docs/`](docs/ARCHITECTURE.md) | engineering docs: the architecture and its dependency rule, the [spell-graph design](docs/magic-graph/README.md) |
| `scripts/checks/` | `architecture.py` (the dependency rule) and `links.py` (Markdown links), both run in CI |

The layout follows
[REPO-AND-ARCHITECTURE-PROPOSAL.md](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/REPO-AND-ARCHITECTURE-PROPOSAL.md)
applied conservatively: files moved and rewired, no behaviour change. There is no `server/` yet.
The dependency rule is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Play it (Windows)

A CI-built Windows x64 export of the lab is available as a workflow artifact; see [game/PLAY.md](game/PLAY.md).
Build it yourself with `scripts/build-windows.sh` (Linux).

## Run the checks

Toolchain: .NET SDK 10, Godot 4.8 (standard for GDScript, .NET build for the lab), Python 3. See
[CLAUDE.md](CLAUDE.md) for commands and the environment gotchas.

```sh
dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj -c Release   # 24 + graph + scenarios
python3 tools/parity/run.py                                                   # C# vs GDScript golden
tools/terrain/run_all.sh                                                      # terrain port + contract
python3 scripts/checks/architecture.py && python3 scripts/checks/links.py     # layout rules, links
```

`tools/run_all.sh` runs all of the above (`--godot` adds the Godot-dependent parts). CI
(`.github/workflows/magic-core-checks.yml`) runs the dotnet and Python parts on Linux and Windows, plus the
architecture check on Linux. It never downloads Godot or the Voxel Tools addon.
