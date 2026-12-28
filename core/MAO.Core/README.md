# MAO — candidate C# magic core

First engine-independent C# port of the logical slice in
[Magic Sandbox 01](../../labs/magic-sandbox/README.md), using D51 as a boundary.
Core source targets .NET Standard 2.1, with no Godot, NuGet dependencies, scene,
clock or file APIs. Its console acceptance suite targets .NET 10; this is a
test host, not a Godot runtime selection.

## Run

With a .NET 10 SDK, from the repository root:

```sh
dotnet run --project core/MAO.Core.Checks/MAO.Core.Checks.csproj --configuration Release
```

The executable prints each check and returns exit code 1 on failure.
[GitHub Actions](../../.github/workflows/magic-core-checks.yml) is configured
to run the suite (and the parity check) on Windows and Linux. **Executed
locally on 2026-12-27 with .NET SDK 10.0.405 on Linux: the 24 original checks, 4480/4480 legacy `Cast` rows, 57/57 graph validator checks, 45/45 runtime and snapshot checks, 58/58 repeat and memory checks, 52/52 spell editor model checks and 27/27 [Magic Graph](../../docs/magic-graph/README.md) scenarios all pass.** The run prints one result line per section and exits non-zero if any section fails.
The same scenarios also run against the GDScript model; see
[tools/parity](../../tools/parity/README.md).

## Interface

- **Magic Graph v1** (`MAO.Core/Graph/`, [design](../../docs/magic-graph/DESIGN.md), still a proposal): `SpellGraph` data model,
  `GraphValidator` (first failing check of 21 reasons), `MagicModel.Spawn` / `Advance(beat, Env)` on a logical beat clock,
  per-action atomic apply in node declaration order, `read`/`when` trace, snapshot version 2 (beat, pending deliveries,
  dormant instances for node versions this build cannot run). No JSON or NuGet in the core: graph and snapshot JSON live in the
  checks project. Repeating `wait@2` (OPEN-5), `remember@2` / `recall@1` (OPEN-7) and snapshot version 3 are temporary prototype choices; multi-source scheduling is not implemented.
  `new MagicModel()` follows the approved boundary scheduler (`SchedulerProfile.Boundary1`: a reaction to a fresh reading lands one beat later, `Advance` moves one beat at a time; DESIGN 7.5); the old same-boundary profile is only used when asked for, by the legacy golden, the GDScript parity runner and GS01-GS30.
- **Spell editor model** (`MAO.Core/Graph/GraphEditor.cs`, `EditorCatalog.cs`, `EditorExamples.cs`; added 2026-12-27, a lab tool, not a design): the
  workbench document as a plain C# object: add, remove and move nodes, set parameters, connect and disconnect ports with the local rules
  (known port, matching type, one source per input), bounded undo and redo, load and serialise to `SpellGraph`, and the core validator's
  reason and place shown verbatim. It holds no engine type and does no I/O; the Godot view lives in `game/scripts/spell_workbench.gd`. The one new
  registry query is `NodeRegistry.KindNames()`. Checks: `GRAPH-EDITOR` in `MAO.Core.Checks`.
- `MagicModel.Cast` (compatibility path, now evaluated as a graph; same signature and results, proven by a 4480-row golden table
  captured from the old implementation): 1–2 typed independent actions, supplied target and contact/
  reaction validity, returns per-branch applied/rejected results, debit and
  physical effect parameters. Unknown and invalid actions cannot debit mana.
- `MagicModel.Snapshot` / `TryRestore`: versioned immutable snapshot copy;
  validate named materials and all ranges before replacing state. No cast replay.
- Structure (#35): `MagicModel` holds the world and the action rules; `SnapshotRestorer` validates a snapshot, `LegacyCast` is the recipe shim, `IManaSource` / `ManaPool` is the mana seam, `Tunables` holds every prototype number (listed by the `TUNABLES` check, table in DESIGN 14).
- `TryGetTarget`: returns a value, not a mutable reference into the model.

Preserves the starter slice's temporary integer costs, thermal capacity, and
two-action grammar. Adds a bounded count guard and defensive snapshot copies.
Not a concurrent allocator, source ledger, or
authoritative world simulation. Physical application is the responsibility
of a future Godot adapter; validating the logical effect alone does not prove
that the physical effect and debit are committed atomically in the product.

This is the production-candidate core. The original GDScript model
([Magic Sandbox](../../labs/magic-sandbox/README.md)) is a historical spike kept only as
the parity reference; the World Lab no longer uses it. Where the two differ on
purpose (cast-counter guard, typed actions, strict integers) the divergences are
listed in the [parity README](../../tools/parity/README.md).

The [World Lab](../../game/README.md) is a generated Godot .NET project with an
explicit ProjectReference to MAO.Core and a C# bridge. It ran headless on Godot
4.8 .NET on 2026-12-27 (24/24 lab tests); CI compiles it but does not run Godot.

## Checks and what is unverified

`MAO.Core.Checks` runs: the 24 original checks (unchanged), `contracts/spell-graph/legacy-golden.txt` equivalence (regenerate only against the pre-graph
`Cast`), the validator table, runtime/snapshot/trace/determinism checks, and `contracts/spell-graph/SCENARIOS.json`
(copied next to the executable by the csproj). Not verified: a CI run of these sections, Windows, performance, and that the
GDScript twin has no graph model (by design, D51). All Graph numbers and OPEN choices are prototype-temporary.
