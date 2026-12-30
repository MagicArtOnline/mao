# MAO — World Lab 03

One runnable site combining the magic lab and editable terrain lab. Since the
repository restructure this folder **is** the Godot project (open `game/project.godot`);
it references [MAO.Core](../core/MAO.Core/README.md) through a ProjectReference in
`MAO.WorldLab.csproj`. The former `build.py` file-copy assembly is gone.

Layout: `shell/` (title, menus, settings; below), `scripts/` (lab, world, chunk view, site work, the spell workbench view and its text table), `scenes/`,
`adapters/` (`MagicBridge` + its GDScript wrapper, the only code that touches MAO.Core;
`TerrainBridge` + `terrain_port.gd`, the only code that touches MAO.Terrain; the two Voxel
Tools views), `tests/`. `scripts/lab.gd` and `chunk_view.gd` began as copies of the frozen
spikes in `labs/` and are the game's own now: nothing outside `labs/` and `tools/` may
depend on `labs/`.

## Levels and the game screen

`scripts/learning.gd` tells the core what was done (`MagicModel.Learn`, DESIGN 3.10) and shows what it gave; it is awake only in a game the shell
runs, so tests and measurements that start the world alone stay repeatable. `scripts/findings.gd` holds the pictures and words of each kind.
`screens/` holds the pages; its [README](screens/README.md) says how to add one. `tests/test_screens.gd` covers all of it.

## The shell: title, loading, menu, settings

`shell/shell.tscn` is the main scene. `shell/shell.gd` holds the one state the player is in (title, loading, playing, paused), starts and
frees `scenes/world.tscn`, and is the only place that stops time, holds the mouse, or quits. The world scene still starts alone, for tests.

| File in `shell/` | Job |
|---|---|
| `shell.gd` | states, the stack of open pages, leaving with unsaved changes, focus loss, F11 |
| `world_loader.gd`, `warm_up.gd` | build the world a step a frame, wait for the land, draw every spell effect once behind the loading screen |
| `settings_book.gd`, `settings_apply.gd`, `quality.gd` | the table of settings and its file; making them true; the three presets |
| `window_keeper.gd` | window mode, place, and how large the interface is drawn |
| `menu_page.gd`, `menu_list.gd`, `menu_theme.gd` | what the pages share; the rest are the pages themselves |

What other parts of the game have to know:

- **Pausing** is `get_tree().paused` plus `Engine.time_scale = 0`. World nodes are pausable; use `_process`, `_physics_process` or
  tweens and timers of the tree, never the wall clock.
- **`lab.unsaved = true`** when something changes that a save keeps.
- **Group `warm_up`** for effects that are normally hidden (a full-screen shader): they are shown for a few frames while loading.
- **A new setting** is a row in `ROWS`, its words (`set_<id>`, `set_<id>_hint`) and a line in `settings_apply.gd`. A setting that
  something else already stores names it as `owner`. Brightness needs `adjustment_enabled` of the environment.
- **A long building step** is split in `build_steps()` (lab, world) or `ground_steps()` (look), so that the loading screen keeps moving.

The title picture, the boot picture and the icon come from the game: `tools/screenshot/shell_art.gd`. `tests/test_shell.gd` covers the behaviour;
a real mouse, a real window and pipeline compilation on a graphics card are not covered.

## Terrain: the lab runs on the Terrain port

The lab no longer has a private terrain model. It asks the port (`adapters/terrain_port.gd`)
for solidity and applies dig/fill through it. The rules and the saved edits are
[MAO.Terrain](../core/MAO.Terrain/README.md) (C#), reached through `adapters/TerrainBridge.cs`
the same way the magic model reaches MAO.Core: the **delta list is the single source of truth**,
the bounds guard, foundation lock and no-op rule are judged there **before** any view or plugin
sees a request (the plugin guards no bounds), and `site_work.gd` keeps only the lab's own rules
(costs 3 / 2, retained material, mana order) and asks `probe()` instead of copying terrain rules.
A refused edit never reaches the mana debit.

D140 (Voxel Tools GDExtension behind our own Terrain interface, delta list as truth) is the direction; no production dependency or engine decision is recorded here.
A **backend** is only the *view* (render + collision) of that list, a cache that can be rebuilt:

| Backend | View | Needs |
|---|---|---|
| `handmade` | `scripts/chunk_view.gd`: face mesh + trimesh collider per 8x8 chunk | nothing |
| `voxeltools` | `adapters/voxel_view.gd`: Voxel Tools blocky terrain over the whole site, no stream | the addon |
| `hybrid` | `adapters/hybrid_view.gd`: base boxes, plugin only in regions that hold an edit | the addon |

Chosen at startup: `MAO_TERRAIN_BACKEND` (env), else project setting `mao/terrain/backend`, else
`auto` = `voxeltools` if the GDExtension loads, else `handmade`. Asking for a plugin backend
without the addon falls back to `handmade` with a warning. The addon is **git-ignored and never
required** (CI and a fresh checkout run without it): to use it,
`labs/terrain-voxeltools/setup.sh --game` downloads the pinned release, checks its SHA-256 and
copies it to `game/addons/` (then open or `--import` the project once). The debug overlay (F3) names the backend.

**Saves** are version 2: `{version, lab, terrain: <delta list text>, material}`. Version 1 (the
old Vector3i-keyed terrain snapshot) is migrated into a delta list on load; a newer version, an
unknown baseline, a forged material count or any invalid list is refused with a reason
(`last_load_error`), and the live world is left untouched (a lab snapshot that fails after the
terrain was accepted rolls the terrain back).

What stays GDScript: the view scripts, backend choice and the thin port wrapper (engine side),
the lab's mana/material transaction (lab rules, not terrain rules), and `ridge_generator.gd`, a
**generated** height table of the baseline, needed because the plugin generates blocks on worker threads (and the
hybrid's base boxes use it). The table comes from `contracts/terrain/baseline-field-lab-v1.json`, which C# generates;
`tools/terrain/check_baseline.py` (run by CI through `compare.py`) and the Godot test (every cell against the port) fail on a drift.

## Open land around the lab (experiment)

The start argument `-- --land=closed`, else `MAO_LAND`, else the project setting `mao/land/name`, else `DEFAULT` in
`scripts/open_land.gd` chooses: `open` (the default) shows generated land in every direction, `closed` the scenery of the look
alone. Open land draws more and has not been measured on a graphics card yet; `closed` is there to compare. A look that cannot dress land always has closed scenery.
This does not decide how the game represents terrain: the land is only seen and walked on. It cannot be dug, and it is not saved.

- **The land** is seed 16 of [MAO.WorldGen](../labs/worldgen/README.md); the lab is a `Site` of that world, so its floor and
  hill keep their place. The editable 16x8x16 site, its rules and its saves are unchanged.
- **The stream** (`land/LandStream.cs`) makes chunks on a few worker threads, nearest first, then what the camera faces and what
  lies ahead of the movement. A set of chunks is handed over hidden and in small steps, about 2 ms a frame, then shown at once and
  faded in over the old set, so there is no hole while it loads. Fast flight gets coarser land first.
- **Collision** exists only near the player. If it is not ready where the player is about to go, the player is held in place.
- **Far away** the scene stays near its own origin: beyond 7.5 km everything moves by whole steps of 10 km. Saves hold places relative to the lab.
- `tests/test_open_land.gd` flies 3 km straight and in circles and checks ground, holes, hand-over, limits, saves and the shift.

## View and character

- `view/view.gd` places the camera and says what is aimed at, in both views; `view/boom.gd` keeps the camera out of walls, `view/follow.gd` lets it come a
  little after a run, a stop and a landing (off with calm effects, less with less camera shake). Third person only
  moves the camera: looking, walking, reach and saves are the same. The crosshair finds the point, then a second ray from the character's
  eyes decides about reach and about what is in the way.
- `view/view_settings.gd` holds the player's choices and, in `THIRD_PERSON_BY_DEFAULT`, the view a new player starts with (third person; tests that place the camera by hand set `starts_in_third`).
- `body/` is the character that is seen: see [body/README.md](body/README.md).
- `tests/test_view.gd` checks the key, equal aim in both views, reach, walls, the camera in narrow places, feet, hands, settings and how the camera follows.
- `tests/test_motion.gd` plays every move of the character on a bare floor (`motion_stage.gd`) and measures feet, joints and jumps between frames;
  `MOTION_TABLE=1` prints the numbers.

## Sound

`sound/lab_sound.gd` is called once each physics step and with the same plain events as the spell effects; nothing comes back from it, nothing is saved.

- **`sound/sound_table.gd`** has a row for every sound: files, bus, loudness, spread, distance, importance. Level changes belong there.
- **`sound/voices.gd`** plays them: a limited number at once, never the same one twice in a moment, no two equal variations in a row, a fade
  instead of a cut. **`sound/buses.gd`** has the buses (World with the Air in it, Magic, Interface) and a limiter. There is no music and so no bus for it.
- What is heard when: `body_sounds.gd` (steps by ground, landing, cloth), `spell_sounds.gd`, `thing_sounds.gd` (knocks, rolling), `item_sounds.gd` (hands and bag), `air_sounds.gd`
  (wind, animals, stream, fire, the strong places), `surroundings.gd` (closed places, under water, the grey world). `footfall()` is the one place
  that turns a step into a sound; when the avatar has a signal `footstep` it is used, otherwise the gait is watched.
- What the game tells (something found, a great place, a new level) sounds when its words appear (`ui/finding_notes.gd`, `ui/title_card.gd`),
  through `interface_sounds.gd`, which also has the buttons and the pages.
- **The end**: voices stop when they leave the tree, and the shell waits a moment for the sound thread, or the engine reports what still
  sounded as lost. `tools/ci/clean_exit.sh` leaves the game in every way and fails on anything left over.
- The ears are between the character's head and the camera, turned like the camera.
- **Files** are made by `tools/sound/make.py`; `sound/SOURCES.json` says for each whether it was made by script or comes from a recording, with
  link, author, licence and SHA-256. `tools/sound/check.py` measures them, `tools/sound/tour.gd` records a walk through the game and
  `tools/sound/listen.py` measures that. Numbers can find clicks and wrong levels, not whether it sounds good: that needs an ear.
- `tests/test_sound.gd` covers the table, the buses, the limits of the voices and that things sound when they happen.

## Things, bag and tools

The rules are in the core (`core/MAO.Core/Items/`, DESIGN 3.9): what kinds there are, the bag, what lies about, and that nothing is created or
lost. The scene asks and shows.

- `adapters/belongings.gd` wraps the bridge (`MagicBridge.Items.cs`); every model has its own as `model.belongings`.
- `items/handling.gd` takes, puts down, throws, uses and changes the tool; `loose_things.gd` keeps one body for each thing that lies about;
  `held_tool.gd` gives the tool to the character (`body/avatar.gd`, `give`); `item_spots.gd` says where the first things lie; `item_rules.gd` holds the scene's own numbers.
- `items/put_spot.gd` finds the place where a thing is put down: beside the character on the camera's side, where his hands reach, on the ground, free, and refused if there is none.
- A deed is decided at once and shown when the hands are there. `items/soon.gd` keeps what is still to be seen and heard, `items/carrying.gd` shows things
  between the ground, the hand and the bag, and the terrain port holds a change back from its view (`held_back`, `let_go`). A save, a load or a reset first shows it all
  (`handling.stop_and_show`).
- `items/blade_earth.gd` is the earth that is seen when the spade works: clods, dust and a load on the blade, in the colour of the ground. It covers the frame
  in which the ground changes, and with "Reduce flashes" (F4) there is none of it.
- `items/approach.gd` is the step he takes to a thing that is too far for his hand. Whatever the player does ends it.
- `items/evening_edge.gdshader` is the light on the upper edges of small things and of the tool in the hand, at dusk only.
- `look/item_shapes.gd` draws the things, `look/item_view.gd` gives them a look's surfaces, `look/item_stage.gd` shows one on its own.
- `ui/items/` holds their pictures, rendered from those shapes by `tools/screenshot/item_icons.gd`; run it again after changing a shape.
- `screens/bag/` is the bag page; `ui/tool_row.gd`, `ui/tool_wheel.gd` and `ui/gain_notes.gd` belong to the display in play.
- `scripts/site_work.gd` digs and fills: earth goes into the bag and comes out of it. The terrain rules are unchanged.

A new kind: a row in `ItemKinds.cs`, its name and an `about_` line in `scripts/workbench_text.gd`, a shape, a picture. `tests/test_items.gd` finds what is missing.

## Spell workbench

Tab opens an in-lab editor for Magic Graph spells (controls and limits in [PLAY.md](PLAY.md)). It is split so the rules stay in
the core: the document model is `core/MAO.Core/Graph/GraphEditor.cs` (engine-free, tested in `MAO.Core.Checks` as
`GRAPH-EDITOR`), `adapters/EditorBridge.cs` + `adapters/magic_editor_model.gd` only marshal it, and `scripts/spell_workbench.gd`
is a thin Control view (all text in `scripts/workbench_text.gd`). The view reaches the world only through Cast, which
calls the same `cast_graph` / `advance` as any other cast on the lab's beat clock (one beat per second while it runs,
or the Step button; it follows the approved boundary clock, so a reaction to a reading lands one beat later and time moves one beat at a time, D141 and D147); a refused cast never debits. The bridge's graph rows gained an `action` name, `ActiveInstances()` and `Instances()`
(read-only). The graph document is saved to its own file; a running spell is saved with the world (next section).
`tests/test_spell_workbench.gd` builds the view and drives it by emitting the controls' signals (counts: [CLAUDE.md](../CLAUDE.md)). How it looks is
checked by eye with `tools/screenshot`. The HUD and the workbench share one theme and one set of parts in `ui/` ([docs/LOOKS.md](../docs/LOOKS.md)). Limits: one running workbench spell at a time, contact is a distance proxy.

## Spell effects: a one-way view of results

After a cast or a beat is committed, `lab.gd` (`_show_results`) maps the result rows and readings to plain events with
`scripts/spell_events.gd` and hands them to the shared effects in `look/fx/` ([docs/LOOKS.md](../docs/LOOKS.md)). Nothing comes back:
effects cannot change the model, a save or a push. Two read-only bridge methods exist only for this: `Waits()` (pending deliveries of
running spells: beats and repeats left) and `NodeTargets(instance)` (which body a step names, because a result row names only the
step). `tests/test_fx.gd` covers the mapping, refusals, order against commits, load, caps, flashes and determinism. Limits: the hand is
a fixed point low in the view, there is no body or hand model; flames on a hot thing are a picture of its band, not a burning rule; a heated zone without a body in the lab shows nothing.

RMB opens the closer look (`scripts/inspect.gd`, `ui/inspect_panel.gd`): one reading by touch, kept as it was felt, shown as a coarse band and never as a
number. `tests/test_inspect.gd` covers what it says, what it calls unknown and every way it ends. The grey world around it is
`look/reading/` ([docs/LOOKS.md](../docs/LOOKS.md)).

One name at a time: `lab.gd` asks `view.aim()` once per physics step what is under the crosshair (`view/view.gd`, with a small
tolerance from `near_aim.gd`), and `scripts/gaze.gd` names it only after a steady look. Name, key prompt, crosshair, reading and cast
all use that one answer. Every time, distance and angle, for names and for the reading, is in `scripts/focus_rules.gd`. `tests/test_focus.gd` covers both.

## Mana from the world

`scripts/cultivation.gd` counts whole ticks of world time (the lab's physics step, so none while paused or closed) and tells the core where the
player is and what they do; the core decides what arrives and what sitting trains ([DESIGN 3.8](../docs/magic-graph/DESIGN.md)). `scripts/mana_places.gd`
holds where the strong places are and how far they reach, the core's `ManaPlaces` what they bring: a new kind of place is a row in each, and a
thing to look at in `look/strong_places.gd`. `scripts/breath.gd` is the rhythm: it runs by itself, or follows the player's own. Doing nothing trains too,
so no timing is ever needed. `tests/test_cultivation.gd` covers rates, both ways of concentrating, every way of getting up, the larger store, saves and
the pause. Limits: the streams are a picture of the rate, not of single mana; there is no body to sit down yet, only the eye sinks; places do not run dry.

## Input actions, refusal codes, the local log

- **Input**: every key is an Input Map action named in one table, `scripts/controls.gd` (the list with default keys is in
  [PLAY.md](PLAY.md)). Scripts ask `Controls.pressed(event, Controls.X)`; none names a `KEY_*` constant, and the tests drive
  actions, not key codes. Rebind by editing one row (or defining the action in `project.godot`); there is no rebinding UI.
- **Codes**: a refusal is a stable code (core `GraphReason` / `CastStatus` names in PascalCase, adapter codes in snake_case such
  as `busy`, `save_malformed`, `outside_site`). `MagicBridge` rows carry `code` beside the long-standing `status` word that the
  parity contract compares. One table, `scripts/workbench_text.gd` (`REASONS`), maps code to English; an unknown code is shown as
  "Refused (code X)". `last_load_error` is a code, `last_load_detail` its optional detail. Tests assert codes.
- **Log**: `scripts/event_log.gd`, off unless `MAO_LAB_LOG=1` or `-- --mao-log`; JSON lines in `user://mao-lab-events.jsonl`,
  256 KiB cap, one rotated file; codes and beats only, no paths or free text; no network. What it records is in PLAY.md.

## The things a spell can act on

Two tables name the same bodies, and `tests/test_lab_objects.gd` holds them together. The rules' side is the core's catalogue
(`LabBodies.cs`, [DESIGN 3.7](../docs/magic-graph/DESIGN.md)): heat capacity, and whether a push may move it. The scene's side is
`scripts/lab_objects.gd`: name, material, mass, collision shapes, starting place, and what hangs from what. `lab.gd` builds, names, saves,
restores and resets bodies from that table and names no body itself. Each body carries the metas `target_id` and `material` (stone, wood, metal, clay or cloth).
At the first physics step a ray finds the ground under each place, so the table holds heights over the ground. A body that falls out of the world
returns to its place. The pot over the fire is the one thermal zone with a body here (`potside`, its outside). Every mass, capacity and place is a temporary lab value.

## Saving a running spell (F5 / F9)

MAO.Core already wrote snapshot versions 2 and 3 (instances, pending deliveries with repeat counts, memory cells, beat; DESIGN 10) and
restored them under the no-replay rules; what was missing was the bridge and the lab. `MagicBridge.Snapshot()` now returns that snapshot as plain
data (version 1 exactly as before while nothing runs, version 2 or 3 with an `instances` list otherwise) and `Restore()` parses it strictly and
hands it to `MagicModel.TryRestore`, which keeps its all-or-nothing rules. The lab save has its **own version** (`LAB_SAVE_VERSION`): version 1
(the previous format) is read and migrated as "no running spell", version 2 adds the workbench run record (the facing used for push), version 3 holds a
place for every movable body (versions 1 and 2 only the two test stones; the others then start at their places), anything
newer is refused by name, and a version 1 lab save that carries instances is refused (that shape never existed). The world save stays version 2
and wraps the lab save, so terrain and material keep their own checks; the load is one transaction: terrain is imported first and put back when the
lab part is refused (now including the magic instances), and nothing else is touched until every part passed. After a load,
`spell_workbench.gd` follows the replaced model (`sync_to_model`): the running instance becomes the run on its saved target with a fresh clock, the trace
restarts with one line from `workbench_text.gd`, and a refused load shows its reason there too (`note_load_refused`). Save size with four running
18-node spells is checked in the test (limit 200000 bytes). `tests/test_graph_persist.gd` (44 checks) drives it all through the real lab and the
workbench's controls; the core side is `GRAPH-PERSIST` (51) and scenarios GS28-GS30. Not covered: a visual check of the overlay line, Windows, and
more than one running workbench spell (the core allows four instances; the overlay follows the first).

## Get started

The magic model is the C# [MAO.Core](../core/MAO.Core/README.md), behind a
GDScript wrapper and a C# bridge. There is no GDScript fallback: if the .NET
adapter cannot load, the lab fails visibly. (Until 2026-12-27 a Standard-Godot
GDScript mode existed; it was removed once the parity checks passed.)

1. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)
   and [Godot 4.8 .NET](https://godotengine.org/download/) (not Standard).
   Godot must be able to find `dotnet`: with a version manager, point
   `DOTNET_ROOT` at the real SDK directory (a shim is not enough).
2. Build the Godot .NET project:

   ```sh
   dotnet build game/MAO.WorldLab.csproj
   ```
3. Open `game/project.godot` in Godot **.NET** and press F5. The debug overlay
   (F3) shows the magic core **CSharp**.

## Controls

| Key | Action |
|---|---|
| WASD / mouse | Move, look; edges up to 0.25 m are walked over (`scripts/steps.gd`) |
| 1 / 2 / 3 | Heat / push / heat then push |
| Q / E | Toggle heat / push in recipe; insertion order determines execution |
| 4 / 5 | Experimental excavate / fill tools |
| LMB / RMB | Execute selected action / read target |
| F5 / F9 | Save/load integrated world |
| R | Reset world, keep existing save |
| Esc | Release cursor |
| F1 / F3 | Controls page / debug overlay |

Walk toward stones on the platform and aim within reach. Behind them is the
editable ridge. Approach its exposed side, select 4 and click to carve a block.
Select 5 to put retained material into an adjacent empty cell. Each operation
uses the SAME mana account as heat and push. Excavation costs 3 mana and retains
one voxel's worth of material; filling costs 2 mana and consumes one retained
unit. These are **temporary engineering tools**, not approved starter spell
primitives, economy or final material laws.

## Verification

```sh
dotnet build game/MAO.WorldLab.csproj
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_world.gd
# the spell workbench: model bridge, view tree, lab wiring (60/60)
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_spell_workbench.gd
# Magic Graph bridge (marshalling only; repeat, memory and snapshot of running instances): 41/41
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_bridge.gd
# F5/F9 with a running spell: the lab save, resume in the workbench, refusals change nothing: 44/44
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_persist.gd
# the terrain seam: backend choice, no-addon fallback, bounds guard, atomic refusals, saves (v1 migration), each backend
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_terrain_backends.gd
```

After the Magic Graph bridge wiring `test_world.gd` was re-run: 24/24 again. The composer still emits a legacy recipe through `Cast`; the graph entry points (`CastGraph`, `Advance`) are exercised by the bridge test and the workbench; running instances are part of the bridge snapshot and the world save (see above).

Executed 2026-12-27 on Linux with Godot 4.8 .NET and .NET SDK 10.0.405:
**24/24 integrated tests passed** (the 23 original tests plus one that checks the
wrapper's `MAX_MANA` against MAO.Core). Nothing needed fixing in the project or
bridge to get there; the first failure was environmental (Godot could not find
`dotnet` through a version-manager shim). The earlier GDScript-model results
(23/23 here, magic 25/25, terrain 22/22) are historical. Tests cover selection
and ordering, actual rigid body impulse, physics rays through an excavated
passage, shared mana accounting, no free terrain material on no-ops, unified
snapshot and disk reload, and rejection without mutation. No desktop/GPU
playtest or benchmark. CI compiles the adapter but does not run Godot (see
[the workflow](../.github/workflows/magic-core-checks.yml)).

Use a temporary save directory as shown; do not run the suite against personal
saves. Windows users should back up the lab's test save first.

## Boundaries

The lab uses synchronous single-threaded validation and debit,
coarse voxel mass bookkeeping, temporary costs and a two-action linear
recipe composer. It does not implement production spell graphs, scheduling,
material simulation, infinite terrain, physics rollback,
networked authority or full save recovery. One shared snapshot captures
magic (including a running spell) and rigid-body state, the terrain delta list and retained material. Loading
returns the player to the safe lab platform. Not verified: GPU rendering, any
Windows run, large worlds, plugin behaviour beyond this 16x8x16 site, performance
(headless only, no timing claims).

Next: typed amount ports and more node kinds in core, then the editor follows the palette automatically.
