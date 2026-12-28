# Magic Graph scenarios (paper, executable)

Status: **PROPOSED acceptance data**, not approved decisions. [SCENARIOS.json](SCENARIOS.json) holds
68 scenarios (GS01-GS51, the eight R successors, GS60-GS67, GS70) in a language-neutral format; this file explains the format and lists them. They are meant to
become the shared acceptance data of the C# implementation ([IMPLEMENTATION-PLAN.md](../../docs/magic-graph/IMPLEMENTATION-PLAN.md) step 4).
Rules come from [DESIGN.md](../../docs/magic-graph/DESIGN.md); numbers are the lab constants of the current `MagicModel`.

Expected values were computed with a throwaway reference interpreter of DESIGN.md (not committed, because
this task is documents only) and cross-checked by hand against `MagicModel.cs` and the 24 checks in
`MAO.Core.Checks/Program.cs` (GS01 = mana 97 and amber 30; GS02 = mana 98 and bench 22; GS12 = the funded-push case).
The C# runner (2026-12-27) is the first independent confirmation: 20/20 scenarios agreed with the implementation, no expectation was edited. GS21-GS27 (step 9) were written before the implementation from a separate hand model of the rules; 7/7 agreed, after one of them (GS25, the restore step must carry no rows) was corrected because the expectation, not the runtime, was wrong; a mismatch means DESIGN.md or the file is wrong, and
it must be settled there, not by editing a number to pass.

## Format (`mao.graph-scenarios/4`)

Version 4 changes only the meaning of an absent `scheduler` field: in a file of format 4 it means `boundary/1`, the default profile of the model
since 2026-12-28; files of format 3 and older still read as `legacy/0`. No existing expectation changed. Every scenario of this file names its
scheduler: GS01-GS30 are pinned to `legacy/0`, and eight of them (GS03, 04, 08, 21, 22, 25, 26, 28) carry a "superseded" note because the
approved records contradict their same-boundary expectations; their successors GS03R, GS04R, GS08R, GS21R, GS22R, GS25R, GS26R and GS28R run on
`boundary/1`, take the same graphs and world steps, and have expectations derived from D141 (a reaction decided by new sensing at boundary n
is requested for n+1) and D147 (advancing is consecutive; a jump is refused).

Version 2 adds three optional things to version 1 and changes no existing expectation: a scenario field `scheduler` (`legacy/0` or `boundary/1`: see DESIGN 7.5; absent means `legacy/0` in files of format 3 and older), an `advance` op expectation `{"advance": "<status>"}` (`Advanced`, `NotForward`, `NotConsecutive`,
`BeyondLimit`), and a `cast` op expectation `rejected_branches` (node ids of refused isolated branches). Everything below is unchanged.

Version 3 adds the source ledger (see [SOURCE-SEAM](../../docs/magic-graph/SOURCE-SEAM.md)): a scenario field `source` (`pool` when absent, or `ledger/unbound`, `ledger/paced`, `ledger/narrow`: the lab rate per boundary), a step `env.source_loss` (`before_apply` or `in_batch`; a fact of that step only), the extra step expectation `source` (`connections`, `next` = the connection the cursor points at, `window` = `[beat, sequence]` or null, `released`, `alive`; present exactly when the scenario has a ledger source), and the result statuses `SourceRateLimited` and `SourceLost`. Existing scenarios and expectations are unchanged.

- `constants`: every lab constant a runner needs (pool, costs, band table, bounds, default targets).
- A scenario: `id`, `title`, `cites` (decisions/contracts/code), optional `initial`
  (`mana`, `cast_count`, `beat`, `targets.<id>.temperature`; everything else defaults), `steps`, optional `notes`.
- A step: `beat`, `env` (`contact`, `reaction_valid`; persists to later steps, default both true), `ops`, `expect`.
- Ops, executed in order inside the step:
  - `cast` (`graph`, `context.target`): `Spawn`. `expect.accepted`/`reason`/`instance` on the op.
  - `advance`: `Advance(step.beat, env)` (the world reaches that beat).
  - `snapshot` (`name`), `new_model`, `restore_named` (`name`), `restore` (`snapshot`): `expect.restored` on the op.
  - `world` (`targets.<id>.temperature`, `mana`): the world outside the core changes (heat loss, a refill); the host rewrites the live
    model through the public snapshot/restore path. Added with GS21; only those scenarios use it.
- Step `expect` is compared **after** the whole step: `results` (action rows, in application order, plus graph
  rejection rows), `decisions` (`when` decisions), `mana`, `cast_count`, `beat`, `targets` (temperature of all three),
  `instances` (`id`, `status`, `reason?`, `pending?` with `to`, `due` and, for a repeat tick, `left`; `cells?` as `name -> {band, lo, hi, beat}`; `done` instances are listed, saved snapshots omit them).
- Result row: `node`, `status` (a `CastStatus` name or `GraphInvalid`), `cost`, `heat_energy` or `impulse` when
  applied, `reason` for `GraphInvalid`. Floating `impulse` is exactly 3.0.
- **Thermal additions (GS60-GS67, format `mao.graph-scenarios/3`; nothing existing changes).** `initial.zones.<id>.temperature` and the `world` op's
  `zones.<id>.temperature` set a thermal zone (`potside`, `potbase`, `water`; DESIGN 3.6). Step `expect` gains `zones` (id -> temperature, only zones a heat or the
  scenario has set) and `reads` (every **typed** read of the step in order: `node`, `target?`, `known`, `band/lo/hi` when known, `region?`, `method`, `sampled_at`,
  `valid_for`, `reason` when unknown); a step without typed reads or zones leaves both keys out. A cell in `instances.cells` adds `region`, `method`, `valid_for`,
  `reason` when it holds a typed observation. A new status `ZoneNotAccessible` appears in result rows.
- A runner must treat key order as irrelevant and array order as significant.

## Scenarios

| ID | What it shows | Main sources |
|---|---|---|
| GS01 | Legacy recipe Heat+Push on amber, expressed as a graph | D47, D135, MagicModel.Cast |
| GS02 | Heat+Push on immovable bench: the working part still happens | D135, D82, MAO.Core.Checks 'independent heat branch' |
| GS03 | Condition gates push on a coarse reading: cold -> yes -> push | D60, D67, D49, SA03/SA04 |
| GS04 | Same graph, warm target -> no-branch -> heat | D60, D67, SA03 |
| GS05 | Coarse band straddles the threshold -> unknown -> neither branch runs | D67, D70, SA03, SA-T05, SA-T07 |
| GS06 | Timing: wait 2 beats then heat; nothing happens (or is debited) before beat 2 | D47, D49, D60, SA06 |
| GS07 | Timing: contact is lost during the wait; the check is redone at the due beat | D73, D82, SA06 |
| GS08 | Reaction on the next beat: a reading taken after heat sees the new state only at beat 1 | D49, D50, D78, SA04, SA-T08 |
| GS09 | Rejection, no debit: a duration constant wired into a temperature input | D47, SA §2 (no silent unit conversion), SA-T06 |
| GS10 | Rejection, no debit: find names a target that does not exist | MagicModel NoTarget, D48 |
| GS11 | Rejection, no debit: heat costs 2, only 1 mana available | D82, D72, MagicModel InsufficientMana |
| GS12 | Ordering under limited mana: heat declared first takes the last 2 mana, push is refused | D78, D81 (saved configuration order), D82 |
| GS13 | Ordering under limited mana: same graph, push declared first -> push wins, heat refused | D78, D81, D82 |
| GS14 | Thermal limit: no debit when the target is at the cap | MagicModel ThermalLimit |
| GS15 | Explicit channel + anchor wired into push; reaction anchor invalid -> rejected, no debit | D48, D74, SA07, SA08, SA10, MagicModel reactionValid |
| GS16 | Malformed graphs are refused whole, with one named reason each; none changes mana or cast_count | D47 (no loop inside a beat), D16, SA §4 step 1, MagicModel InvalidRecipe |
| GS17 | Snapshot v1 (current MagicSnapshot, no graph runtime) restores into the graph-capable model; a bad version is refused without mutation | D76, D77, MagicModel.TryRestore |
| GS18 | Pending wait survives snapshot/restore and fires exactly once; no replay of the cast | D76, D82, D83, SA-T12, SA-T27 |
| GS19 | Old node version in a restored instance: world state restores, the instance goes dormant and produces no effects | D16, D76, D77, G06 (OPEN) |
| GS20 | Cast counter at its bound: refused, nothing debited | MagicModel CounterLimit |
| GS21 | Keep-warm controller over 12 beats: `wait@2` repeat, read, compare, heat; a remembered latch gives hysteresis | D47, D49, D60, D67, D82, SA04-SA06, OPEN-5, OPEN-7 |
| GS22 | Repetition bound: repeat 17 and a nested product 20 refused, 16 accepted; a jump in time fires one tick, no burst | D52, D76, SA06, OPEN-5 |
| GS23 | A remembered reading is not a live sensor: the decision two beats later uses the old band | D50, D67, SA05, SA-T09, OPEN-7 |
| GS24 | Commit boundary: same-beat recall sees nothing, missing cell is unknown, two writers to one cell are both refused | D49, D78, SA05, SA-T09, SA-T10, OPEN-7 |
| GS25 | Snapshot mid-loop (version 3): the restored model repeats exactly what the original does | D76, D77, SA-T12, OPEN-5, OPEN-7 |
| GS26 | Insufficient mana inside a loop: refused beats debit nothing, loop and cell survive, heating resumes on refill | D72, D73, D82, D83, OPEN-5 |
| GS27 | Malformed repeat and memory nodes: eleven refusals, one named reason each, no debit | D47, D16, SA05, SA06, OPEN-5, OPEN-7 |
| GS28 | Load into the same running model (F9) after the loop ran two beats on: rolled back to the saved beat, one instance, each row once | D76, D77, SA-T12, SA-T27, OPEN-5, OPEN-7 |
| GS29 | A refused load mid-loop changes nothing: seven corrupt snapshots refused whole, the loop runs on, the uncorrupted one restores | D76, D77, SA-T12, OPEN-5, OPEN-6 |
| GS30 | A dormant instance with a remembered cell survives a second save and load without effects; a new cast next to it gets the next id | D76, D77, OPEN-6, OPEN-8 |

| GS31 | Boundary scheduler: heat from `start` runs at boundary 0; a push decided by a fresh read at boundary 0 is requested for boundary 1 and does not measure again | D141, D49, D78 |
| GS32 | The GS08 graph under the boundary scheduler: heat at 0, new measurement at 1, push at 2 | D141, D49, D50 |
| GS33 | A request made at boundary 0 is re-checked at boundary 1: contact lost, refused, no debit, no re-measurement, not kept | D141, D83, D72 |
| GS34 | A decision on a recalled (committed) fact is not new sensing: heat in the same boundary | D141, D50 |
| GS35 | Dependency failure: the refused heat blocks only its dependent push; the independent push runs | D144, D82 |
| GS36 | Rejected transfer: push on the immovable bench, no debit, dependent heat never runs, independent heat does | D144, D135 |
| GS37 | Invalid isolated branch (missing input, bad parameter): refused and reported, dependents dropped, the valid branch runs | D144, D16 |
| GS38 | Invalid envelope (duplicate id, cycle, unknown schema) next to a valid branch: refused whole, nothing counted | D144, D47 |
| GS39 | Consecutive time: jump and repeat refused with no change; each repeat tick fires once, also across save and load | D147, D141, D76 |
| GS03R | GS03 under the boundary clock: the cold reading decides at boundary 0, the push lands at boundary 1 | D141, D60, D67 |
| GS04R | GS04 under the boundary clock: the warm reading decides `no` at 0, the heat lands at 1 | D141, D60, D67 |
| GS08R | GS08 under the boundary clock (twin of GS32): heat 0, new measurement 1, push 2 | D141, D49, D50 |
| GS21R | The keep-warm controller on the boundary clock: every reaction lands a beat after its reading; a stale reading asks twice; one extra beat to finish | D141, D147, D73, D82 |
| GS22R | A jump of 100 boundaries is refused with no change; the same loop passed boundary by boundary heats once per boundary | D147, D52, D76 |
| GS25R | Snapshot mid-loop carries the requested reaction beside the repeat tick; the restored model continues row for row | D141, D147, D76, D77 |
| GS26R | Insufficient mana inside the loop: the executing heat is refused one beat later than in GS26, nothing reserved while pending, loop survives | D141, D83, D72 |
| GS28R | F9 into the same running model: rolled back to the saved boundary, requested reactions included, each row once | D141, D147, D76 |
| GS40 | Ledger behind the model, unbound rate: the GS01 heat and push take one window and give the pool's results | D143, D144, D78 |
| GS41 | Competing consumers at a rate of 3 per boundary: the cursor rotates, the two heats take turns | D143, D81, D82 |
| GS42 | Per-source cursor restored across snapshot and restore into a new model (snapshot version 4) | D143, D147, D76 |
| GS43 | Target-capacity conflict: two heats fit alone, not together; the refused heat's reservation is not given to the push | D143, D144, D145 |
| GS44 | The same conflict with one more unit: the push still fits the opening balance and is served | D143, D144 |
| GS45 | Rejected reservation: the source cannot cover the heat, nothing debited, the cursor does not move | D143, D82, D144 |
| GS46 | A request above the source rate is skipped with a reason, the next consumer is served, no second pass | D143, D82 |
| GS47 | Source lost before the boundary applies: nothing funded, remainder to the world, later casts refused | D143, D78, D144 |
| GS48 | Source destroyed by the committed batch itself: accepted effects honoured, remainder to the world | D143, D78 |
| GS49 | Variable frame rate: a jump of three boundaries is refused with no change, single steps give the GS41 results | D147, D143 |
| GS50 | One boundary, one rate budget: a second cast in the same boundary shares what the first used | D143 |
| GS51 | Two instances compete for one source: registration order across instances, the claim rotates between them | D143, D81 |
| GS70 | Ledger and thermal zones together: an unreachable-zone heat refuses before claiming, zone heats are served, cursor and zones survive save and load | D143, D145, D147, D144 |

GS01-GS30 run under `legacy/0`. Against the approved records GS03, GS04, GS08, GS21, GS25, GS26 and GS28 conflict with D141 (the action moves
one boundary later under `boundary/1`) and GS22 with D147 (an arbitrary jump is refused); their expectations are kept as the compatibility
profile, GS31-GS39 hold the approved timing. GS01, GS02, GS05-GS07, GS11, GS15 and GS16 are unchanged under both profiles.

## Coverage against the request

| Required coverage | Scenarios |
|---|---|
| Existing Heat+Push recipe as a graph, same results | GS01, GS02 (and GS11-GS14, GS17, GS20 restate existing checks) |
| Condition gating a push on a coarse reading | GS03 (yes), GS04 (no), GS05 (unknown) |
| Timing node delaying an action by N beats | GS06 (N=2), GS07, GS08 (next-beat reaction) |
| Rejection with no debit: bad type / missing target / over budget | GS09 / GS10 / GS11 (also GS14, GS15, GS20) |
| Ordering under limited mana | GS12, GS13 |
| Malformed or cyclic graph | GS16 (12 named reasons including `Cycle`) |
| Old-version graph restored from a snapshot | GS17 (v1 snapshot), GS19 (old node version, dormant), GS18 (pending wait, fires once) |

## Reading notes

- GS03-GS05 depend on the band table `[PT-3]`: threshold 50 is a band edge (certain), 30 is inside `cold` (unknown).
- GS08: the gate reads **after** the heat has been applied, on the next beat. The same reading taken in beat 0
  would have said `cold` and chosen `no`.
- GS12/GS13: identical graph, different `nodes` array order; result order is declaration order (`[PT-1]`).
- GS16 expects the *first* failing check per DESIGN.md section 6; each of the 12 casts is built to fail one check
  (the second is a ring made reachable from `start`, which is already `MultipleInputs`).
- GS18 sets `beat` back to 1 for the restored model: the snapshot carries the beat.
- GS19: the dormant outcome is the recommended temporary choice for OPEN-6, not a decision.

| GS60 | One energy dose, three bodies of different capacity: same cost and energy, a different change per target | D145, D144 |
| GS61 | A typed read returns a band with its range and provenance; a threshold inside the range is unknown, one outside it is decided | D145, D141, D67 |
| GS62 | Inaccessible and unreachable observations are unknown with a named reason: a warm surface says nothing about the water, no contact reads nothing | D145, D67, SA02 |
| GS63 | A remembered typed observation expires: within its validity it is the old range, after it unknown (Stale) with its original sample boundary | D145, D141, D50, SA05 |
| GS64 | Area identity: heating one zone changes that zone only; the other zone of the same pot keeps its own state and observation | D145, D84 |
| GS65 | Failed transfer, no debit: a zone at its limit, an inaccessible zone and a lost contact each refuse the dose and pay nothing | D145, D144, D82 |
| GS66 | A typed observation and a heated zone survive save and load; the observation expires at the same boundary | D145, D76, D77 |
| GS67 | Reaction is visible one boundary later in the typed observation (the GS08 idea on a zone) | D145, D141, D49 |

GS60-GS67 run on `boundary/1`. Their expectations come from D145 and D141, not from the earlier behaviour; GS01-GS39 are unchanged. The UI/runtime agreement (the screen shows exactly the observation the runtime produced) is not a scenario: it is checked in `MAO.Core.Checks` (THERMAL) and in the Godot tests `test_graph_bridge` and `test_spell_workbench`.
