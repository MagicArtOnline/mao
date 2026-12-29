# Architecture (engineering)

The layout and its one dependency rule. The design (what the game is) lives in `MagicArtOnline/mao-plan`;
the proposal this layout comes from is `plan/REPO-AND-ARCHITECTURE-PROPOSAL.md` there. Everything here is a
working assumption of the experiments, not an approved decision.

```
core/       MAO.Core, MAO.Terrain, MAO.SourceLedger (+ their *.Checks): rules, engine-free, .NET Standard 2.1. One allowed edge inside core/: MAO.Core uses MAO.SourceLedger
            (the opt-in source adapter, [SOURCE-SEAM](magic-graph/SOURCE-SEAM.md)); the ledger itself depends on nothing (R5)
            MAO.WorldGen (+ .Checks): the world generator experiment, engine-free, .NET 10, depends on nothing (R5)
            MAO.Character (+ .Checks): the people experiment (record, body, face, hair, clothes), engine-free, .NET 10, depends on nothing (R5)
contracts/  language-neutral data: scenarios, golden files (each folder has a README)
game/       the Godot .NET project; adapters/ implement core's ports
tools/      parity runner, terrain comparator, source-queue fixture oracle, run_all.py
labs/       frozen spikes and evaluations (GDScript sandboxes, Voxel Tools, creatures)
docs/       engineering docs (this file, docs/magic-graph/)
scripts/    checks run by CI: checks/architecture.py, checks/links.py; counts.py (generated check counts)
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
  `mao.graph-scenarios/3`, snapshot versions, delta baselines); a change is a new version plus a migration.
- **Contracts as data**: a behaviour with two implementations has a scenario file in `contracts/` and a
  runner per side, compared automatically (`tools/`).

## What `scripts/checks/architecture.py` enforces

Run `python3 scripts/checks/architecture.py` (CI runs it on every push); it prints one line per violation
and exits 1.

| Rule | Fails when |
|---|---|
| R1 | any `.cs` under `core/` (including the checks) uses `Godot`, `UnityEngine` or another engine namespace |
| R2 | `core/MAO.Core`, `core/MAO.Terrain`, `core/MAO.SourceLedger`, `core/MAO.WorldGen` or `core/MAO.Character` uses `System.IO` (only `using System.IO.Compression;` is allowed: bytes in memory, no file), `DateTime(Offset).Now/UtcNow/Today`, `Stopwatch`, `Environment.TickCount`, `new Random()` without a seed, `Random.Shared` or `Guid.NewGuid` (the `*.Checks` test hosts may read files) |
| R3 | any `core/**/*.csproj` has a `<PackageReference>`, or a `<ProjectReference>` that leaves `core/` |
| R4 | a code, project, script, data or workflow file outside `labs/` and `tools/` mentions `labs/` (Markdown may link to it) |
| R5 | `core/MAO.SourceLedger`, `core/MAO.WorldGen` or `core/MAO.Character` has any `<ProjectReference>` (each depends on nothing, not even another core project) |

C# comments are ignored. The check is textual, so it is a tripwire, not a proof: review still decides
whether an adapter holds rules. `python3 scripts/checks/architecture.py --selftest` (CI runs it too) proves the rules
fire: it copies `core/`, plants one violation of each rule in each library of `core/`
(an engine `using`, `System.IO`, the clock, an unseeded `Random`, a `PackageReference`, a `ProjectReference` that leaves
`core/`, a `labs/` mention) and fails unless every one is reported. `scripts/checks/links.py` is the companion check for Markdown links.

## Checks at a glance

`python3 tools/run_all.py` runs every check and prints one verdict line per suite (`--godot` adds the
Godot-dependent ones; use `python` on Windows). The suites, their commands and the expected counts are listed once,
in generated form, in [CLAUDE.md](../CLAUDE.md#expected-results); this file does not repeat numbers, so they cannot
go stale here. CI runs the same suites: `.github/workflows/magic-core-checks.yml` on Linux and Windows (the
architecture check, its self-test and the link check run on both), `source-ledger-checks.yml` for the source ledger.
