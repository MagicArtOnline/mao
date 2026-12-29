# Source seam: the ledger behind the model's mana (engineering note)

Status: lab prototype (issues #36 and #47). Nothing here is a product decision. The approved rules it follows are D143 (cyclic
source allocation, applied together per world-time boundary), D144 (the atomic unit), D147 (versioned saves, no hidden skipping of
time) and D78 (destruction resolved after the application); D145 only for the target's capacity, D150 only to avoid inventing prices.
All numbers are lab profiles in `core/MAO.Core/Tunables.cs`. The text of the records is private; this note says what the code does.

## What exists

- `IManaSource` (internal, `core/MAO.Core/ManaSource.cs`): the one place where mana comes from. Besides the old stand-alone debit it has
  a batch form: `Reserve(beat, claims)` returns grants in the source's visible allocation order, `Commit(batch, accepted, loss)` commits
  exactly the accepted subset. The lab pool (`ManaPool`) is the degenerate implementation and the default.
- `LedgerManaSource` (`core/MAO.Core/LedgerSource.cs`): an adapter over `MAO.SourceLedger`. The ledger is not changed; its own checks and
  the `contracts/source-queue` fixtures stay the oracle for the single-source rules (single pass, per-window rate, cursor after the last
  allocation, remainder to the world).
- Opt-in: `new MagicModel(profile, SourceProfile.LedgerUnbound | LedgerPaced | LedgerNarrow)`. Every other constructor keeps the pool.
  The profiles differ only in the lab rate per boundary.

## One application, one reservation

At a boundary the model plans every instance against the committed state, orders the requests as before (instance, then node order), and
then, for a ledger source:

1. Requests that are invalid by themselves at the opening state (no target, no contact, immovable target, a heat that alone would pass the
   cap) are refused with their old status. They never claim energy.
2. All remaining requests are reserved with one `Begin`, using stable consumer ids (`i<instance>:<node>`, plus `world` for stand-alone
   debits), registered in cast order then node order. The ledger serves them cyclically from its cursor, so the order of service rotates
   instead of favouring the first node forever (D143).
3. In that visible allocation order each granted request is checked against the target's remaining capacity: the opening reserve minus what
   earlier accepted requests took, never against a temperature already changed as if executed (D143 item 4). A request that does not fit is
   refused whole with no debit, and what it reserved is not handed to anyone else in this window.
4. Effects of the accepted subset are applied together, and exactly that subset is committed. A refused or skipped request debits nothing
   (D144). A request larger than the rate, or beyond what is left of it, is skipped with `SourceRateLimited` and not retried in the window.
5. A boundary with nothing to claim opens no window; a cast is a further application inside its beat.

Trace rows come out in application order. Requests that took part in the allocation fill the slots they occupy in the declaration order,
so a graph with no competition prints the same rows as the pool.

### Windows and the rate budget

A window id is `beat * SourceWindowsPerBeat + sequence`; the boundary application is the first of its beat, each cast evaluated in that beat
a further one (a cast acts in the boundary it is made in, D141). The ledger requires strictly increasing windows and gives each window a
fresh rate, which would let two casts in one boundary spend twice the budget. The adapter therefore runs a later application of a beat on a
ledger copy whose rate is the full rate minus what earlier applications of that beat reserved, and carries the committed state back, using
only public ledger calls. Reserved, not spent: claims that fail validation keep their share of the budget (D143 item 3). The budget used so
far in the beat is part of the saved state.

## Where it differs from the pool, on purpose

| Situation | Pool (default) | Ledger |
|---|---|---|
| Who is served first | declaration order, always | the cursor rotates after each allocation |
| A request fails the target-capacity check after energy was reserved | the energy stays available to the next request | the reservation is kept for this window; the next request does not get it |
| Rate | none | per boundary, shared by all applications of the boundary |
| Source destroyed | not possible | `Env.Loss`: before the application nothing is funded; inside the batch accepted effects stand; the remainder is reported to the world (`SourceReleased`), not credited to anyone |

Equal otherwise: the 39 scenarios GS01-GS39 run on an unbound ledger meet their pool expectations (a check re-runs them with the source
overridden). The pool still checks each request against the state left by the previous accepted one (OPEN-3 choice a); changing that
default is a decision for the owner and is not made here.

## Units

One mana unit is one ledger unit. `Mana` is the ledger balance as an `int` (it never exceeds the lab pool size, so the narrowing is safe);
the ledger's `long` is used only inside the adapter and for the window and released-energy counters.

## Snapshots

- Version 4 = version 3 (instances, cells with typed observations, thermal zones) plus a `source` block: connections in registration order, cursor, last window, alive, energy released to the
  world, and the beat and size of the rate budget already used. The balance is the existing `mana` field.
- Only a ledger model writes version 4 (always, even with no instances: the cursor cannot be rebuilt from the instances). Versions 1 to 3
  are written exactly as before by every other model.
- Version 5 (a changed body beyond the first three, DESIGN 3.7) carries the same block when a ledger wrote it, under the same rules.
- Version 6 (DESIGN 3.8, 10.1) from a ledger model carries the same `source` block. Absorbed mana reaches the ledger through the adapter's `Credit`, which carries the committed state onto a ledger with the larger balance; `MAO.SourceLedger` itself still has no refill.
- A pool model refuses version 4, and version 5 or 6 with a source block. A ledger model reads versions 1 to 3 by mapping them onto a fresh ledger: the saved balance, the
  consumers of the saved instances in order, the cursor at the start (D147: mechanical, no change of meaning, nothing replayed).
- Restore validates everything before touching anything: version/source-block agreement, the world connection first, unique and well-formed
  ids grouped by ascending instance, every consumer of every saved instance present in node order while the source lives, cursor in
  range, window not beyond the saved beat, no released energy on a living source, no balance on a dead one, the used rate within the rate.
  A refusal leaves the live model unchanged (checks LG-12, LG-13).
- The rate profile is a property of the model like the scheduler profile; it is not saved.

## Engineering bounds (temporary prototype choices)

The ledger has no disconnection, so a registered consumer stays registered after its instance ends. The model therefore refuses a cast
whole (`SourceLimit`, nothing changes) when it would exceed `MaxSourceConnections`, or when the beat has no window left. Disconnection
policy, reuse of consumer ids, and how a long-lived world keeps a bounded list are open (D143 leaves disconnection and generations open);
nothing here decides them.

## Not done, on purpose

Refill, source generations, several sources for one target, multi-source transactions, permissions between connections, player-safe trace
of allocation, partial actions, and the engine side. The Godot adapter is untouched and still uses the pool. The trace projection and
workbench text have no wording for the three new statuses yet, because no game path can reach them.

## Evidence

Scenarios GS40-GS51 and GS70 (ledger with thermal zones; `contracts/spell-graph/SCENARIOS.json`, format 3, `"source"` field) and the `LEDGER` section of `core/MAO.Core.Checks`
(`LedgerChecks.cs`): equivalence with the pool, intended divergence, conservation of energy over random runs, the rate bound, save and load
between any two operations, refused jumps, the 19 corrupt snapshots, migration of older versions (a version 3 save with a changed zone included), destruction, the bounds, and the composition with thermal zones and typed observations (LG-23 to LG-28).
