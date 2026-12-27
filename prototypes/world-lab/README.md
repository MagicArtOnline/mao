# MAO — World Lab 03

One runnable site combining the magic lab and editable terrain lab. The build
helper materializes a Godot project from the existing source modules: no
checked-in copies of their logic, and no edits to generated .build files.

## Get started

The magic model is the C# [MAO.Core](../magic-core-dotnet/README.md), behind a
GDScript wrapper and a C# bridge. There is no GDScript fallback: if the .NET
adapter cannot load, the lab fails visibly. (Until 2026-12-27 a Standard-Godot
GDScript mode existed; it was removed once the parity checks passed.)

1. Install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)
   and [Godot 4.8 .NET](https://godotengine.org/download/) (not Standard).
   Godot must be able to find `dotnet`: with a version manager, point
   `DOTNET_ROOT` at the real SDK directory (a shim is not enough).
2. Generate and build the Godot .NET project (`--mode dotnet` is the default and
   only mode):

   ```sh
   python prototypes/world-lab/build.py
   dotnet build prototypes/world-lab/.build/dotnet/MAO.WorldLab.csproj
   ```
3. Open `prototypes/world-lab/.build/dotnet/project.godot` in Godot **.NET** and
   press F5. The HUD shows **[CSharp]**. The generated project references the same
   MAO.Core library through ProjectReference rather than duplicating it.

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
python prototypes/world-lab/build.py
dotnet build prototypes/world-lab/.build/dotnet/MAO.WorldLab.csproj
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path prototypes/world-lab/.build/dotnet --script res://tests/test_world.gd
# Magic Graph bridge (marshalling only, added 2026-12-27): 8/8
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path prototypes/world-lab/.build/dotnet --script res://tests/test_graph_bridge.gd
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
[the workflow](../../.github/workflows/magic-core-checks.yml)).

Use a temporary save directory as shown; do not run the suite against personal
saves. Windows users should back up the lab's test save first.

## Boundaries

The build helper is experimental integration scaffolding; generated output
is ignored. The lab uses synchronous single-threaded validation and debit,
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
