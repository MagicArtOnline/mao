# contracts/hostile: hostile-input corpus

Inputs that a parser or importer must refuse, or accept only within its bounds, each with the verdict it must give.
Plain JSON, no code. One corpus, many readers: a runner on each side reads these files and reports N/N.

| File | Parser under test | Verdict vocabulary |
|---|---|---|
| `graph.json` | spell-graph text -> `GraphValidator` | `NotJson`, or a `GraphReason` name (`None` = accepted) |
| `snapshot.json` | magic snapshot text -> `MagicModel.TryRestore` | `NotJson`, `Shape` (JSON, but not a snapshot), `Restore` (a snapshot the model refuses), `Ok` |
| `terrain-import.json` | `DeltaTerrain.ImportJson` on `field-lab-v1` | an `ImportStatus` name (`Ok` = accepted) |

- **Owner**: the design text of the format each file attacks (`docs/magic-graph/DESIGN.md` sections 6 and 10 for graphs and
  snapshots, the terrain delta rules in `contracts/terrain/README.md`). An entry changes only together with that text, and the
  commit says why.
- **Version**: `mao.hostile/1` (the `format` field of each file). A runner must reject a format it does not know.
- **Consumers today**: `core/MAO.Core.Checks` (`HostileChecks.cs`, graph and snapshot) and `core/MAO.Terrain.Checks`
  (`HostileChecks.cs`, terrain). The Godot bridge does not read this corpus yet (open item on issue 28); until it does, the
  GDScript side is not held to the same list.

## Entry shape

```json
{ "id": "G07", "what": "100000 nodes", "text": "...", "expect": { "class": "refused", "reason": "TooManyNodes" } }
```

- `text` is the exact input. Large inputs are described, not stored: `generate` = `{prefix, unit, count, suffix}` builds
  `prefix + unit x count + suffix`; `{i}` inside `unit` is the 0-based index.
- `expect.class` is `refused` (the input must be refused, with `reason`) or `accepted-bounded` (accepted, or held back by a bound,
  but never a crash and never unbounded work). `reason_any_of` lists the verdicts that are all correct where two readers
  legitimately differ (a duplicate key, a lone surrogate): a strict JSON reader refuses the text, a tolerant one reads it and
  the validator refuses the content.
- Every runner also holds these rules for every entry: nothing throws; a refusal leaves the live model or terrain exactly as it was;
  an accepted input keeps working (a restored snapshot advances and saves again, an imported delta exports and imports again).
- `S30` (a version 2 snapshot without its instance list reads as an empty list) pins current behaviour, not a decision.
