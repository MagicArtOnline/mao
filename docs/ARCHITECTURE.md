# Architecture (engineering)

The layout and its one dependency rule. The design (what the game is) lives in `MagicArtOnline/mao-plan`;
the proposal this layout comes from is `plan/REPO-AND-ARCHITECTURE-PROPOSAL.md` there. Everything here is a
working assumption of the experiments, not an approved decision.

```
core/       MAO.Core, MAO.Terrain, MAO.SourceLedger (+ their *.Checks): rules, engine-free, .NET Standard 2.1
contracts/  language-neutral data: scenarios, golden files (each folder has a README)
game/       the Godot .NET project; adapters/ implement core's ports
tools/      parity runner, terrain comparator, run_all
labs/       frozen spikes and evaluations (GDScript sandboxes, Voxel Tools)
docs/       engineering docs (this file, docs/magic-graph/)
scripts/    checks run by CI: architecture.py, links.py
```

## Dependency rule

```
game, server, tools  ->  core  ->  (nothing)
adapters (in game/)  implement core's ports; they hold no rules
labs                 depend on nothing, and nothing depends on labs (tools may run them)
contracts            are data: read by runners on both sides, depend on no code
```

- **Core is engine-independent**: no Godot or other engine namespace, no filesystem, no wall clock, no
  unseeded randomness, no NuGet package. Time and randomness come in through the API (beats, seeds).
- **Versioned formats**: every persisted or shared format carries an explicit version (`mao.spellgraph/1`,
  `mao.graph-scenarios/1`, snapshot versions, delta baselines); a change is a new version plus a migration.
- **Contracts as data**: a behaviour with two implementations has a scenario file in `contracts/` and a
  runner per side, compared automatically (`tools/`).

## What `scripts/checks/architecture.py` enforces

Run `python3 scripts/checks/architecture.py` (CI runs it on every push); it prints one line per violation
and exits 1.

| Rule | Fails when |
|---|---|
| R1 | any `.cs` under `core/` (including the checks) uses `Godot`, `UnityEngine` or another engine namespace |
| R2 | `core/MAO.Core`, `core/MAO.Terrain` or `core/MAO.SourceLedger` uses `System.IO`, `DateTime(Offset).Now/UtcNow/Today`, `Stopwatch`, `Environment.TickCount`, `new Random()` without a seed, `Random.Shared` or `Guid.NewGuid` (the `*.Checks` test hosts may read files) |
| R3 | any `core/**/*.csproj` has a `<PackageReference>`, or a `<ProjectReference>` that leaves `core/` |
| R4 | a code, project, script, data or workflow file outside `labs/` and `tools/` mentions `labs/` (Markdown may link to it) |
| R5 | `core/MAO.SourceLedger` has any `<ProjectReference>` (it depends on nothing, not even another core project) |

C# comments are ignored. The check is textual, so it is a tripwire, not a proof: review still decides
whether an adapter holds rules. `python3 scripts/checks/architecture.py --selftest` (CI runs it too) proves the rules
fire: it copies `core/`, plants one violation of each rule in each of `MAO.Core`, `MAO.Terrain` and `MAO.SourceLedger`
(an engine `using`, `System.IO`, the clock, an unseeded `Random`, a `PackageReference`, a `ProjectReference` that leaves
`core/`, a `labs/` mention) and fails unless every one is reported. `scripts/checks/links.py` is the companion check for Markdown links.

## Checks at a glance

```sh
dotnet run --project core/MAO.Core.Checks -c Release       # 24 + golden 4480 + validator 75 + runtime 47 + repeat/memory 58 + editor 52 + persist 74 + scenarios 30
dotnet run --project core/MAO.Terrain.Checks -c Release    # 47
python3 tools/parity/run.py                                # 0 unexpected, 3 known
python3 tools/terrain/compare.py                           # contract OK
python3 scripts/checks/architecture.py && python3 scripts/checks/links.py
```
