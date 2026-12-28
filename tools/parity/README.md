# MAO — core parity checks

Runs the same scripted scenarios on the historical GDScript model
([`magic-sandbox/core/magic_model.gd`](../../labs/magic-sandbox/core/magic_model.gd)) and on
the C# core ([`MAO.Core`](../../core/MAO.Core/README.md)), and compares the results
field by field. This is what let the GDScript model be retired from the World Lab.

## Run

From the repository root (needs the .NET 10 SDK and Python 3):

```sh
python3 tools/parity/run.py
```

This runs the C# side live and compares it with `contracts/parity/gdscript.json`, the
committed output of the GDScript model. CI runs exactly this; it needs no Godot.

With Godot 4.8 Standard (set `GODOT` to the binary if it is not on `PATH`):

```sh
python3 tools/parity/run.py --live            # re-run GDScript too; fails if the golden file is stale
python3 tools/parity/run.py --live --update-golden   # after a reviewed change to the GDScript model
```

With Godot 4.8 .NET (`GODOT_MONO`, and `DOTNET_ROOT` pointing at the real SDK):

```sh
python3 tools/parity/run.py --live --bridge
```

`--bridge` also builds the World Lab .NET project and runs the scenarios through
the real C# bridge inside Godot, so the Godot-to-C# marshalling (ints, bools,
dictionaries, strings) is covered, not just the library.

Exit code 1 on any unexpected difference.

## Which scheduler profile each side runs

The frozen GDScript reference model has the old same-boundary behaviour, so the C# side of this parity check
(`tools/parity/Parity.CSharp`) is **pinned to `SchedulerProfile.LegacySameBoundary` explicitly**: it no longer follows the model's
default, which since 2026-12-28 is the approved boundary profile (D141, D144, D147). The scenarios here only cast recipes directly
(no sensing, no waiting), where both profiles give the same rows (the legacy golden holds under both), so the pin is about what is
being compared rather than about a visible difference. The `--bridge` side runs the game's bridge as it ships, with its default
profile, and must still equal the GDScript output. Do not change the GDScript model or its golden to follow the new default.

## What the scenarios cover

`contracts/parity/scenarios.json`: 33 scenarios, 295 steps, each from a fresh model. Heat and push
success; two-branch recipes in both orders; invalid recipes (empty, duplicate,
three actions) not counting or debiting; unknown actions; the order of rejection
reasons (action, target, contact, movable/reaction, thermal, mana); the thermal
limit per material; ordering under limited mana (mana 0 to 3, heat-first and
push-first); a failed branch not blocking the next; `spend`; snapshot round
trips; snapshot independence from later casts; and restore validation of bad
data (ranges, versions, wrong target set, missing keys, wrong types, NaN/inf,
partially-valid data). After **every** step both sides record the full model
state, so a rejected operation that changed anything (atomic debit, restore
without mutation) shows up as a difference.

## Thermal zones (D145, 2026-12-28)

Five scenarios cover the thermal zones `potside`, `potbase` and `water` (DESIGN 3.6): one dose with a different change per capacity, the interior
zone refusing heat with no debit, the rejection order with a zone, and a zone's thermal limit. The GDScript model has the same zone table and the same
order of refusals; a changed zone makes its snapshot version 3 on both sides. Not covered here: **restoring a snapshot that holds a zone**. The
historical GDScript model restores version 1 only (it refuses a zone snapshot, as it refuses any other version); the C# core restores it, and
that path is held by `MAO.Core.Checks` (THERMAL), the scenarios GS64-GS66 and `test_graph_bridge.gd`. This is not one of the declared divergences
because no parity scenario exercises it; it would be one the moment one did.

## Results (2026-12-27)

GDScript model vs MAO.Core, and vs the C# bridge in Godot 4.8 .NET: all
non-divergent scenarios identical, 0 unexpected differences. Mutating
`MagicModel.cs` (cast-count lower bound) makes the check fail, so it is not
vacuous.

### Findings and how they were resolved

Fixed:

1. **GDScript `restore()` raised script errors on mistyped data** (a string
   `version`, `capacity` or `movable`). It happened to return false. Fixed in the
   GDScript model by checking types first. The README of the sandbox states
   "reject malformed saves"; this was a bug in the reference, not the port.
2. **The C# bridge reported unknown actions as `"unknown"`** where the GDScript
   model echoes the value it was given (`"fireball"`, `5`). Fixed in
   `game/adapters/MagicBridge.cs`: rows echo the caller's action. The core
   itself is typed and cannot carry the name; the bridge owns that.

Known, documented, deliberate divergences (marked `known_divergence` in the
scenario file; the check fails if one silently stops differing):

3. **Cast-counter guard.** C# stops casting at 1,000,000,000 (`CounterLimit`),
   as its README states. GDScript has no guard and can write a `cast_count`
   that its own `restore()` rejects. C# is intended.
4. **Two different unknown actions.** C# maps every unknown to
   `SpellAction.Unknown`, so `["foo","bar"]` looks like a duplicate and the
   recipe is rejected as invalid; GDScript reports two unknown-action rows.
   Unreachable from the product UI (only heat/push). Ambiguity: the README says
   "typed independent actions" but not which result an unnamed pair should get,
   so it was left as is, not guessed.
5. **Integral floats.** GDScript's `restore()` accepts `50.0` as 50; C# and the
   bridge require real integers. Saves use `store_var`, which keeps ints, so no
   real save is affected. Strict is kept.

## Not covered

World, terrain, rigid bodies, save files on disk, and the GDScript wrapper
beyond marshalling are covered by `game/tests/test_world.gd`, not here.
Scenarios use a fixed three-target table; action values other than strings
and a `null` target id are not exercised (GDScript's typed signature forbids a
null target).

## Layout

- `contracts/parity/scenarios.json` (outside this folder) — the shared scenarios (a `{"$float": x}` value is a real float).
- `godot/runner.gd` (+ `project.godot`) — GDScript runner; works on any object with
  `cast`/`try_spend`/`snapshot`/`restore`, so it serves both the model and the bridge.
- `Parity.CSharp/` — console runner over MAO.Core. Its restore decoding mirrors the
  bridge's strict rules.
- `contracts/parity/gdscript.json` (outside this folder) — committed GDScript output (see `--update-golden`).
- `run.py` — runs the sides and diffs them.
