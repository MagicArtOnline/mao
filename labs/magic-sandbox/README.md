# MAO — Magic Sandbox 01

> **Historical spike, superseded by [MAO.Core](../../core/MAO.Core/README.md).**
> Since 2026-12-27 the [World Lab](../../game/README.md) runs the C# core only. This
> folder stays runnable as the first experiment and as the **parity reference**:
> [tools/parity](../../tools/parity/README.md) compares its `core/magic_model.gd` with MAO.Core.
> Do not build new features on it, and do not treat it as a production path.

First runnable, isolated technical spike. Authorized after the 2026-12-26 engine
discussion (desktop Godot, C#/.NET preferred for the production core). This
workspace has standard Godot 4.8, not the .NET editor or SDK, so the spike uses
GDScript **temporarily**. Do not treat this language, numeric balance, UI, or
test-room contents as approved production design.

## Run

Open `project.godot` with Godot 4.8 (standard edition), then press F5
to run the main scene, or from this directory:

```sh
godot --path .
```

Walk toward either stone, look down at it until IN REACH, and cast. Try Heat +
Push on the fixed bench to see the heat succeed while push fails.

| Control | Action |
|---|---|
| WASD / mouse | Move / look |
| 1 | Heat |
| 2 | Push |
| 3 | Heat + Push |
| Left mouse | Cast |
| Right mouse | Read coarse heat category in reach |
| F5 / F9 | Save / load committed lab state |
| R | Reset lab, retain existing save |
| Esc | Release mouse; LMB recaptures |

## Architecture

- `core/magic_model.gd`: pure-data model (no scene graph or physics calls).
  Fixed integer mana, local targets and temperatures, a bounded list of
  independent branches, atomic energy debit on accepted effects, explicit
  rejection reasons, versioned snapshot validation. Heat adds a dose divided by
  material heat capacity; it does not set a desired temperature.
- `game/lab.gd`: Godot adapter, camera/character, ray and reach check, physical
  bodies, impulse and opposing player recoil, HUD, save file, visual feedback.
- `tests/test_sandbox.gd`: standalone headless suite with model cases and
  integration tests that run actual engine physics and disk persistence.

## Tests

Run with a separate user data directory to avoid overwriting a personal lab
save (the suite intentionally exercises the same save/load code):

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://tests/test_sandbox.gd
```

On Windows, set a temporary user-data location or back up the lab save before
running the suite. Results on the workspace Linux environment: Godot
`4.8.stable.official.6b1d9928d`, **25/25 checks passed**; startup also completed
without script errors. No GPU/display or Windows playtest was available.

## Scope and limitations

- Experimental slice of SA08/SA09 and part of SA01/SA02, D135 and D137. A contact
  proxy radius of 2.4 m from the camera, and bench material are placeholders.
  The player sees cool/warm/hot categories, not precise internal temperature.
- Ordered independent branches only, no general graph editor, conditional logic,
  knowledge progression, concurrent source scheduling or autonomous effects.
  Order affects allocation when mana is limited; do not extrapolate this
  prototype to D78–83 concurrency.
- Heat cap, costs, thermal capacities, impulse and recoil approximation are
  lab-only knobs. No heat diffusion, cooling, combustion, mana regeneration,
  reaction ledger or rigorous physical energy conservation. The adapter trusts
  its contact check; this is not a server authority implementation.
- Save stores mana, heat, cast count, selected recipe, player pose, recoil,
  rigid-body pose and velocities, without replaying a cast. It is an experiment
  with one local versioned save, not an atomic world database or production
  recovery system; player movement velocity, interrupted actions, and more
  complex state are outside this slice.
- No external assets or plugins. Primitive graybox scene; not an art target.
- Next acceptance gates: (1) install Godot .NET + compatible SDK and port the
  isolated model into a pure C# library, move tests with it, run the adapter;
  (2) test editable voxel terrain with real Voxel Tools (chunk modification,
  tunnel/collision, save/load, plugin/version compatibility); (3) manual
  Windows/Linux input and rendering checks. No final engine lock before evidence.


## Follow-up experiments

- [C# core](../../core/MAO.Core/README.md): the port that replaced this model (24/24 checks, parity-tested against it).
- [Terrain Sandbox 02](../terrain-sandbox/README.md): separate runnable site, 22/22 terrain headless checks; actual Voxel Tools integration remains pending.

The [World Lab](../../game/README.md) started from this folder's `game/lab.gd` (the game now keeps its own copy in `game/scripts/`), but its magic model is now the C# core; `core/magic_model.gd` here is no longer part of that project. The original suites remain runnable (25/25 on 2026-12-27, after the parity-found fix below).

Change after the parity run: `restore()` now rejects a mistyped `version`, `capacity` or `movable` instead of raising a script error.
