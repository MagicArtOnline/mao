# MAO — World Lab 03

One runnable site combining the magic lab and editable terrain lab. Since the
repository restructure this folder **is** the Godot project (open `game/project.godot`);
it references [MAO.Core](../core/MAO.Core/README.md) through a ProjectReference in
`MAO.WorldLab.csproj`. The former `build.py` file-copy assembly is gone.

Layout: `scripts/` (lab, world, terrain model, chunk view, site work), `scenes/`,
`adapters/` (the C# `MagicBridge` and its GDScript wrapper, the only code that touches
MAO.Core), `tests/`. `scripts/lab.gd`, `terrain_model.gd` and `chunk_view.gd` began as
copies of the frozen spikes in `labs/` and are the game's own now: nothing outside
`labs/` and `tools/` may depend on `labs/`.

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
# Magic Graph bridge (marshalling only, added 2026-12-27, repeat and memory cases added after): 12/12
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_graph_bridge.gd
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
material simulation, infinite terrain, Voxel Tools, physics rollback,
networked authority or full save recovery. One shared snapshot captures
magic and rigid-body state, terrain deltas and retained material. Loading
returns the player to the safe lab platform. Terrain source and rendering
remain in the temporary Godot/GDScript layer.

Next: evaluate actual
Voxel Tools compatibility, then expand actions to typed graph inputs and
condition/timing nodes rather than hardcoding further spell recipes.
