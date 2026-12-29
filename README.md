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
| [`core/`](core/MAO.Core/README.md) | `MAO.Core` (the magic model and Magic Graph), `MAO.Terrain` (the Terrain port and our delta list, [readme](core/MAO.Terrain/README.md)), `MAO.SourceLedger` (the magic source ledger), .NET Standard 2.1, and `MAO.WorldGen` (.NET 10, the [world generator experiment](labs/worldgen/README.md)); no Godot, no NuGet, each with its `*.Checks` |
| [`contracts/`](contracts/README.md) | language-neutral data: spell-graph scenarios, terrain contract and goldens, parity scenarios, [source-queue scenarios](contracts/source-queue/README.md); each folder states owner, version and consumers |
| [`game/`](game/README.md) | the integrated Godot .NET lab (magic + terrain, one save) as a real Godot project; it references `core/` by `ProjectReference`; adapters in `game/adapters` |
| [`tools/`](tools/parity/README.md) | the parity runner (C# core vs the GDScript reference model), the terrain contract comparator, the source-queue fixture oracle (`tools/source-queue`), the `run_all` check runner |
| [`labs/`](labs/terrain-voxeltools/README.md) | frozen spikes: `magic-sandbox` (GDScript reference model), `terrain-sandbox`, `terrain-voxeltools` (backends + evaluation; addon is git-ignored, `setup.sh` fetches it); [`render-bench`](labs/render-bench/README.md): Windows render benchmark; [`creatures`](labs/creatures/README.md): engine-free creature-life experiment; [`worldgen`](labs/worldgen/README.md): notes and preview tool of the world generator experiment; [`character`](labs/character/README.md): player looks, clothes and creator screen |
| [`docs/`](docs/ARCHITECTURE.md) | engineering docs: the architecture and its dependency rule, the [spell-graph design](docs/magic-graph/README.md) |
| `scripts/` | `checks/architecture.py` (the dependency rule) and `checks/links.py` (Markdown links), both run in CI; `counts.py` (generated check counts); `build-windows.sh` |

The layout follows
[REPO-AND-ARCHITECTURE-PROPOSAL.md](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/REPO-AND-ARCHITECTURE-PROPOSAL.md)
applied conservatively: files moved and rewired, no behaviour change. There is no `server/` yet.
The dependency rule is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Play it (Windows)

A CI-built Windows x64 export of the lab is available as a workflow artifact; see [game/PLAY.md](game/PLAY.md).
Build it yourself with `scripts/build-windows.sh` (Linux).

## Run the checks

Toolchain: .NET SDK 10, Python 3.12 or newer, and (only for the Godot-dependent parts) Godot 4.8: the standard
build for GDScript and the .NET build for the lab. Per-OS setup is in [CONTRIBUTING.md](CONTRIBUTING.md); commands
and environment gotchas are in [CLAUDE.md](CLAUDE.md).

```sh
python3 tools/run_all.py            # everything CI runs (python on Windows); one verdict line per suite, exit 1 on any failure
python3 tools/run_all.py --godot    # also parity --live, the game build, the headless game tests, terrain backends
```

The expected results (counts per suite) are generated into [CLAUDE.md](CLAUDE.md#expected-results); they are not
repeated here. CI is split by workflow:

| Workflow | Runs |
|---|---|
| `magic-core-checks.yml` (jobs `magic-core (ubuntu-latest)` and `magic-core (windows-latest)`, the required checks on `main`) | architecture check and its self-test, Markdown links, core checks, parity, game compile, terrain checks and contract |
| `source-ledger-checks.yml` (Linux and Windows) | the source-ledger checks and the Python fixture oracle, on the paths they cover |
| `build-lab.yml` | the Windows export of the lab as an artifact, on `main` and `lab-*` tags |

CI never downloads Godot or the Voxel Tools addon (`build-lab.yml` downloads a pinned, SHA-512-verified Godot to export).

## Contributing, security, licence

[CONTRIBUTING.md](CONTRIBUTING.md) explains setup and rules; report security problems as described in
[SECURITY.md](SECURITY.md). **No licence is chosen**, so all rights are reserved; read the plain consequences in
CONTRIBUTING.md before reusing or contributing anything.
