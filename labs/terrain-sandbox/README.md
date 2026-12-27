# MAO — Terrain Sandbox 02

A separate, runnable Godot feasibility experiment for D53: carve and tunnel
through one small site before designing procedural/infinite terrain. The actual
Voxel Tools plugin is not installed in the workspace. This uses a deliberately
bounded reference implementation, NOT Voxel Tools (and not a recommendation to
maintain a custom production voxel engine).

## Run

Open `project.godot` using Godot 4.8 Standard and press F5, or run:

```sh
godot --path .
```

Approach the stepped ridge, look at its exposed side, and hold your cursor on
blocks. Each click removes one voxel. Remove a lower row without removing the
roof; walk through the passage if it is large enough for the capsule. Right
click adds one block on the adjacent face.

| Input | Function |
|---|---|
| WASD / mouse | Walk / look |
| Space | Jump |
| Left click | Excavate target |
| Right click | Fill adjacent empty cell |
| F5 / F9 | Save / load terrain changes |
| R | Reset site, retain save |
| Esc | Release cursor; click to recapture |

## What this proves

- 16 × 8 × 16 cell model (2,048 cells), one stepped ridge and four horizontal
  chunks of 8 × 8 × 8. Excavation is genuinely 3D: the roof can stay above
  removed interior cells.
- Occupancy state independent from the scene; mesh emits only exposed faces.
  Mesh and static trimesh collision are rebuilt for edited chunks and face
  neighbors, including chunk boundaries, not diagonal or unrelated chunks.
- Binary versioned save stores deltas relative to a named initial site rather
  than serializing geometry. Restore validates all edits before changing live
  terrain, regenerates render/collision and returns player to the safe platform.
- Out-of-bounds edits, no-ops, locked foundation, invalid saves and adding
  blocks overlapping the player are handled explicitly.

## Headless tests

Use a separate user data directory to avoid modifying an existing lab save:

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://tests/test_terrain.gd
```

**22/22 checks passed** in Godot 4.8.stable.official.6b1d9928d on Linux.
Among them: a real physics ray hits the ridge at z=11, then reaches z=7 after
opening four subterranean cells across a chunk seam; filling the entrance
returns the hit to z=11; loading the saved deltas restores the z=7 hit.
No GPU/manual desktop playtest or benchmark was performed.

## Limits / next gate

This spike proves the geometry/collision/persistence requirements only. It
does not prove Voxel Tools compatibility, GPU performance, streaming, caves
in unlimited worlds, smooth contours, LOD, multiplayer, concurrent edits,
material simulation, or the actual earth spell. Dig/fill are engineering
controls, with no mana cost; the locked bottom is a test-site safety constraint,
not the game world's rule. The synchronous per-chunk mesh generator is not
a production terrain engine.

Next: use an official Voxel Tools build matching the chosen Godot version,
including its .NET compatibility, and repeat the same acceptance scenarios
with real plugin APIs; choose terrain representation after evidence. See
[the Voxel Tools documentation](https://voxel-tools.readthedocs.io/en/latest/).

See [World Lab 03](../../game/README.md) for the game that started from these components with shared magic energy, temporary excavation/fill tools, material accounting, and one integrated save.
