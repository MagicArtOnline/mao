# MAO — World Lab 03

One runnable site combining the magic lab and editable terrain lab. The build
helper materializes a Godot project from the existing source modules: no
checked-in copies of their logic, and no edits to generated .build files.

## Get started

Requirements: Python 3 and Godot 4.8 Standard or .NET. From repository root:

```sh
python prototypes/world-lab/build.py --mode standard
godot --path prototypes/world-lab/.build/standard
```

Or open `prototypes/world-lab/.build/standard/project.godot` and press F5.
This path works with the Standard engine, and does not require .NET.

## Real C# backend (candidate; verification pending)

1. Install [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)
   and [Godot 4.8 .NET](https://godotengine.org/download/) (not Standard).
2. Verify `dotnet --version`; run the independent core checks:

   ```sh
   dotnet run --project prototypes/magic-core-dotnet/MAO.Core.Checks
   ```
3. Generate and build the actual Godot .NET project:

   ```sh
   python prototypes/world-lab/build.py --mode dotnet
   dotnet build prototypes/world-lab/.build/dotnet/MAO.WorldLab.csproj
   ```
4. Open `prototypes/world-lab/.build/dotnet/project.godot` in Godot **.NET**,
   build scripts in the editor if necessary and press F5. The HUD should
   explicitly show **[CSharp]**; this backend does not silently fall back to
   GDScript. To run the integrated suite use the Godot .NET executable, as
   shown under Tests. The generated C# project references the same real
   MAO.Core library through ProjectReference rather than duplicating it.

The standard project and .NET project use the same world scene and tests.
The .NET bridge is currently source-only: the workspace does not have a .NET
SDK or Godot .NET runner. Build and runtime verification are mandatory
before promoting it. The CI workflow runs the 24 core checks and compiles
the candidate adapter on Windows and Linux; an actual Godot .NET runtime
test is still required. The terrain occupancy model remains in GDScript
in both modes (not a full port of D51).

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
python prototypes/world-lab/build.py --mode standard
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path prototypes/world-lab/.build/standard --script res://tests/test_world.gd
```

**23/23 integrated tests passed** in Godot Standard 4.8 on Linux. The earlier
magic (25/25) and terrain (22/22) suites also passed. Tests cover selection and
ordering, actual rigid body impulse, physics rays through an excavated passage,
shared mana accounting, no free terrain material on no-ops, unified snapshot
and disk reload, and rejection without mutation. Total: 70 executed Godot
checks. No desktop/GPU playtest or benchmark.

For the .NET mode, use a temporary save environment and the actual Godot .NET
executable (replace GODOT_DOTNET with its path). First run the generate/build
commands above; open/import the project in its .NET editor if needed.

```sh
XDG_DATA_HOME="$(mktemp -d)" "$GODOT_DOTNET" --headless --path prototypes/world-lab/.build/dotnet --script res://tests/test_world.gd
```

Do not run either test mode against personal saves. Windows users should back
up the lab's test save first. The 23-test .NET mode remains unexecuted.

## Boundaries

The build helper is experimental integration scaffolding; generated output
is ignored. The lab uses synchronous single-threaded validation and debit,
coarse voxel mass bookkeeping, temporary costs and a two-action linear
recipe composer. It does not implement production spell graphs, scheduling,
material simulation, infinite terrain, Voxel Tools, physics rollback,
networked authority or full save recovery. One shared snapshot captures
magic and rigid-body state, terrain deltas and retained material. Loading
returns the player to the safe lab platform. Terrain source and rendering
remain in the temporary Godot/GDScript layer. The two modes share the same
lab save name; use separate test user-data directories when comparing them.

Next: compile and exercise .NET adapter, run backend parity, evaluate actual
Voxel Tools compatibility, then expand actions to typed graph inputs and
condition/timing nodes rather than hardcoding further spell recipes.
