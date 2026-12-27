# Implementation plan: Magic Graph v1 in MAO.Core

Status: **PROPOSED plan.** Nothing here has been built. No .NET SDK is installed in the current workspace
(`magic-core-dotnet/README.md`), so every step is verified by the CI workflow
(`.github/workflows/magic-core-checks.yml`) until an SDK is available. Do not claim a step done from a local run
that did not happen. Design: [DESIGN.md](DESIGN.md). Acceptance data: [SCENARIOS.json](SCENARIOS.json).

Constraints from the repository: `MAO.Core` targets .NET Standard 2.1, `LangVersion 10`, nullable on, **no NuGet
dependency, no Godot, clock, file or JSON API**. The checks project targets .NET 10. Another worktree is changing
prototype code now, so start only after that work merges and rebase first. Keep GDScript untouched `[D51]`.

## New types and where they go

All under `prototypes/magic-core-dotnet/MAO.Core/Graph/` (new folder, new files; `MagicModel.cs` is only edited in step 3).

| File | Types |
|---|---|
| `GraphModel.cs` | `SpellGraph`, `GraphNode`, `GraphEdge` (plain immutable data, array order significant), `PortType` enum, `NodeKindInfo` |
| `NodeRegistry.cs` | static registry: kind name, supported versions, ports, param rules, reserved flag. Data-driven so actions can be added/removed `[D64]` |
| `GraphValidator.cs` | `GraphValidator.Validate(SpellGraph) -> GraphValidation { Ok, Reason, Where }`; `GraphReason` enum (section 6 of DESIGN) |
| `GraphRuntime.cs` | `GraphInstance`, `Delivery { To, Due }`, `GraphRuntime` (beat, instances, plan/apply). Pure; takes `Env` and a small `IGraphWorld` view |
| `GraphResult.cs` | `GraphRow` (node, status, cost, heat energy, impulse, reason), `Decision` |
| `LegacyRecipe.cs` | `LegacyRecipe.ToGraph(IReadOnlyList<SpellAction>)` with the byte-stable id scheme |

`MagicModel` keeps owning mana, cast counter and targets (single owner of world mutation `[D51]`); `GraphRuntime`
calls back into `MagicModel` through an internal interface (`TryApplyHeat`, `TryApplyPush`) so the check order of
DESIGN 8.2 lives in exactly one place. Add `CastStatus.GraphInvalid` and `CastStatus.TooManyInstances` at the **end** of the enum
(existing values keep their numbers).

JSON (parse/write graphs, snapshots, scenarios) lives **outside** the core: a new `MAO.Core.Json` project (netstandard2.1,
`System.Text.Json` package) used by the checks project and adapters. Decision to confirm with Yehuda: adding the first
NuGet dependency to a project whose README promises none, even in a separate assembly. Fallback: JSON only in the
checks project for now.

## Ordered steps

1. **Scenario runner skeleton (tests first).** In `MAO.Core.Checks`: a loader for `SCENARIOS.json`, an op
   interpreter (`cast`, `advance`, `snapshot`, `new_model`, `restore`, `restore_named`), and a comparator for `expect`.
   All 20 scenarios start **red** (not implemented). Add it as a second executable section after the 24 existing checks;
   exit non-zero on any failure. Copy or link the JSON into the checks output via the csproj.
2. **Data model and validator.** `GraphModel`, `NodeRegistry`, `GraphValidator`. Unit checks first: GS09, GS16 (all 12 reasons), plus
   a table-driven check that the validator returns the first failing check in DESIGN order. No evaluation yet.
3. **Compatibility path.** `LegacyRecipe.ToGraph` and a graph-backed `MagicModel.Cast` with the same signature and results.
   Gate: the 24 existing checks pass **unchanged**, and GS01, GS02, GS11-GS14, GS20 go green. Keep the old
   duplicate/1..2 recipe rules in the adapter only. This is the first mergeable milestone.
4. **Runtime: spawn, plan, apply.** `Spawn`/`Advance`, pull evaluation of data nodes, topological order with declaration-index ties,
   atomic apply, `done` at beat+1. Gates: GS03-GS08, GS10, GS14, GS15.
5. **Snapshot v2.** `MagicSnapshot` gains optional `Beat`, `NextInstanceId`, `Instances` (null for version 1);
   `TryRestore` accepts versions 1 and 2, validates everything before replacing, marks unsupported-version instances `dormant`.
   Gates: GS17, GS18, GS19, plus the existing "no mutation on invalid restore" checks. Keep defensive copies like today.
6. **Trace.** Add `read` observations and `when` decisions to the returned trace `[D50]`; no UI.
7. **Adapter wiring (not before the parity/voxel worktrees merge).** `MagicBridge.cs`: keep `Cast`, add `Advance(beat, contact,
   reactionValid)` and graph-JSON `Cast`. World Lab's composer still emits a recipe through the compat path; a graph editor is out of scope.
8. **Document the result.** README of `magic-core-dotnet`: new check count, what is still unverified (no SDK until CI says so),
   and the OPEN items still open. Add a `plan/CHANGELOG.md` note then, with real CI results only.
9. **Later, separate work (not v1):** `remember` + the SA-T09/T10 scenarios, `wait` repetition (OPEN-5, unlocks Warmstone), typed
   amount ports, multi-source queue `[D81]`, rate budget `[D82]`.

## What can be done in parallel

- Step 1 (runner) and step 2 (validator) are independent files: two people/agents can do them at once, merging at step 3.
- The JSON project (`MAO.Core.Json`) can be built in parallel with step 2 once the data model in `GraphModel.cs` is agreed
  (the model is the only shared dependency; merge that file first).
- Step 4 (runtime) and step 5 (snapshot format) can be drafted in parallel after step 3, but step 5 depends on `GraphInstance`'s shape.
- Documentation (step 8) and the trace schema (step 6) are independent of adapter wiring.
- **Not parallel:** any two edits to `MagicModel.cs` or to `MagicBridge.cs` (one writer per file, per `worktree` skill).

## Tests to add first (before the code they cover)

1. Runner over all 20 scenarios (red).
2. Validator table: one graph per `GraphReason`, asserting the reason and that mana, `CastCount` and instances are unchanged.
3. Legacy equivalence: for every recipe in {H, P, HP, PH, HH, null, 3 actions, Unknown+H} and several targets/contact/reaction values, the
   graph-backed `Cast` returns the same `BranchResult` list and final model state as the pre-change implementation (capture a golden
   table from the old code **before** step 3 starts).
4. Determinism: running the same graph twice from equal snapshots gives byte-equal result JSON.
5. Snapshot: round trip with pending delivery; restore twice; restore with a corrupted pending reference is refused with no mutation.

## Risks and open points

- Cannot compile locally: rely on CI; keep each step small enough to read-review.
- OPEN-3 (ordering) and OPEN-6 (dormant) are temporary choices; keep them as small, isolated functions.
- The scenario file is the contract: change it only together with DESIGN.md and say why in the commit.
