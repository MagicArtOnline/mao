# Magic Graph v1 — a minimal typed spell-graph for the prototype

Status: **PROPOSED prototype design. Not an approved decision and not a production contract.**
Written 2026-12-27 against baseline D01–D139 (GAME-DESIGN 1.76). Implemented in `core/MAO.Core` the same day (steps 1-8 of the plan; all 20 scenarios pass, no rule above had to change). Numbers are lab constants (AGENTS.md: keep prototype numbers separate from production
decisions).

How to read the citations. Every rule carries its source in brackets:

| Tag | Meaning |
|---|---|
| `[D47]` … | an **approved** decision (`plan/decisions/`) |
| `[SA03]`, `[K02]`, `[SA-T08]` … | a **proposed** paper contract in `plan/magics/` (not approved; GPT owns it) |
| `[code: MagicModel.Cast]` … | behaviour of the current C# model (`core/MAO.Core/MagicModel.cs`, mirrored in `magic_model.gd`) that this design keeps so the compatibility path reproduces today's results |
| `[PT-n]` | **prototype-temporary choice** where the plan is silent or open. Never an approved decision. Listed in section 12 |
| `OPEN-n` | an unresolved question with options and a recommended temporary choice (section 12) |

Related: [SCENARIOS.md](../../contracts/spell-graph/SCENARIOS.md) · [SCENARIOS.json](../../contracts/spell-graph/SCENARIOS.json) ·
[IMPLEMENTATION-PLAN.md](IMPLEMENTATION-PLAN.md).

---

## 1. Goal and scope

Replace the hardcoded recipe (`SpellAction { Heat, Push }`, 1–2 actions, no duplicates, `[code: MagicModel.Cast]`)
with **one typed graph** that every authoring route can emit: drawing, writing, wheel, shortcut `[D47][D134]`
and the World Lab recipe composer (Q/E toggles, insertion order `[game/README.md]`).
The graph adds **conditions** (`when`, `compare`) and **timing** (`wait`) so the starter grammar of
`[D60]` is expressible, without hardcoding more recipes.

### In scope
- Node kinds, ports, a small port type system with units.
- Validation, and rejection reasons.
- Evaluation on a **beat clock** with reaction on the next beat `[D49]`.
- Mana debit, atomic application per action, ordering `[D78–D83][D135]`.
- Versioned JSON serialization and snapshot interaction `[D76][D77][D16]`.

### Explicitly out of scope (do not infer these from this document)
- **No scheduler for concurrent sources.** One personal mana pool, instances processed in creation order.
  The cyclic queue of `[D81]`, rate budgets `[D82]`, sharing between several consumers, and several
  sources are not modelled. The ordering rule here is a placeholder (OPEN-3).
- **No editor UI** and no drawing/wheel/shortcut front end. The World Lab composer is adapted only
  through the compatibility path.
- **No balance numbers.** Costs (heat 2, push 1), energy (20), cap (200), pool (100), band edges and
  size bounds are the existing or lab-only constants, not game balance `[D137]` (small actions nearly free,
  big ones expensive: the real cost curve is undecided).
- No material model (G02, M01–M04), no real physics, no engine/adapter work, no networking, no multiplayer
  permissions, no counter-magic, no `harvest`/`light|sound|signal`/`shield` (learned actions, `[D65]`).
- `remember@1` stays reserved. Memory exists only as the `remember@2` / `recall@1` prototype of section 3.5 (OPEN-7).
- Repetition across beats exists only as `wait@2` (section 3.5, OPEN-5); there is no back-edge and no loop inside one beat.

---

## 2. Principles inherited from approved decisions

| Principle | Source | Consequence in this design |
|---|---|---|
| One typed graph for all creation routes; same graph, same behaviour | `[D47][D134][SA-T31]` | A single JSON format. UI differences never reach the core. |
| No loop inside one beat; repetition is spread over later beats | `[D47]` | Graphs are DAGs. Time only moves forward through `wait` and `done` edges. |
| Every world change is a transfer from a source; mana carries energy; push pushes back | `[D48][SA08]` | Actions debit the personal pool; push requires a valid reaction anchor `[code: reaction_valid]`. |
| Reaction to an event seen in beat *n* acts at earliest in beat *n+1*; instant defence only by pre-built shield | `[D49][K02][SA-T08]` | Effects of an action are readable by the graph only from the next beat (`done` edge). |
| Execution trace is always visible to the player; facts about the world come only from measurement | `[D50][K06]` | `read` is the only way world facts enter the graph. Result rows plus `when` decisions are the trace. |
| Core is independent of the engine and the only thing that mutates the world | `[D51]` | New types live in `MAO.Core`: no Godot, clock, filesystem, or NuGet dependency `[MAO.Core README]`. |
| Same-boundary actions check against shared opening state; the valid whole is committed together; no random order | `[D78]` | Ordering is by a saved, explicit key (section 8.3), never by file-load order. |
| Different times are not simultaneity | `[D80]` | A beat is a logical boundary; nothing is merged across beats. |
| Queue by saved configuration order | `[D81]` | Node declaration order is the saved configuration order. |
| An action with no partial contract is all-or-nothing; reservation is a claim on a window; unused rate does not accumulate | `[D82]` | Heat and push are atomic; a refused action debits nothing. |
| A pending request does not lock future energy | `[D83][SA06]` | `wait` reserves nothing; the debit is decided at the due beat. |
| Source lost earlier means no action; past effects are not undone | `[D73]` | A condition lost at due time rejects without debit; applied heat/impulse stay. |
| Valid parts happen even if a sibling part is invalid; sometimes a visible flop | `[D135]` | Sibling branches are independent (section 8.5). The flop is out of scope (OPEN-9). |
| Recipe, version and live instance are three different things | `[D16]` | Graph definition (immutable, versioned) vs instance (state). |
| Save restores committed state with no double event; replaced version needs explicit memory mapping | `[D76][D77]` | Snapshot carries pending activations; unsupported versions go dormant (section 10). |
| Starter-10: find, read, compare, when, remember, wait, channel, push, heat, anchor; 13 total, the action vocabulary must be easy to change | `[D64][D65][D60]` | Node registry is data-driven; kinds carry `@version`. |

---

## 3. Node model

A **graph** is `{schema, nodes[], edges[]}`. A **node** is `{id, kind, params?}` where `kind` is
`name@version` (for example `heat@1`). Ports are fixed per kind. The **order of the `nodes` array is
semantically meaningful** (section 8.3) `[D81][PT-1]`.

### 3.1 Kinds (v1 registry)

| Kind | Role | Params | Inputs | Outputs | Source of the role |
|---|---|---|---|---|---|
| `start@1` | entry: fires once when the instance is created | – | – | `out: flow` | `[PT-2]` — an implementation entry point, not one of the 13 actions |
| `const@1` | literal value | `type` (`temperature`\|`duration`), `value` (int) | – | `value: <type>` | `[SA §2]` "inserting constants is part of the composition interface, not action 14–16" |
| `find@1` | choose a target | `id?` (string) | – | `target: target` | `[SA01]` default: one explicitly chosen target; `id` omitted = the cast context target `[code: targetId]` |
| `read@1` | measure a property | `property` (`temperature`) | `target: target` | `obs: obs.temperature` | `[SA02][D67][D41]` coarse touch sensing; returns a typed observation |
| `compare@1` | evaluate a condition | `op` (`lt`\|`le`\|`gt`\|`ge`) | `lhs: obs.temperature`, `rhs: temperature` | `result: condition` | `[SA03]` tri-state yes/no/unknown over a range |
| `when@1` | gate a branch | – | `in: flow`, `cond: condition` | `yes`, `no`, `unknown`: `flow` | `[SA04][D60]` |
| `wait@1` | delay | `beats` (int 1..10) | `in: flow` | `out: flow` | `[SA06][D60]` |
| `heat@1` | transfer heat | – | `in: flow`, `target: target`, `route?: route` | `done: flow` | `[SA09][D41]` + `[code: Apply Heat]` |
| `push@1` | transfer momentum with reaction | – | `in: flow`, `target: target`, `anchor?: anchor`, `route?: route` | `done: flow` | `[SA08][D48]` + `[code: Apply Push]` |
| `channel@1` | name the funding route | `source` (`personal`) | – | `route: route` | `[SA07][D71]` only the personal pool exists in v1 |
| `anchor@1` | reaction frame | – | – | `anchor: anchor` | `[SA10][D74]` |
| `remember@1` | store a value across beats | `cell` | `in: flow`, `value: T` | `stored: T` | `[SA05]` — **reserved**, rejected as `ReservedNodeKind` (still, after `remember@2` exists) |
| `wait@2` | delay, repeating | `beats` (1..10), `repeat` (1..16) | `in: flow` | `out: flow` | `[SA06][D47]` — OPEN-5, section 3.5 |
| `remember@2` | store an observation in a named cell | `cell` | `in: flow`, `value: obs.temperature` | `done: flow` | `[SA05][SA-T09][SA-T10]` — OPEN-7, section 3.5 |
| `recall@1` | read a committed cell | `cell` | – | `obs: obs.temperature` | `[SA05]` — data node, pulled; OPEN-7 |
| `read@2` | measure, typed | `property` (`temperature`) | `target: target` | `obs: obs.temperature` | `[D145]` same touch read and band table as `read@1`; the observation also states its zone, method, sample boundary, validity and, when unknown, why. Section 3.6 |
| `recall@2` | read a committed cell, typed | `cell` | – | `obs: obs.temperature` | `[D145][D141]` as `recall@1`, keeps the typed details and is unknown once older than its validity. Section 3.6 |

`find`, `read`, `compare`, `const`, `channel`, `anchor` are **data nodes**: they have no `flow` ports and are
**pulled** (evaluated lazily) by whichever flow node needs them, against the committed state of the beat
that node fires in. `when`, `wait`, `heat`, `push`, `start` are **flow nodes**.

Why this split: `[SA §4]` step 2 "read the committed state S_n; inference works on observations, not
hidden values", and `[K02]` "measure and infer in S_n, apply at the next boundary".

### 3.2 What the starter-10 map to

| Starter action `[D65]` | Node | Note |
|---|---|---|
| find | `find` | explicit single target only (`[SA01]`: several candidates never auto-chosen) |
| read | `read` | touch, coarse; no contact means no observation (`absent`) |
| compare | `compare` | |
| when | `when` | |
| remember | `remember` | `remember@1` reserved; `remember@2` + `recall@1` are the temporary prototype of section 3.5 (OPEN-7) |
| wait | `wait` | `wait@1` once; `wait@2` repeats (section 3.5, OPEN-5) |
| channel | `channel` | trivial: the personal pool is the only legal source |
| push | `push` | |
| heat | `heat` | |
| anchor | `anchor` | valid iff the adapter reports a valid reaction anchor |

Not in the registry: `harvest`, `reap`, `shield` (discoveries, `[D65]`); the registry is data so they can be added
without changing the evaluator `[D64]` ("add, remove and merge actions easily").

### 3.3 Cost and effect constants (current code, lab-only)

`HeatCost 2`, `PushCost 1`, `HeatEnergy 20`, temperature delta = `HeatEnergy / HeatCapacity` (integer
division), `MaxTemperature 200`, `PushImpulse 3.0`, pool `100` `[code: MagicModel consts]`. They are
properties of the node kind in v1, **not ports** (no amount input). Typed amount ports (`energy`, `impulse`)
are deferred (section 4.2).

### 3.4 Reserved and unknown

A kind version that exists in the plan but is not executable (`remember@1`) is `ReservedNodeKind`. A name not in
the registry is `UnknownNodeKind`. A known name with another version is `UnknownNodeVersion`.

### 3.5 Repeat and memory (prototype step 9; OPEN-5, OPEN-7; temporary choices, not decisions)

The first loop that lets a graph **repeat and remember**, so that a "keep the stone warm" controller (read, compare against a band,
heat, wait, repeat) is data on the beat clock. Everything here is a **temporary prototype choice**; it can be removed by dropping the
three registry entries and the snapshot version 3 branch.

**`wait@2`** (OPEN-5, option (a) with a bound). Params `beats` 1..10 and `repeat` 1..16. One activation starts a chain: `out` fires
`repeat` times, the first `beats` beats after the activation and then every `beats` beats, never in the activating beat
`[SA06][D47]`. A tick is a pending delivery to the wait's own `in` carrying `left`, the number of firings still to come after it;
when it is due the node fires `out` in that beat and schedules the next tick `beats` later while `left > 0`. Consequences:
- Everything downstream is re-evaluated against the committed state of the beat it fires in; checks (contact, mana, target) are
  redone at each tick `[D73][SA06]`. There is no back-edge, so the graph stays acyclic `[D47]`.
- A tick does not cancel on a refused action: a pending request holds no mana `[D83]`; a refused heat is a row and the next tick still
  comes. The loop is bounded by `repeat`, so a starved loop ends by itself.
- A jump in time is not replayed: if the clock is advanced past several ticks, one tick fires at the new beat and the next is
  scheduled from it `[D76]` (GS22).
- `wait@1` refuses a `repeat` param (`BadParam`) rather than ignore it. `wait@1` behaviour is untouched.
- Bounds (lab constants `[PT-6]`): `repeat` <= 16; the product of `repeat` along any path <= 16 (`TooManyRepeats`). Parallel waits
  multiply nothing. The 4-instance bound is unchanged, and a repeating wait never creates instances `[SA06]` "no multiplied instances".

**`remember@2` / `recall@1`** (OPEN-7). A cell is local to one instance and holds one **observation**: coarse band, range and the beat
it was taken (`[SA05]`: "typed value including source and time of observation"; `[D67]` never the exact value). A graph names at most
4 distinct cells (`TooManyCells`); a cell name follows the id syntax.
- `remember@2` has `in: flow`, `value: obs.temperature` and `done: flow`. The value is read in the plan phase (against S_n); the write is
  a request in the apply phase and **commits after every read of the beat** (`[SA-T09]`: readers see the committed value first, the new
  one is available after application). Its row is `Applied` with cost 0; `done` fires at beat + 1 like an action's.
- Two writers to the **same cell of one instance in one beat** are both refused, `MemoryConflict`, nothing is committed, no
  "last one wins" `[SA-T10][SA05]`. Independent branches still run `[D135]`.
- `recall@1` is a data node: the committed observation, or `absent` for a cell never written. `absent` makes `compare` `unknown`,
  never 0 `[SA05][SA03]`. A reading taken without contact is remembered as `absent`.
- Remembered data is an old observation, not a sensor: a decision two beats later sees the old band (GS23).
- Cells are saved in snapshot version 3 and never shared between instances or restored by guesswork `[D76][D77]`. Memory costs no mana
  (`[SA05]`: grammar without transfer work); size and rate are the bounds above.
- Typing choice: the cell holds `obs.temperature` rather than a bare number, so `recall` feeds `compare.lhs` directly with no new
  type, and a latch (remember the last reading, branch on it later) gives the hysteresis the Warmstone controller needs (GS21).
  `remember@1`'s old signature (`value: temperature`) stays reserved, unchanged.

Not done: remembering other value types, counters or arithmetic, a cell read by a graph other than its own, an explicit initial value
other than "absent", memory limits derived from the plan (`[SA §6]` leaves them open).

### 3.6 Thermal zones and typed observations (D145; temporary prototype choices)

D145 approved a first thermal slice: a heat acts on **one supported thermal zone** of a body reachable by contact (never "the whole pot", and nothing
is inferred from the temperature of a shell to the inside), the heater hands over an **energy dose H** (change of temperature is H / C for that
zone's capacity C, in lab units: no calibration and no choice of unit), and a read returns **a typical range with its provenance**, never a
hidden exact number. This section is the lab's smallest version of that. Every number is a lab profile in `Tunables.cs`.

- **Zones.** `potside` (capacity 3), `potbase` (6) and `water` (12) are ordinary target ids next to the three bodies. They start at the
  initial temperature and are recorded in the model only once a heat has changed them, so a model that never uses a zone is unchanged. A
  heat on `potside` leaves `potbase` and `water` where they were (GS64). `water` is the interior of the vessel: it cannot be reached by
  touch, so it cannot be heated (`ZoneNotAccessible`, no debit, GS65) and a read of it is unknown (GS62). Zones are not movable.
  Capacity differs per target, so one dose gives a different change per target (GS60); a heat that would pass the cap is still
  `ThermalLimit` and pays nothing (D145: shortage of capacity is not a debit; GS65).
- **`read@2`** takes the legacy touch read and its band table (`cold`, `warm`, `hot`) and adds: the zone (`region`), the method
  (`touch.band3`), the sample boundary and the validity (`ObservationValidBeats`, 3 boundaries). It is unknown, with a named reason, when there is no
  contact (`NoContact`), no such target (`NoSuchTarget`) or an interior zone (`NotAccessible`). A threshold inside the range makes `compare`
  unknown, one outside it decides (GS61); a repeated look does not hide a shared error, because the table is the method. `read@1` is unchanged.
- **`recall@2`** returns the stored typed observation with its **original** sample boundary. When more boundaries than its validity have passed
  it is unknown (`Stale`), and a cell never written is unknown (`NeverObserved`): the old range is not offered as a current one (D141, GS63).
  Applied to a cell a legacy `read@1` wrote, it states no method (`unspecified`) and uses the same lab validity.
- **Same type for the graph and the screen.** The graph compares the observation; the trace holds the same observation; the safe trace
  shows `observed.band`, `observed.range`, and for a typed one `observed.region`, `observed.method`, `observed.sampledAt`, `observed.validFor`
  and, when unknown, `observed.unknownBecause` in plain words (`TraceProjection.UnknownBecause`, one table for every view). The bridge and
  the workbench print those fields; they hold no rule of their own.
- **Snapshot.** Changed zones are saved in a `zones` section of **snapshot version 3 only** (a build that reads version 1 or 2 never silently
  drops one: a zone in an older version is refused). A typed cell adds the flat keys `region`, `method`, `valid_for`, `reason` to the cell
  (the cell is version 3 already); a legacy cell has none. A graph that uses neither writes the same bytes as before.
- **Prototype choices, not decided by D145** (it leaves them open): which zones exist and their capacities; the validity length; the method
  name; that the interior of a vessel is a separate zone that touch cannot reach; whether a zone is a segment, a volume or a surface; the
  `generation` field of the semantic observation (the lab has no replaced bodies, so it is not modelled); the conversion from mana to H
  (the lab still debits a fixed cost and hands over a fixed H); the loss target. Cooling by a negative H is not available (D145).

### 3.7 Lab bodies (temporary prototype choices)

What a spell can act on besides the zones is one table, `LabBodies.cs`: id, heat capacity, movable. The rules know nothing else about a body;
its mass, shape, material and place belong to the scene (`game/scripts/lab_objects.gd`), and a test holds the two tables together.

| Bodies | Movable | Why they exist |
|---|---|---|
| `amber`, `slate`, `bench` | yes, yes, no | the original three; ids and numbers unchanged, in every snapshot version |
| `crate` (5), `barrel` (2), `log` (3), `bucket` (2), `sack`, `jar`, `lantern` | yes | things a player aims at first, of different material and mass |
| `pebble`, `cobble`, `boulder` | yes | one material in three sizes |
| `wall` (the whole hut), `rock`, `post`, `hearth`, `mast`, `bridge`, `woodpile`, `shelter`, `gauge`, `rail` (2), `pole` (3), `outcrop` (10) | no | fixed things: a heat works, a push is `InvalidMovementOrReaction` without debit |

- **Things of a kind** share one row with a count. The first has the plain id, the others `crate_2`, `crate_3` and so on; each is a body of its own.
- **One lump.** A body has one temperature. That is honest for an empty, closed or solid thing; a vessel whose side, base and content must
  differ is a set of zones (3.6), so the lab's `jar` and `barrel` are empty and stoppered and are **not** the pot of 3.6.
- **Numbers.** Every capacity is a temporary lab value in `Tunables.cs`, chosen only so that small things warm faster than big ones and one
  heat changes every body by at least one degree. None is balance, and none is approved.
- **Impulse.** A push hands every body the same impulse; that a light one flies further is ordinary physics in the scene, not a rule here.
- **Snapshot.** `targets` stays exactly the first three. A changed newer body is saved in `bodies`, which exists in **version 5 only** (10.1).
  To add a body: a row in the table (or a higher count), its capacity, a row in the scene table. No new snapshot version, because an absent body is an untouched one.

### 3.8 Mana from the world: absorbing and training (temporary prototype choices)

A living character takes mana from the world all the time, slowly `[D112][D117]`; a strong place gives much more `[D118]`; a place fills
the store, breathing and concentration make the store itself a little larger, and neither replaces levels `[D121]`. The rules are in
`Absorption.cs`, the kinds of place in `ManaPlaces.cs` (one row each), every number in `Tunables.cs`. **All numbers here are lab values, none is approved.**

- **Ticks and grains.** The caller calls `Absorb(place, reach, posture, steadyBreath)` once per tick; the core has no clock and gives nothing
  for time it was not told of `[D33][D59]`. A mana is `GrainsPerMana` grains, so slow rates stay whole numbers. The tick is not the beat of
  running spells (section 7).
- **Accounted for.** Every grain is taken from a named place, and `taken` keeps the total for each: opening store + taken - spent = store, to
  the grain. Only what fits is taken, so nothing overflows and nothing is owed. It is a source, never the return of a cast `[D72]`.
- **Posture.** `Moving` (also working and casting), `Resting` (standing still) and `Focused` (sitting and breathing) multiply the rate. Whether
  a fight should lower it is open.
- **Reach.** How much of a place is felt here, in percent, so a place fades out to open ground instead of ending at a line.
- **Training.** Concentration deepens while it is kept, faster with a steady breath; at the bottom every tick trains, and each further mana of
  capacity costs more `[D63]`, up to a cap. A breath is only a shorter way to the same depth: sitting still arrives too. A mistake costs nothing.
- **A strong place has no store of its own yet**: it cannot be emptied, and it carries no risk. Both are open.
- **The ledger** (8.7) has no refill and is not changed: its adapter carries the committed state onto a ledger with the larger balance. A
  destroyed source takes nothing in.

### 3.9 Things, the bag and what lies about (temporary prototype choices)

`Belongings` (`core/MAO.Core/Items/`) holds everything that can be carried. A thing is in one place at a time: in the bag, or loose or rooted
in the world. `ItemKinds` is the one table of kinds: material, weight, number to a place, heat capacity, category and real uses. All its
numbers are lab values; one unit of earth stands for a whole dug cell and weighs far too little.

- **Temperature goes along.** A lot in the bag keeps the sum of its temperatures. Splitting and joining only move that sum; lots of a
  kind join by themselves when they feel alike (bands of 4.3) and become equally warm when the player joins them.
- **In the world a thing is a target** like any body: `heat` works on all, `push` on what is not rooted. The magic model owns its temperature;
  the model's snapshot does not mention it (`Belongings` saves it), so the snapshot versions of section 10 are unchanged. A running
  spell whose thing was picked up finds no target.
- **Accounts.** For each kind the number that must exist is kept: what lay there at the start, plus what was dug, less what was filled in or
  used up. A save that does not add up is taken as it is and the difference is told (`Unexplained`), never repaired in silence.
- **The bag** is limited by weight. Digging never fails for a full bag: what no longer fits lies beside as a heap. A bag from an older save may be
  heavier than the limit; it keeps all of it and takes nothing more.
- **A splinter** of the meteor shard holds a fixed amount of mana. Drawing it is a transfer (D48): all of it or none, and an empty splinter is
  left. There are three in the lab and nothing grows back.
- **An unknown or impossible row of a save** stays in the bag as an unknown thing, word for word, so a version that knows it can read it again.

### 3.10 Experience and level (temporary prototype choices)

A character learns from what it does for the first time, and grows a level with enough of it `[D61][D62][D66]`. The rules are in `Growth.cs`, the kinds
of deed in `DeedKinds.cs` (one row each), every number in `Tunables.cs`. **All numbers here are lab values, none is approved.**

- **Deeds.** The caller tells the core what was done: `Learn(kind, subject, when, where)`, for example `heat` with `stone`. It tells only what took
  place, never a refused cast. The moment and the land are kept for the player's own list and never read by a rule; the core has no clock.
- **Variety.** Each pair of kind and subject counts for itself. The first time gives the kind's full experience, each further time half of the
  time before, down to nothing. A land and a strong place are found once.
- **One truth.** Only the deeds are state. Experience, level and what the level adds follow from them, so a save cannot claim more.
- **Level.** Each level costs more than the one before and there is no last one. It never goes down and locks no magic and no knowledge.
- **What it gives.** Only the mana store grows, by a share of itself for each level. The store gets larger, not fuller: the new room is filled by
  absorbing. Health, stamina and agility do not exist in the lab, so nothing pretends to raise them.
- **Beside training** (3.8). The store is `MaxMana` + levels + training. Training keeps its own cost and its own cap, and neither reads the other.

---

## 4. Port type system

### 4.1 Types

| Type | Meaning | Unit | Source |
|---|---|---|---|
| `flow` | an activation, carries no value | – | `[D47]` control edges |
| `target` | a world entity id (or `absent`) | – | `[SA §2]` target: identity, not a live position, not a path |
| `obs.temperature` | an observation: `{band, lo, hi}` plus `absent` | Θ (world temperature unit, int) | `[D67][SA02]`; band table is `[PT-3]` |
| `temperature` | a literal temperature | Θ (int) | `[K01]` "world units Θ; not a real physical unit" |
| `duration` | a literal count of beats | beats | `[K01]` Duration ≠ WorldInstant |
| `condition` | `yes` \| `no` \| `unknown` | – | `[SA03]`; `unknown ≠ no` |
| `anchor` | a valid-or-not reaction frame | – | `[SA10][D74]` |
| `route` | a funding route (v1: personal pool) | – | `[SA07]` |

Reserved for later, not usable in v1: `energy` (U), `impulse`, `direction`, `observation` of other properties,
`power`. They exist so typed amount ports can be added with a version bump rather than a rewrite `[K01]`.

### 4.2 Rules

1. **No implicit conversion.** `temperature ≠ duration ≠ energy`. Mismatch is `TypeMismatch`
   `[SA §2][SA-T06]`. The compare node's `rhs` is a *temperature*, so a `duration` constant is refused.
2. **An observation is not the truth.** `read` never exposes the exact value; a range and a band `[D67]`.
   `compare` over a range is `yes` only if every value in the range satisfies, `no` only if none does, otherwise
   `unknown` `[SA03][SA-T05]`. A missing operand is `unknown`, never `0` `[SA03][K04]`.
3. **`absent` is a value, not a type.** Any data output may be `absent` (target not found, no contact). `compare`
   with `absent` yields `unknown`; an action with `absent` target yields `NoTarget` `[code: NoTarget]`.
4. **`unknown` does not choose `no`.** `when` has three outputs; an unwired output simply does nothing
   `[SA04]` ("unknown does not activate the no-branch automatically").
5. **A band is not a measurement of the whole body.** v1 only has surface/touch temperature of one target;
   no claim about interior (`[SA02]` pot-wall example, G02 open).

### 4.3 Observation bands (prototype-temporary, OPEN-1)

`cold [0,49]`, `warm [50,99]`, `hot [100,200]`. This is the "coarse temperature reading" of `[D41][D65]`.
The mapping from true temperature to band, calibration and uncertainty curves belong to G01 and are open
(`[OPEN-CONTRACTS G01]`). The prototype fixes a table so scenarios are reproducible. A band edge never moves
without a version bump of `read`.

---

## 5. Edge rules

An edge is `{from: "node.port", to: "node.port"}`, from an **output** to an **input**.

1. Both endpoints must exist (`DanglingEdge`, `UnknownPort`).
2. Types must be **identical** (`TypeMismatch`). `flow` only to `flow`.
3. **Each input has at most one incoming edge** (`MultipleInputs`) `[PT-4]`. This forbids implicit OR-joins and
   "last writer wins" ambiguity (`[SA05][SA-T10]` forbid "last by file order").
   Consequence: a cycle can only be an isolated ring; it is also rejected as `Cycle` (rule 5).
4. **An output may fan out** to any number of inputs. A `flow` fan-out is a parallel branch (Heat and Push from
   one `start`); a data fan-out shares one evaluation of the pull within a beat.
5. The whole graph must be acyclic over **all** edges `[D47]`.
6. All required inputs are connected (`MissingInput`). Optional: `route`, `anchor`; when absent, the implicit
   default is the personal pool and the adapter's reaction anchor `[PT-5]`.
7. Exactly one `start` node (`StartCount`) `[PT-2]`.
8. Unreachable nodes are allowed (they never fire). A linter may warn; the core does not.

---

## 6. Validation

Validation is a pure function `Validate(graph) -> ok | (reason, nodeOrEdge)`. It never mutates anything and
**runs before any cast counter or mana is touched**, as `InvalidRecipe` does today `[code: Cast]`.
It returns the **first** failing check in this fixed order, so results are deterministic and portable:

| # | Check | Reason code | Source |
|---|---|---|---|
| 1 | `schema` is `mao.spellgraph/1` | `UnknownSchema` | `[D16][D77]` |
| 2 | `nodes`/`edges` present and well-typed | `Malformed` | `[code: null recipe]` |
| 3 | node count ≤ 24 | `TooManyNodes` | `[code: size bound]`, `[PT-6]` |
| 4 | edge count ≤ 48 | `TooManyEdges` | `[PT-6]` |
| 5 | ids match `[a-z][a-z0-9_]{0,15}` and are unique | `BadNodeId`, `DuplicateNodeId` | `[PT-7]` |
| 6 | kind is registered | `UnknownNodeKind` | `[code: UnknownAction]` |
| 7 | version is supported | `UnknownNodeVersion` | `[D16][D77]` |
| 8 | kind is not reserved | `ReservedNodeKind` | `[SA05]` |
| 9 | params valid (wait 1..10, op in set, etc.) | `BadParam` | `[SA06]` "zero or negative duration is not a loop: invalid connection" |
| 10 | exactly one `start` | `StartCount` | `[PT-2]` |
| 11 | edge endpoints exist; ports exist; direction right | `DanglingEdge`, `UnknownPort` | `[K01]` |
| 12 | one edge per input | `MultipleInputs` | `[PT-4]` |
| 13 | port types equal | `TypeMismatch` | `[SA §2]` |
| 14 | required inputs connected | `MissingInput` | `[SA-T24]` |
| 15 | acyclic | `Cycle` | `[D47]` |
| 16 | longest path ≤ 12 nodes | `TooDeep` | `[PT-6]` |
| 17 | product of `repeat` along any path ≤ 16 | `TooManyRepeats` | `[PT-6]`, OPEN-5 |

Checks 9a/9b sit directly after check 9 (so a malformed value stays `BadParam`): 9a a well-formed `repeat` above 16 is `TooManyRepeats`;
9b more than 4 distinct cells is `TooManyCells`. Check 8 is per version: `remember@1` is reserved, `remember@2` is not.

Check 4a sits between 4 and 5 (**content bounds**, temporary prototype choices, issue 21): at most 8 params per node (`TooManyParams`);
a schema, node id, kind, param key, string param value or edge endpoint longer than 64 UTF-16 units (`TextTooLong`); a param value that
is not null, string, integer or boolean, or a string with a lone surrogate (`BadParam`). It runs before the kind checks so a graph of a kind
this build does not know is bounded like any other, and so every graph the validator accepts survives JSON save and load with the same
verdict and text. `Where` is cut to 80 characters. The two new reasons sit at the end of `GraphReason`; existing numbers are unchanged.

Bounds (`24/48/12`, wait ≤ 10, 4 active instances) are lab constants chosen to keep every evaluation
trivially bounded `[D52]` ("no effect is silently dropped": a refused graph says why). They are **not**
memory/branch limits from the plan, which are open (`[SA §6]`: "memory limits, branch counts, resolution").

**A graph is rejected whole.** There is no partial acceptance of a malformed graph. This is the graph-level
sibling of `[code: InvalidRecipe]`. It differs from `[D135]` (valid parts happen) deliberately: D135 is about
combinations that are valid in structure but not in the world (immovable bench, no mana); a graph that cannot
be identified as a legal boundary is not run by guesswork `[SA §4 step 1]`. See OPEN-9 for the
`[EM05]`/`[FND04]` proposal that would allow an independent valid sub-graph.

A rejected graph returns one row `{node: null, status: "GraphInvalid", reason}`, **does not increment
`CastCount`, debits nothing, creates no instance** `[code: InvalidRecipe]`.

---

## 7. Instances and the beat clock

### 7.1 Definition vs instance `[D16]`

- **Graph definition**: immutable JSON, identified by `schema` and per-node versions.
- **Instance**: `{id, graph, context{target}, status, pending[]}`. `status`: `active`, `done`, `dormant`.
- The model holds `beat` (int ≥ 0), `nextInstanceId`, and ≤ 4 active instances `[PT-6]`.

### 7.2 The clock

`beat` is a logical counter owned by the core `[D51]`. Its length in real time is **not** a core concern
(beat length is open: `[D80]`, G04). The core never reads a clock. The adapter calls `Advance(beat)` and
supplies the world facts it owns:

```
Env { contact: bool, reaction_valid: bool }   // supplied per call, never stored in the core
```

This is exactly the `contact`/`reactionValid` arguments of `Cast` today, but supplied **at every beat**, because
the check must be redone when the beat arrives `[D73][SA06 "check source/dependencies again at the continuation"]`.
Env is not part of a snapshot (it is a world fact, not spell state `[D76]`).

### 7.3 One beat, for one instance

> 7.3 and 7.4 describe the legacy same-boundary profile. The default profile since 2026-12-28 differs from it exactly as 7.5 says.

For beat *n* the evaluator does, in this order:

1. **Collect activations** of flow inputs: `start.out` targets (only at creation), plus all `pending`
   deliveries with `due ≤ n`.
2. **Plan** (read phase, against committed state S_n): visit activated flow nodes in topological order,
   ties broken by node declaration index.
   - `when`: pull `cond` (pulling `read`/`compare`/`find`/`const` against S_n), record the decision in the trace,
     activate the targets of exactly one of `yes`/`no`/`unknown`, **in this same beat** (conditions are
     grammar, not physics `[D60]`).
   - `wait`: schedule a delivery to each target of `out` at `n + beats` (never the same beat) `[SA06][D47]`.
   - `heat`/`push`: append a **request**.
3. **Apply** (write phase): process the requests in **declaration order** (section 8.3). Each is checked and,
   if valid, debited and applied atomically (section 8.2).
4. For every **applied** action, schedule its `done` targets at `n + 1` `[D49]`.
5. If the instance has no pending deliveries it becomes `done`.

Effects of step 3 are invisible to step 2 of the same beat (reads see S_n) and reach the graph only through
`done` at the next beat. That single rule is how `[D49]` "reaction no earlier than next beat" is enforced
structurally, with no special case.

### 7.4 Creating an instance (the Cast path)

`Spawn(graph, context, env)`:
`Validate` → `CounterLimit` check → active-instance bound → `CastCount++` → create instance → evaluate beat *n* for
**that instance only**, return its rows. The order *validate, then counter* and "count increments before
apply, even if every branch is later refused" are `[code: Cast]`.

`Advance(beat, env)`: sets `beat`, then for **all** active instances does steps 1–2 (plan), then applies all
requests in `(instance id, declaration index)` order. Planning all before applying any is the minimum shape
of `[D78]` "shared opening state"; across several instances it is a placeholder (OPEN-3).

---

### 7.5 Boundary scheduler and execution units (issue 46; D141, D144, D147)

The core can run under one of two named lab profiles, chosen when the model is built (`SchedulerProfile`; a snapshot does not carry it).
`Boundary1` follows the approved records and is the **default** of `new MagicModel()` and of every path built on it (the game bridge, the
editor, the workbench, the lab) since the owner's decision of 2026-12-28. `LegacySameBoundary` is the behaviour described in 7.3 and 7.4
above (a decision from a reading acts in the same boundary; `Advance` may jump); it is reached only by asking for it,
`new MagicModel(SchedulerProfile.LegacySameBoundary)`, and used for exactly three things: the legacy golden (4480 rows, equal under both
profiles because a direct cast senses nothing), the GDScript parity runner (the frozen reference model has the old semantics, so its C#
side is pinned explicitly), and the scenarios GS01-GS30, which keep their same-boundary expectations. Eight of those contradict the
approved records (GS03, 04, 08, 21, 22, 25, 26, 28: a same-boundary reaction, or a jump of one hundred boundaries); they were not edited.
Each is superseded by a boundary/1 successor with an `R` suffix (GS03R and so on) whose expectations are derived from D141 and D147, and the
checks assert both halves: exactly those eight fail when GS01-GS30 run under `Boundary1`, and every successor fails when forced back to the
legacy profile. `Boundary1` follows the approved records:

- **Decision timing (D141).** A `when` whose condition is a fresh `read` makes its decision at boundary *n* and requests the action it
  selects for *n*+1, as a pending delivery. Nothing is reserved while it waits (D83), nothing is measured again, and the action's own
  source, contact and path are checked when it executes. An initiated press (`start` reaching an action directly, or after a `wait`)
  keeps the first eligible boundary. A `when` that only recalls a cell committed at an earlier boundary is not new sensing and acts in
  the same boundary.
- **Execution units (D144).** The unit is one action node with its own input, source, target and time (`heat`, `push`, a `remember` write);
  its dependents are the nodes reachable from its outputs, and a unit that did not apply (refused, not requested) gives its
  `done` dependents nothing. A defect that stays inside one node (`BadParam`, `TypeMismatch` on its input, `MissingInput`) refuses that
  node and everything downstream of it and is reported as a `GraphInvalid` row with the node's id and as `RejectedBranches`; the remaining
  closure is cast and is what a snapshot saves. A defect of the envelope (schema, shape, bounds, ids, kinds and versions, edges, cycle,
  depth, repeats) refuses the whole graph with the same reason as before, with no count and no debit. A graph whose eligible part has no
  unit that does anything is refused whole.
- **Time (D147).** `Advance` accepts only the next boundary. A jump, a boundary already reached, or one past the limit returns a status
  (`NotConsecutive`, `NotForward`, `BeyondLimit` on `GraphTrace.Status`) and changes nothing, so a catch-up cannot burst or double-apply.

Consequences worth knowing, all derived from the rules above and visible in GS21R: a reading made while an earlier reaction is still
pending does not see it (the controller can ask twice from one stale reading); a `remember` fed by a read stores the reading of the
boundary in which it executes; a looping controller finishes one boundary after its last tick. Whether a `remember` should keep the value
read at the decision boundary instead is not settled by the records and stays open (section 14).

## 8. Mana, atomicity, ordering, rejection

### 8.1 Rejection reasons (carry-over)

| Today (`CastStatus`) | In the graph model | Debit? | Source |
|---|---|---|---|
| `Applied` | `Applied` | yes | `[code]` |
| `InvalidRecipe` | `GraphInvalid` + `reason` (section 6) | never | `[code]` |
| `UnknownAction` | `GraphInvalid/UnknownNodeKind` (build time); kept for legacy adapters | never | `[code]` |
| `NoTarget` | `NoTarget` (target `absent` or id not in world) | never | `[code]` |
| `OutOfContact` | `OutOfContact` (`env.contact == false` at the beat the node fires) | never | `[code]` |
| `InvalidMovementOrReaction` | same (push on immovable, or anchor invalid) | never | `[code][D48]` |
| `ThermalLimit` | same | never | `[code]` |
| `InsufficientMana` | same | never | `[code][D82]` |
| `CounterLimit` | same | never | `[code]` |
| – | `TooManyInstances` (new) | never | `[PT-6]` |

### 8.2 The per-action check order (unchanged, because results must match)

For `heat` / `push`, in this order, first failure wins `[code: Apply]`:

1. target present in the world else `NoTarget`
2. `env.contact` else `OutOfContact`
3. push only: target movable and reaction anchor valid, else `InvalidMovementOrReaction`
4. heat only: `temperature + HeatEnergy / capacity ≤ MaxTemperature`, else `ThermalLimit`
5. `Mana ≥ cost`, else `InsufficientMana`
6. **commit**: `Mana -= cost`; apply the effect; emit `{cost, heat_energy | impulse}`

An action is **atomic**: no partial heat, no partial debit `[D82]`. A refused action never debits and never
produces a physical intent. The adapter applies each accepted physical intent exactly once `[MagicModel doc]`.

### 8.3 Ordering `[D78][D81][PT-1]`

Requests within an instance are processed in the **order of the `nodes` array** (declaration index), never by
edge order, hash order, or load order. This is the "saved configuration order" of `[D81]` and reproduces the
current "execution order = recipe order" (`[game README]` "insertion order determines execution").
Consequence under scarcity: with 2 mana, `[heat, push]` applies heat and refuses push; `[push, heat]` applies
push and refuses heat (heat needs 2, 1 left) — scenarios GS12/GS13. The editor shows and edits this order explicitly (12.1). This is the same skip-and-continue
behaviour as the existing check "funded independent push succeeds despite heat failure".

### 8.4 Mana across beats `[D72][D83]`

- No reservation in v1. A request is validated and debited **at its due beat**, against the current pool.
  A pending `wait` holds no mana `[D83][SA06]`.
- Unused energy does not accumulate `[D82]`; nothing refunds a cancelled/rejected action (nothing was debited)
  and nothing refunds an applied one `[D72]`.
- Applied effects stay if later nodes fail or the instance goes dormant `[D73]`.

### 8.5 Independence of sibling branches `[D135][code]`

A refused action does not stop sibling actions. A refused action **does not fire its `done` edge**, so its
dependants are skipped (`[SA-T24]` "find failed, push needing it is skipped; an independent valid branch can run").
No rollback of anything already applied `[SA §4 step 5]`.

### 8.6 Trace `[D50]`

Rows already used by the scenarios: one row per action (`node`, `status`, `cost`, effect) plus one decision
entry per `when` (`yes|no|unknown`). `read` observations are part of the trace in a later step (the plan
requires measurement, condition, request, cost and result be shown `[K06]`); the exact UI is out of scope.

### 8.7 The source ledger behind the mana (issues 36 and 47; D143, D144, D147; opt-in)

`MagicModel` can be constructed with a ledger `SourceProfile`; the default is the pool and nothing in 8.1-8.6 changes for it. With a ledger,
one boundary application makes one reservation for all its heat and push requests in the ledger's visible allocation order (the cursor rotates),
validates each against the target's remaining capacity in that order, and commits exactly the accepted subset; a refused request debits nothing and
its reservation is not given to another request. The rate is shared by all applications of a boundary. Snapshots of such a model are version 4.
All numbers are lab profiles in `Tunables.cs`. Details, equivalence conditions, units and prototype choices: [SOURCE-SEAM.md](SOURCE-SEAM.md).

---

## 9. Serialization (versioned JSON)

```json
{
  "schema": "mao.spellgraph/1",
  "nodes": [
    {"id": "start", "kind": "start@1"},
    {"id": "f", "kind": "find@1", "params": {"id": "amber"}},
    {"id": "w", "kind": "wait@1", "params": {"beats": 2}},
    {"id": "h", "kind": "heat@1"}
  ],
  "edges": [
    {"from": "start.out", "to": "w.in"},
    {"from": "w.out", "to": "h.in"},
    {"from": "f.target", "to": "h.target"}
  ]
}
```

1. Graph version = `schema` string; node version = suffix of `kind` `[D16][D64]`.
2. Unknown fields are ignored on read but **dropped on rewrite is forbidden for unknown node kinds** (an old build
   must not silently erase a newer graph) `[D77]`. OPEN-8 (technical).
3. Canonical form for diffing and hashing: `nodes` in array order, `edges` in array order, keys as above. Array
   order is semantic; **do not sort**.
4. The same graph from the drawer, writer, wheel and shortcut serializes to the same bytes up to key order
   `[D47][SA-T31]`.
5. The core defines plain data types and the validator. **JSON parsing lives outside `MAO.Core`**, because
   `MAO.Core` targets .NET Standard 2.1 with no NuGet dependencies `[MAO.Core README]` (IMPLEMENTATION-PLAN step 2).
6. Compatibility path: `legacy recipe → graph` is a pure function (`start → [find] → heat/push` fan-out, nodes in
   recipe order) with a fixed id scheme (`start`, `f`, `heat`, `push`) so its output is byte-stable.

---

## 10. Snapshot interaction `[D76][D77][D16]`

### 10.1 Format

`MagicSnapshot` today: `{version 1, mana, cast_count, targets}`. The graph model adds, as **version 2**:

```json
{"version": 2, "mana": 50, "cast_count": 3, "beat": 4, "next_instance_id": 2,
 "targets": {"amber": {"temperature": 30, "heat_capacity": 2, "movable": true}, "...": "..."},
 "instances": [
   {"id": 1, "status": "active", "context": {"target": "amber"}, "graph": {"schema": "...", "nodes": [], "edges": []},
    "pending": [{"to": "h.in", "due": 5}]}
 ]}
```

`done` instances are not saved. `Env` is not saved.

**Version 3** (written only when an instance uses `wait@2`, `remember@2` or `recall@1`; otherwise version 1 or 2 is written exactly as
before, so older consumers and the parity suite see no change). It is version 2 plus: a pending delivery may carry `"left": n`
(a repeat tick), an instance may carry `"cells": {"name": {"band","lo","hi","beat"}}`, and several deliveries to one input are legal when
they differ in `(to, due, left)`. A version 2 snapshot keeps its meaning: ticks, cells and duplicate inputs in it are refused. Restore
refuses (whole snapshot, live model unchanged): a `left` on anything but a `wait@2` `in` or above `repeat - 1`; a cell band/range not
in the band table, taken after the snapshot beat, with a bad name, more than 4, or naming a cell the graph never uses; more than 64
pending deliveries in one instance; a version it does not know. Dormant instances keep their cells verbatim.

**Version 4** is version 3 plus the `source` block of a ledger-backed model ([SOURCE-SEAM](SOURCE-SEAM.md)).

**Version 5** (written only when a lab body beyond `amber`, `slate` and `bench` differs from untouched, 3.7; otherwise versions 1 to 4 are
written exactly as before) is version 3, or version 4 when a ledger writes it, plus
`"bodies": {"crate": {"temperature": 25, "heat_capacity": 4, "movable": true}}`. Versions 1 to 4 still load, with those bodies untouched.
Restore refuses a `bodies` section in an older version, a version 5 without one, an unknown body, one of the first three in it, and a
capacity, mobility or temperature the body cannot have.

**Version 6** (written once anything was absorbed or trained, 3.8; otherwise the older versions are written exactly as before) is version 5,
its `bodies` now possibly empty, plus
`"absorption": {"remainder": 400, "capacity_gain": 1, "progress": 12, "calm": 300, "taken": {"open": 280000, "roots": 1000}}`.
Versions 1 to 5 still load, with an untrained store. Restore refuses a missing or empty block, the block in an older version, mana above the
saved capacity, a part of a mana in a full store, training past the next step or the cap, and an unknown place.

**Version 7** (written once anything was learned, 3.10; otherwise the older versions are written exactly as before) is version 6, its
`absorption` block now optional, plus `"growth": {"deeds": {"heat:stone": {"count": 3, "when": 1767225600, "where": "hills"}}}`.
Versions 1 to 6 still load, at level 1. Experience, level and the larger store are not in the save: they follow from the deeds. Restore refuses
a missing or empty block, the block in an older version, an unknown kind of deed, a malformed subject or land, a count or a moment outside its
bounds, and mana above the store those deeds give. Version 8 and above are refused.

### 10.2 Rules

1. **One consistent committed snapshot**: mana, counters, beat, pending deliveries and instances are captured
   together `[D76][K06]`. A pending delivery is the "pending action" and "resume time" of `[D76]`.
2. **No double event.** Restore never re-runs `Spawn`, never re-debits, never re-applies past effects, never
   completes time that passed while off `[D76][SA-T12][SA-T27]` (scenario GS18).
3. **Validate everything before replacing anything**; failure leaves the live model unchanged
   `[code: TryRestore]` (GS17).
4. **Version 1 snapshots load** into the new model as "no instances, beat 0" `[PT-8]`. A version this build does not
   know is refused as today `[code: version mismatch]`.
5. **Unsupported node version inside a saved instance** (`UnknownNodeVersion`, `UnknownNodeKind`, `ReservedNodeKind`,
   `UnknownSchema`): world state restores; the instance becomes **`dormant`** with its `reason`, its pending
   deliveries are kept verbatim (shape-checked only: at most 64, well-formed `node.port`, due within the beat bound, `left` at least -1;
   a due beat at or before the snapshot beat is allowed, because a dormant instance does not advance) so a build that can run the graph
   finds its work, it produces **no new effect and no guess** `[D76]` "an instance with invalid state or
   version does not produce new effects by guesswork", `[D77]` "no automatic upgrade without an explicit
   mapping" (scenario GS19). Recommended temporary choice, **OPEN-6**. A dormant graph is bounded like a live one (the content
   bounds of section 6, node and edge counts) and is judged again on restore: the build's own verdict must be one of these four reasons
   and replaces the stored one, or the graph validates (a newer build can run what an older one could not; it still stays dormant, no
   restore side effect makes it run). Any other verdict (a cycle, a bad id, an oversized graph) or a stored reason that is not one of the
   four refuses the whole snapshot, live model unchanged. The lab bridge applies the same size bounds to the raw arrays before building
   anything, and refuses more than 68 saved instances.
6. **Structurally broken saved graph** (cycle, dangling edge, wrong type, bad pending reference) → the whole
   snapshot is refused. Rationale: a graph that validated when it was created cannot legitimately be invalid
   later; this means corruption `[code: TryRestore]`.
7. Memory cells (`remember@2`) are saved from snapshot version 3 on; any later change of their meaning migrates only through an
   explicit mapping `[D77]`.
8. Per-instance `context.target` is saved; `Env` is re-supplied by the adapter at the next `Advance`.

---

## 11. Compatibility path (the current Cast API)

`MagicModel.Cast(actions, targetId, contact, reactionValid)` stays source- and behaviour-compatible:

1. Reject exactly as today if `actions` is null, count not in 1..2, or two equal actions (`InvalidRecipe`). These
   constraints stay **in the compatibility adapter, not in the graph validator**: the graph may legally contain two
   `heat` nodes; the legacy recipe may not `[code]`.
2. Convert to the canonical graph (section 9.6), call the Spawn path with `Env{contact, reactionValid}` and
   `context.target = targetId`.
3. Map result rows back to `BranchResult` (`Action`, `Status`, `ManaCost`, `HeatEnergy`, `Impulse`) in the same order.
4. `UnknownAction` remains for a legacy action enum value that is not Heat/Push.

The 24 existing checks in `MAO.Core.Checks/Program.cs` must pass unchanged on this path, which is the
acceptance bar for step 3 of the plan. Scenarios GS01, GS02, GS11–GS14, GS17, GS20 restate the relevant ones in
the graph language. `TrySpend`, `Snapshot`, `TryRestore` keep their signatures; `TryRestore` grows to accept
version 1 and 2.

The GDScript twin (`magic_model.gd`) is **not** extended. It stays the temporary reference until parity is
proven and is then retired (`[MAO.Core README]` "do not keep two production implementations"); the graph model
exists only in C# `[D51]`. World Lab reaches it through the `MagicBridge` compat `Cast` only until a graph UI
exists.

---

## 12. OPEN items and temporary prototype choices

Everything here is **not** an approved decision. "Recommend" = the temporary prototype choice, easy to reverse
because it is registry data or a constant.

| ID | Question | Plan status | Options | Recommended temporary choice |
|---|---|---|---|---|
| OPEN-1 (G01) | band mapping, uncertainty, calibration of `read` | numbers open `[OPEN-CONTRACTS G01]` | (a) fixed 3-band table; (b) numeric range with per-method error; (c) table per target material | (a): `cold/warm/hot` at 50 and 100 `[PT-3]` |
| OPEN-2 (G02) | what is the thermal target (body, segment, volume) and Θ/U/capacity relation | D145 approved the first slice: one supported thermal zone on a body reachable by contact, dose H, ΔΘ = H/C; calibration open, M01–M04 deferred `[D84]` | keep integer `HeatEnergy / capacity` | keep the current formula, per zone (section 3.6); the lab zones are `potside`, `potbase`, `water` |
| OPEN-3 (G03/G04) | order and allocation among several instances/consumers; shared opening state vs sequential debit for two actions on one target | `[D81–D83]` principle approved, numbers/permissions/partial contracts open | (a) sequential in `(instance, declaration)` order; (b) strict shared opening state per boundary; (c) D81 cyclic queue | (a). Results equal today's for single-instance casts. A same-target double heat in one beat is checked against the state after the earlier accepted action `[code]`, not the opening state. The opt-in ledger source (section 8.7, [SOURCE-SEAM](SOURCE-SEAM.md)) implements (b) and (c) for the mana of one source |
| OPEN-4 (G04) | beat length, fine-physics refinement, tolerance | open `[D80]` | – | the core counts beats only; real duration is the adapter's, never read by the core |
| OPEN-5 | repetition/loops (`wait` with `repeat`, re-entry) needed for hysteresis (Warmstone `[specs/WARMSTONE]`) | `[D47]` allows repetition spread over beats; `[SA04]` "repeat only with wait"; mechanism undefined | (a) `wait` param `repeat` n; (b) explicit bounded back-edge; (c) re-spawn by an outer owner | **(a) implemented as `wait@2`** (section 3.5, 2026-12-27 step 9) with `repeat` <= 16 and a path product <= 16. A Warmstone-style controller is now expressible as data (GS21); the numbers are lab constants. (b) and (c) not tried |
| OPEN-6 (G06) | instance whose node version is unsupported after restore | `[D76/D77]` behaviour only; technology and migrations open | (a) dormant and kept; (b) refuse whole snapshot; (c) auto-upgrade | (a). (c) is forbidden by D77 without explicit mapping |
| OPEN-7 | `remember`: commit boundary, conflicting writers, size/rate limits | `[SA05][SA-T09/T10]` proposed | – | **implemented as `remember@2` / `recall@1`** (section 3.5): observation-valued cells, commit after the beat's reads, conflicting writers both refused, 4 cells per graph. `remember@1` stays reserved. Size/rate limits remain engineering numbers |
| OPEN-8 | does an old build preserve graph content it cannot execute when it re-saves | `[D77]` implies "do not silently erase" | (a) carry opaque dormant instance verbatim; (b) drop | (a) |
| OPEN-9 | independent valid sub-graph of a *malformed* graph (`[EM05][FND04]`), and flop visuals `[D135]` | proposed only | (a) whole-graph rejection; (b) run the independent sub-graph | (a) for v1. Per-action sibling independence (valid-in-structure) is kept `[D135][code]` |
| OPEN-10 | `find` with several candidates / criteria | `[SA01]` rule: no arbitrary pick | – | `find` accepts only an explicit `id` or the cast target |
| OPEN-11 | `channel` beyond the personal pool, `anchor` strength, cost of `anchor` | `[D65]` "anchor strength undecided", `[SA07/10]` | – | `personal` only; anchor validity is an adapter fact |
| OPEN-12 | rate budget and "all-or-nothing for a request larger than outlet capacity" `[D82]` | numbers open | – | no rate budget; only the pool by default. The opt-in ledger profiles add a lab rate per boundary (section 8.7, [SOURCE-SEAM](SOURCE-SEAM.md)) |
| OPEN-13 | whether the kind registry and bounds (24/48/12/10/4) are balance-relevant | not decided | – | treat as engineering limits, not design |

Prototype-temporary choices `[PT-n]` referenced above: PT-1 declaration order is the application order; PT-2
`start` node and one-per-graph; PT-3 band table; PT-4 one edge per input; PT-5 optional `route`/`anchor` with
implicit defaults; PT-6 size bounds; PT-7 id syntax; PT-8 version-1 snapshots load as empty runtime; PT-9 repeat bounds (16 and path product 16); PT-10 cell bounds (4 cells, observation-valued, commit after reads, both conflicting writers refused); PT-11 snapshot version 3 for repeat ticks and cells; PT-12 a refused action does not cancel the remaining ticks.

---

### 12.1 Editor: configuration order, semantic identity and trace projection (issue 50, `[D148]`; temporary prototype choices)

- **Not semantic**: layout, zoom, node position, how a node was drawn, and the order of the edge array. `GraphIdentity.Fingerprint` leaves them out
  (edges are sorted; the node array order stays in, because it is the configuration order of 8.3). A fingerprint identifies one document; two
  different graphs that behave alike are not claimed equal.
- **Consumers and order**: each action node (heat, push, remember) gets a stable consumer id `c1`, `c2`... , saved and never reused. The editor
  keeps an explicit order of them and shows it; `GraphEditor.MoveConsumer` is the one authorized way to change it (a semantic edit, one undo step).
  `ToSpellGraph` writes the consumers into the action nodes' slots in that order, so the wire stays `mao.spellgraph/1` and the runtime still reads the
  array order. A new consumer joins the end; automatic layout and sorting never touch the order.
- **Persistence**: the workbench file is `mao.workbench/2` with `order_version` 1 and `order` (`[{consumer, node}]`); `/1` files load and take their
  array order as the explicit order (the migration `[D148]` allows). A saved order that omits, repeats or invents a consumer is refused (`BadOrder`).
  When a file's order and its array order differ, the saved order wins. Prototype choice, not a wire format.
- **Trace projection** (`TraceProjection`): reads, decisions, then each action row as a request and a separate result, with instance, recipe version,
  beat and a stable sequence; hidden fields are absent, not blanked; a failure only the engine knew (thermal limit, anchor validity) is shown as
  "condition not verified". Gaps: the runtime does not yet stamp rows with their instance (the adapter attributes a trace to the one running
  instance, else to none), and it reports no "did not fire", wait or cancel states. The older trace panel still names the engine status; the safe
  view sits beside it.
- Not decided here (left open by `[D148]`): persisted trace history and size, how late detail is summarised, and any screen design.

## 13. Open issues: contradictions and gaps found while reviewing the plan

Checked against `plan/GAME-DESIGN.md`, decisions D47–D51, D60, D64, D65, D78–D83, D135, `plan/magics/`,
`topics/MAGIC-CONTRACTS.md` and the code. None is a blocker for the prototype. "Needs Yehuda / GPT" marks who
should settle it; this review changes no plan document.

1. **"13 actions" vs "grammar, not powers".** `[D64]` counts compare, when, remember, wait among the 13
   *actions*; `[D60]` and `[SA §1]` call them *grammar*; `[SA §2]` adds constants and target choice as "composition
   interface, not action 14–16". This design needs two more graph constructs that appear in no list: `start`
   (entry) and the typed data wiring itself. Not a contradiction, but the registry needs a statement of
   which kinds count against the 13. Needs GPT.
2. **D78 "valid whole committed together" vs the code.** `MagicModel` debits sequentially per branch and
   re-evaluates the pool between branches. With one source the outcome is equal; with two actions on one
   target (double heat) sequential and shared-opening-state can differ (thermal cap, mana). D78 also says
   results like destruction are resolved *afterwards*, which the current model has no concept of.
   Needs GPT (G04/E02).
3. **D49 vs the current synchronous `Cast`.** Today the cast applies in the same call. D49 only constrains
   *reaction to an observed event*, so one cast applying at its own beat boundary is fine; but a graph that
   reads, decides and acts in one beat (`GS03`) applies its action at the end of the beat that took the reading.
   The plan is silent on whether "measure at n, apply at n" inside one graph invocation counts as "reaction on the
   next beat" (`[SA04]` says apply "at earliest at the next boundary"; `[SA09]` K02 diagram agrees). The prototype
   treats `cast beat n` evaluation as the n→n+1 boundary and names effects visible *to the graph* only at n+1.
   If Yehuda reads D49 as "even the first action waits a beat", GS01 changes (a one-beat shift for every cast).
4. **D47 "repetition on following beats" vs fan-in ban and one-shot instances.** With one edge per input and
   no loop primitive, the Warmstone controller `[specs/WARMSTONE]` (measure, remember, wait, repeat) could not be built in v1.
   Not a contradiction with D47, but a gap between the approved starter grammar `[D60]` and what v1 could
   express (OPEN-5). Step 9 closes the gap for the prototype with `wait@2` and `remember@2` (section 3.5); whether
   that is the right mechanism stays open.
5. **D82 "no partial contract = all or nothing" vs D135 "what works happens".** Compatible only if "the action"
   is the unit; the prototype uses action node as the unit. `[FND04]` flags the missing definition of the
   component boundary and of charging the failed part. Needs GPT.
6. **D137 (small actions nearly free) vs the current cost table.** Heat 2 / push 1 of a pool of 100 is
   not "nearly free". The numbers are lab-only; scenarios GS11–GS13 use mana 1–2 to *force* scarcity and so test
   ordering, not economy. No contradiction; do not read the numbers as balance.
7. **D82 rate budget.** The approved text requires a rate budget by world time; the code and this design have only
   a pool. Gap (OPEN-12).
8. **Per-cast `contact` boolean vs asynchronous graphs.** `Cast(contact)` assumes contact is constant. A graph
   with `wait` needs a fresh world fact at each beat `[SA06][D73]`. The design moves `contact` into per-beat
   `Env`. The adapters (`MagicBridge`, `world.gd`) must supply it at each `Advance`; today they do not run
   per-beat at all.
9. **D16 "recipe, version, instance" vs the current model,** which has no instance. Introducing instances
   adds live state to snapshots; `[D76]` demands consistency but `[G06]` leaves the technology open. The
   `dormant` state is this design's addition (OPEN-6).
10. **D81 saved configuration order vs UI insertion order.** The composer's insertion order must become the node
    array order, and any UI that reorders nodes changes behaviour under scarcity. This is the *intended* meaning of
    D81 but should be written into the editor contract when an editor exists.
11. **D50 trace.** "Execution trace always visible, facts only from measurement": `read` must expose its
    observation in the trace, and `when` decisions must be shown. Rows today only cover actions. Needs the
    trace schema (step 6 of the plan).
12. **Document-staleness (cosmetic, not changed here).** `CLAUDE.md` still says the repository "holds only Markdown,
    no code" while `AGENTS.md` (2026-12-26) authorizes `prototypes/`; `plan/CHANGELOG.md` says MAO.Core has
    "22 checks" while its README and `Program.cs` have 24; `OPEN-CONTRACTS.md` header says "D01–D138" while
    D139 exists; `STARTER-ACTIONS.md` asks that "constants/target selection" not be actions, yet `start`/`const`
    appear in graph JSON. Suggest GPT/Claude refresh when convenient.
13. **GDScript twin.** The Godot sandbox (`magic_model.gd`) and the world-lab composer are being changed by another
    worktree. Because of D51 this design never touches GDScript; the parity effort should keep targeting only
    the compatibility `Cast`.
14. **`SA` says `when` evaluates "once per timed invocation"; `D60` says a character can *repeat* an action.** The
    two are consistent only with a repeating `wait`. Same as issue 4.

---

## 14. Acceptance

Status 2026-12-27: (a) holds, 20/20 scenarios reproduced by the C# runner; (b) holds, 24/24 existing checks unchanged and a 4480-row
legacy golden table equal. Temporary prototype choices recorded while implementing (none is a product decision): JSON only in the
checks project; legacy `Cast` bypasses the active-instance bound; `Snapshot()` writes version 1 while there is no runtime state;
a version 2 snapshot must carry its instance list; a delivery pending in a snapshot must be due after the snapshot beat; an
advance to a beat that is not later than the current one changes nothing; retained done instances are capped at 64.

Default scheduler flip (2026-12-28, owner decision after D141/D144/D147). `new MagicModel()` is `Boundary1`; the legacy profile is explicit
(7.5). Temporary prototype choices recorded here, none a product decision: (1) **the profile is not saved in a snapshot** and a restore
never refuses on account of it: the model that restores governs from then on. A save from a legacy run restores into a boundary model
and a boundary save (with its deferred reactions as pending deliveries) restores into a legacy one, because a pending delivery means
"due after the saved boundary" in both. What can change is only how later `Advance` calls are treated (a jump is refused by a boundary
model). A refused restore changes nothing in either direction. Putting the profile into the snapshot is deferred until the save format is
settled. (2) A scenario file of format 4 or newer without a `scheduler` field means `boundary/1`; format 3 and older keep meaning
`legacy/0`. (3) Open, not decided: whether a `remember` keeps the reading of the decision boundary or re-reads at the executing boundary
(GS21R shows the current behaviour); how a hold is expressed when contact changes between decision and execution beyond the re-check of
D141.

Tunables. Every prototype number of the core (limits, caps, costs, band edges, beat ranges) is declared once in `core/MAO.Core/Tunables.cs`,
each with a comment naming the section it comes from; `MagicModel` and `GraphLimits` keep their public names as aliases. All of them are
temporary lab values, none a balance or product decision. The table below is generated from that file and the `TUNABLES` section of
`MAO.Core.Checks` fails when the two differ, so a changed number cannot go unnoticed in review:

<!-- tunables:begin (generated: dotnet run --project core/MAO.Core.Checks -- --emit-tunables) -->
| Constant | Value | DESIGN |
|---|---|---|
| `MaxMana` | `100` | 3.3 |
| `HeatCost` | `2` | 3.3 |
| `PushCost` | `1` | 3.3 |
| `HeatEnergy` | `20` | 3.3 |
| `MaxTemperature` | `200` | 3.3 |
| `PushImpulse` | `3` | 3.3 |
| `InitialTemperature` | `20` | 3.3 |
| `AmberHeatCapacity` | `2` | 3.3 |
| `SlateHeatCapacity` | `4` | 3.3 |
| `BenchHeatCapacity` | `10` | 3.3 |
| `CrateHeatCapacity` | `4` | 3.7 |
| `BarrelHeatCapacity` | `5` | 3.7 |
| `LogHeatCapacity` | `5` | 3.7 |
| `SackHeatCapacity` | `2` | 3.7 |
| `JarHeatCapacity` | `2` | 3.7 |
| `PebbleHeatCapacity` | `1` | 3.7 |
| `CobbleHeatCapacity` | `2` | 3.7 |
| `BoulderHeatCapacity` | `8` | 3.7 |
| `LanternHeatCapacity` | `2` | 3.7 |
| `WallHeatCapacity` | `10` | 3.7 |
| `RockHeatCapacity` | `10` | 3.7 |
| `PostHeatCapacity` | `5` | 3.7 |
| `BucketHeatCapacity` | `2` | 3.7 |
| `HearthHeatCapacity` | `10` | 3.7 |
| `MastHeatCapacity` | `10` | 3.7 |
| `BridgeHeatCapacity` | `10` | 3.7 |
| `WoodpileHeatCapacity` | `10` | 3.7 |
| `ShelterHeatCapacity` | `6` | 3.7 |
| `GaugeHeatCapacity` | `4` | 3.7 |
| `RailHeatCapacity` | `6` | 3.7 |
| `PoleHeatCapacity` | `3` | 3.7 |
| `OutcropHeatCapacity` | `10` | 3.7 |
| `PotSideHeatCapacity` | `3` | 3.6 |
| `PotBaseHeatCapacity` | `6` | 3.6 |
| `WaterHeatCapacity` | `12` | 3.6 |
| `MaxCastCount` | `1000000000` | 7.4 |
| `MaxBeat` | `1000000000` | 7.4 |
| `LedgerRateUnbound` | `100` | 8.7 |
| `LedgerRatePaced` | `3` | 8.7 |
| `LedgerRateNarrow` | `1` | 8.7 |
| `SourceWindowsPerBeat` | `1048576` | 8.7 |
| `MaxSourceConnections` | `1024` | 8.7 |
| `BandWarmFrom` | `50` | 4.3 |
| `BandHotFrom` | `100` | 4.3 |
| `ObservationValidBeats` | `3` | 3.6 |
| `MaxNodes` | `24` | 6 |
| `MaxEdges` | `48` | 6 |
| `GrainsPerMana` | `12000` | 3.8 |
| `OpenGroundGrains` | `100` | 3.8 |
| `OldRootsGrains` | `500` | 3.8 |
| `FrostStainGrains` | `1000` | 3.8 |
| `MovingFactor` | `1` | 3.8 |
| `RestingFactor` | `2` | 3.8 |
| `FocusedFactor` | `4` | 3.8 |
| `DeepCalm` | `300` | 3.8 |
| `CalmPerStillTick` | `1` | 3.8 |
| `CalmPerBreathTick` | `3` | 3.8 |
| `TrainingFirstCost` | `300` | 3.8 |
| `TrainingCostStep` | `60` | 3.8 |
| `MaxCapacityGain` | `30` | 3.8 |
| `MaxTakenGrains` | `1000000000000000` | 10.2 |
| `BagGrams` | `30000` | 3.9 |
| `BagPlaces` | `40` | 3.9 |
| `QuickPlaces` | `2` | 3.9 |
| `MaxThings` | `96` | 3.9 |
| `SplinterMana` | `15` | 3.9 |
| `MaxItemAccount` | `1000000` | 10.2 |
| `HeatDeed` | `20` | 3.10 |
| `HotDeed` | `25` | 3.10 |
| `PushDeed` | `20` | 3.10 |
| `ReadDeed` | `15` | 3.10 |
| `ShapeDeed` | `15` | 3.10 |
| `CalmDeed` | `50` | 3.10 |
| `LandDeed` | `60` | 3.10 |
| `PlaceDeed` | `80` | 3.10 |
| `LevelFirstCost` | `60` | 3.10 |
| `LevelCostStep` | `30` | 3.10 |
| `LevelStorePercent` | `5` | 3.10 |
| `LargestStore` | `1000000` | 3.10 |
| `MaxDeeds` | `512` | 10.2 |
| `MaxDeedCount` | `1000000000` | 10.2 |
| `LatestStamp` | `253402300799` | 10.2 |
| `MaxDepth` | `12` | 6 |
| `MinWaitBeats` | `1` | 6 |
| `MaxWaitBeats` | `10` | 6 |
| `MaxActiveInstances` | `4` | 7.4 |
| `MaxIdLength` | `16` | 6 |
| `MaxRetainedDone` | `64` | 7.4 |
| `MaxRepeat` | `16` | 3.5 |
| `MaxCells` | `4` | 3.5 |
| `MaxPendingPerInstance` | `64` | 10.2 |
| `MaxParamsPerNode` | `8` | 6 |
| `MaxTextLength` | `64` | 6 |
| `MaxWhereLength` | `80` | 6 |
<!-- tunables:end -->

Step 9 (2026-12-27, repeat and memory). Real results: 27/27 scenarios (GS21-GS27 new, GS01-GS20 unchanged), 58/58 repeat/memory checks, the
24, 4480, 57 and 45 of the earlier sections unchanged. Temporary prototype choices recorded while implementing (none is a product
decision): new node versions instead of changing old ones (`wait@2`, `remember@2`; `remember@1` stays reserved; `wait@1` refuses a
`repeat` param); repeat ticks are pending deliveries to the wait's own input with a remaining count (`left`); a time jump fires one tick,
never a catch-up burst; a refused action does not stop later ticks (the loop is bounded by `repeat` and ends by itself; this is a
**deviation from the task wording "insufficient mana stops the loop"**, chosen because `[D83]` says a pending request holds no mana and
`[D73]` rejects per action); cells hold an observation (band, range, beat) rather than a number so that a latch feeds `compare`
unchanged; a never-written cell is `absent`; conflicting writers both fail (`MemoryConflict` is a new `CastStatus` value at the end of
the enum, `Remember` a new `SpellAction` value at the end); remember rows cost 0; snapshot version 3 is written only when an instance
uses the new nodes (version 1 and 2 keep their meaning and their writers); the scenario runner got a `world` op (rewrites body
temperatures and mana through the public restore path) because the core has no heat loss. One scenario expectation changed during the work:
GS25's restore step first expected the rows of the last live beat; DESIGN 10.2 rule 2 (no replay) says a restore produces no rows, so the
expectation was wrong and the runtime right. Unverified: CI, Windows, performance, and whether observation-valued cells are what the plan
intends (`[SA05]` is a proposed contract).

Persistence of a running spell in the lab (2026-12-28). The core part of section 10 was already implemented by step 9 (versions 2 and 3
with instances, ticks and cells); the missing parts were the bridge (it wrote version 1 only, so a world save dropped a running spell) and the
lab save. Real results: `GRAPH-PERSIST` 51/51 (a snapshot at every beat of the GS21 controller, restored into a fresh model, continues byte
for byte like the uninterrupted run; restore into the same running model rolls back; 19 corrupt snapshots refused with the live state unchanged;
dormant instances keep graph and cells through a second save), scenarios GS28-GS30 (30/30), `test_graph_bridge.gd` 41/41 and
`test_graph_persist.gd` 44/44; the other suites unchanged. No scenario expectation had to be corrected and no rule of section 10 changed.
Temporary prototype choices recorded (none is a product decision): the lab save has its own version 2 (adds a run record; version 1 is
migrated as "no running spell" and may not carry instances); a restore resumes the run on the first active instance's target and starts a fresh
clock, never catching up for time that was off (rule 2); the workbench trace is not saved; a lab save holds at most what four running
18-node spells need (under 100000 bytes, load limit 200000); a restored instance whose `context.target` the world does not have is
accepted (its `find` then reports no target) as the core already did. Unverified: how the overlay line looks, Windows, several simultaneous
workbench spells.

Hardening pass (2026-12-28, issues 20-22 and 25). Real results: `GRAPH-VALIDATOR` 75/75 (was 57), `GRAPH-RUNTIME` 47/47 (was 45), `GRAPH-PERSIST`
74/74 (was 51), `test_graph_persist.gd` 48/48 (was 44); scenarios 30/30, legacy golden 4480/4480 and parity (0 unexpected, 3 known) unchanged, no
scenario expectation changed (one scenario note, GS30's, was corrected: a dormant instance now keeps its pending tick). Behaviour changes, all
temporary prototype choices and none a product decision: a dormant instance keeps its pending deliveries (shape-checked) instead of dropping them
(rule 5 of 10.2); every retained graph, dormant ones included, passes the content bounds of section 6 (check 4a, two new reasons at the end of
`GraphReason`), and a dormant graph is judged again on restore (it must still fail for a dormant cause, or validate); `KindNames` returns a copy and
beat ordering is stable for equal keys. Unverified: Windows, performance, and whether the bounds 8 params / 64 characters suit the real node set.

Boundary scheduler (2026-12-28, issue 46). New scenarios GS31-GS39 carry `"scheduler": "boundary/1"` (file format `mao.graph-scenarios/2`; a scenario without the field is `legacy/0`, so GS01-GS30 keep their expectations untouched). Temporary prototype choices, none a product decision and all inside what D141/D144/D147 leave open: the two profiles above, the legacy one remaining the default so the legacy golden and GS01-GS30 stay green; a `when` counts as new sensing exactly when its compare reads a `read` node (a `recall` does not, and how old a recalled fact may be is not decided); an isolated defect is `BadParam`, `TypeMismatch` or `MissingInput` and everything else is envelope; a dropped branch takes every node reachable from the defective one with it and only the defective node is reported; a graph left with no `heat`, `push` or `remember` after pruning is refused whole; multi-node atomic units declared by a component do not exist in the lab registry yet, so every unit is one node; partial flop (D144) and a paid-but-unapplied part have no lab effect and are not modelled. Not changed: no engine, balance, beat length or save-format change (a deferred request is an ordinary pending delivery). Conflicts with existing expectations, left as they are and answered by the profile: GS03, GS04, GS08, GS21, GS25, GS26, GS28 (D141: the decided action moves one boundary later) and GS22 (D147: the jump from 0 to 100 is refused).

Source ledger (2026-12-28, issues 36 and 47; [SOURCE-SEAM](SOURCE-SEAM.md)). New scenarios GS40-GS51 and GS70 (the ledger together with thermal zones) carry `"source"` (file format `mao.graph-scenarios/3`; a scenario without it is the pool, so GS01-GS39 keep their expectations untouched) and run on `boundary/1`. Real results: `SCENARIOS` 60/60 after merging the thermal zones (#49), the new `LEDGER` section of the core checks, and the 39 earlier scenarios re-run on an unbound ledger meet their pool expectations. Temporary prototype choices, none a product decision and all inside what D143/D144/D147 leave open: the ledger is opt-in per model and the pool stays the default; requests that are invalid alone never claim energy, the cumulative target capacity is decided after the allocation in allocation order; the energy of a request refused after allocation is not re-granted in its window; a boundary with no claim opens no window and each cast is an application of its own with a window `beat * SourceWindowsPerBeat + sequence`, all sharing the boundary's rate by running on a rate-reduced ledger copy; consumer ids are `i<instance>:<node>` plus `world`, never retired (the ledger has no disconnection), bounded by `MaxSourceConnections`, a cast beyond a bound is refused whole (`SourceLimit`); one mana unit is one ledger unit; `Env.Loss` carries the world's verdict on the source; three new `CastStatus` values at the end; snapshot version 4 written only by a ledger model (it carries the thermal zones and typed cells exactly like version 3), versions 1-3 map onto a fresh ledger, a pool model refuses version 4. Not changed: the pool, the legacy golden, parity, the Godot adapter, the wire shape of versions 1-3. Open for the owner: disconnection and id reuse, source generations and refill, several sources for one target, the permission and rate profiles, and whether the pool's sequential check should ever give way to the batch rule.

The design is accepted for implementation when (a) every scenario in `SCENARIOS.json` is reproduced by a C#
runner (IMPLEMENTATION-PLAN step 4) and (b) the 24 existing checks still pass on the compatibility path. Neither
is a gameplay claim: they are determinism checks of a prototype `[AGENTS.md: no invented performance results]`.
