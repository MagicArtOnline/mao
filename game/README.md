# MAO — World Lab 03

One runnable site combining the magic lab and editable terrain lab. Since the
repository restructure this folder **is** the Godot project (open `game/project.godot`);
it references [MAO.Core](../core/MAO.Core/README.md) through a ProjectReference in
`MAO.WorldLab.csproj`. The former `build.py` file-copy assembly is gone.

Layout: `scripts/` (lab, world, chunk view, site work, the spell workbench view and its text table), `scenes/`,
`adapters/` (`MagicBridge` + its GDScript wrapper, the only code that touches MAO.Core;
`TerrainBridge` + `terrain_port.gd`, the only code that touches MAO.Terrain; the two Voxel
Tools views), `tests/`. `scripts/lab.gd` and `chunk_view.gd` began as copies of the frozen
spikes in `labs/` and are the game's own now: nothing outside `labs/` and `tools/` may
depend on `labs/`.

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
copies it to `game/addons/` (then open or `--import` the project once). The HUD shows the backend.

**Saves** are version 2: `{version, lab, terrain: <delta list text>, material}`. Version 1 (the
old Vector3i-keyed terrain snapshot) is migrated into a delta list on load; a newer version, an
unknown baseline, a forged material count or any invalid list is refused with a reason
(`last_load_error`), and the live world is left untouched (a lab snapshot that fails after the
terrain was accepted rolls the terrain back).

What stays GDScript: the view scripts, backend choice and the thin port wrapper (engine side),
the lab's mana/material transaction (lab rules, not terrain rules), and `ridge_generator.gd`, a
**copy** of the baseline needed because the plugin generates blocks on worker threads (and the
hybrid's base boxes use it); the test compares every cell of it with the port, so a drift fails.

## Spell workbench

Tab opens an in-lab editor for Magic Graph spells (controls and limits in [PLAY.md](PLAY.md)). It is split so the rules stay in
the core: the document model is `core/MAO.Core/Graph/GraphEditor.cs` (engine-free, tested in `MAO.Core.Checks` as
`GRAPH-EDITOR`), `adapters/EditorBridge.cs` + `adapters/magic_editor_model.gd` only marshal it, and `scripts/spell_workbench.gd`
is a thin Control view (all text in `scripts/workbench_text.gd`). The view reaches the world only through Cast, which
calls the same `cast_graph` / `advance` as any other cast on the lab's beat clock (one beat per second while it runs,
or the Step button); a refused cast never debits. The bridge's graph rows gained an `action` name, `ActiveInstances()` and `Instances()`
(read-only). The graph document is saved to its own file; a running spell is saved with the world (next section).
`tests/test_spell_workbench.gd` builds the view and drives it by emitting the controls' signals: 60/60. **No screenshot was
possible here**: nothing visual is claimed. Limits: one running workbench spell at a time, contact is a distance proxy, graph
instances are still not in the bridge snapshot (a world save taken mid-spell does not keep the running spell).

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
3. Open `game/project.godot` in Godot **.NET** and press F5. The HUD shows
   **[CSharp]**.

## Controls

| Key | Action |
|---|---|
| WASD / mouse | Move, look |
| 1 / 2 / 3 | Heat / push / heat then push |
| Q / E | Toggle heat / push in recipe; insertion order determines execution |
| 4 / 5 | Experimental excavate / fill tools |
| LMB / RMB | Execute selected action / read target |
| F5 / F9 | Save/load integrated world |
| R | Reset world, keep existing save |
| Esc | Release cursor |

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
# Magic Graph bridge (marshalling only, added 2026-12-27, repeat and memory cases added after): 12/12
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_bridge.gd
# the terrain seam: backend choice, no-addon fallback, bounds guard, atomic refusals, saves (v1 migration), each backend
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_terrain_backends.gd
```

After the Magic Graph bridge wiring `test_world.gd` was re-run: 24/24 again. The composer still emits a legacy recipe through `Cast`; the graph entry points (`CastGraph`, `Advance`) are only exercised by the bridge test, and graph instances are not part of the bridge snapshot.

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
magic and rigid-body state, the terrain delta list and retained material. Loading
returns the player to the safe lab platform. Not verified: GPU rendering, any
Windows run, large worlds, plugin behaviour beyond this 16x8x16 site, performance
(headless only, no timing claims).

Next: typed amount ports and more node kinds in core, then the editor follows the palette automatically.
