# MAO — Terrain Voxel Tools evaluation (spike 02b)

Repeats the acceptance scenarios of [Terrain Sandbox 02](../terrain-sandbox/README.md) with the
**real Voxel Tools plugin** (Zylann/godot_voxel, GDExtension release `v1.7x`) instead of the
hand-made chunk mesher. This is an evaluation, not a terrain decision; see
[RECOMMENDATION.md](RECOMMENDATION.md). No GPU, no display, no manual playtest.

## Run

```sh
./setup.sh                 # gh release download v1.7x, verifies SHA-256, unzips into ./addons (git-ignored, ~54 MB)
./run_tests.sh godot       # Godot 4.8 Standard (GDScript)
DOTNET_ROOT=... ./run_tests.sh godot-mono   # Godot 4.8 .NET editor, same GDScript test
csharp-smoke/run.sh        # builds + runs a 2-check C# test through the reflection-only API
```

`run_tests.sh` does one `--import` pass first: a fresh clone has no `.godot/extension_list.cfg`, and without
it the extension classes do not exist at script parse time (we hit exactly that: "Identifier VoxelTerrain
not declared"). That `--import` process exits with a core dump on this box (after finishing the import);
normal `--script` runs exit cleanly.

## What was actually run (Godot 4.8-stable official, Linux, headless)

| Run | Result |
|---|---|
| `tests/test_terrain_voxeltools.gd` on `godot` 4.8 Standard | **20/20 checks passed** |
| the same test on `godot-mono` 4.8 .NET (GDScript, C# not involved) | **20/20 checks passed** |
| `csharp-smoke` on `godot-mono` 4.8 (dotnet 10.0.405, C# calling the plugin) | **2/2 checks passed** |

Scenarios reproduced with plugin APIs: generator-made stepped ridge (`VoxelGeneratorScript`), physics ray
hits the ridge at z=11, four cells dug across a block seam, ray reaches z=7, roof intact, fill returns z=11,
`save_modified_blocks()` to `VoxelStreamSQLite`, fresh terrain from the same database reproduces z=7.
The 16-voxel block seam is placed at site z=8 (world z offset 8) to match the sandbox's chunk seam.

Mapping from the sandbox's 22 checks (not 1:1):

| Sandbox check | Here |
|---|---|
| ridge, tunnel/roof, ray z=11 / z=7, fill z=11, reload z=7, no-op/foundation/out-of-bounds | ported (20-check suite). Foundation, no-op and out-of-bounds are **app policy in `game/site.gd`**, not plugin features |
| delta snapshot restore, malformed delta rejected, other-site rejected | **not ported**: the plugin stores whole modified blocks in its stream, not named deltas; there is no equivalent validation API to test |
| edit invalidates face neighbours not diagonal; chunks have meshes+shapes; chunk neighbours really rebuilt | **not ported**: internal to the plugin. Replaced by a behavioural proof (ray sees the tunnel on both sides of the seam) |
| placement cannot intersect the player; `surface_cell` faces | placement rule not ported (game logic). Face selection ported with `VoxelTool.raycast` |

Observed plugin behaviour worth knowing (printed as INFO, not counted): `is_area_editable()` returned
`true` even for an area far outside `VoxelTerrain.bounds`, and `set_voxel` inside an already-loaded block but
outside `bounds` was applied. Keep your own world-bounds guard.

## Measurements (headless; Godot dummy renderer, **no GPU numbers**)

Same scenario in `bench/bench_voxeltools.gd` and `bench/bench_handmade.gd` (the latter runs the unchanged
sandbox): dig 4 cells across the seam, wait until a physics ray sees the change, fill back; 20 cycles, one
run each on a shared dev box, so treat as order-of-magnitude.

| | Hand-made (GDScript mesher) | Voxel Tools 1.7x |
|---|---|---|
| 4-cell edit, call cost on main thread | median 18.1 ms (sync mesh + trimesh rebuild) | median 0.0 ms (async, p95 0.1 ms) |
| edit until physics ray sees it | median 20.7 ms, p95 24.6 | median 13.8 ms, p95 20.8 (quantised by the 60 Hz physics tick) |
| startup to meshed + collidable | about 21-28 ms | about 118-132 ms |
| process RSS before/after build | 119 to 126 MB | 131 to 136 MB |
| save of 4 edits | 188 bytes (deltas) | 20,480 bytes (SQLite file, page-granular) |
| save of 28 edits | 716 bytes | 20,480 bytes (unchanged: pages not full) |

Caveats: the hand-made site is 2,048 cells and rebuilds every affected 8x8x8 chunk synchronously; its cost
grows with chunk size and would not scale. Voxel Tools numbers are for one 16x16x16-block pair, in which
meshing happens on worker threads. Neither says anything about large worlds, GPU time, or LOD.

## Layout

`game/ridge_generator.gd` (generator), `game/site.gd` (wiring + app policy), `tests/`, `bench/`,
`csharp-smoke/` (separate Godot .NET project built in a temp copy), `setup.sh`, `run_tests.sh`.

## Terrain port, contract test and the third option (2026-12-27, after D140)

The engine-independent port is [`../terrain-core-dotnet`](../terrain-core-dotnet/README.md). Here:
`game/terrain_delta.gd` (GDScript twin of its delta model), `contract/` (one scenario runner, three backends),
`game/hybrid_terrain.gd` (third option), `bench/bench_delta_save.gd`.

```sh
../terrain-core-dotnet/run_all.sh                         # C# checks, contract on all backends, the 20-check suite
contract/run_backend.sh <handmade|voxeltools|hybrid> out.json godot-std   # one backend
```

| Run (Godot 4.8 Standard, headless, 2026-12-27) | Result |
|---|---|
| existing `tests/test_terrain_voxeltools.gd` | 20/20 passed (unchanged) |
| C# `MAO.Terrain.Checks` (incl. 74-step scenario) | 21/21 passed |
| scenario on hand-made sandbox via thin adapter | 74/74 steps match expectations |
| scenario on Voxel Tools backend + full-site plugin-vs-delta sweep after every step + out-of-bounds check | 3/3 (74 steps, 74 sweeps, 1 check) |
| scenario on hybrid backend + sweep + 11 extra checks | 13/13 |
| `compare.py`: normalized traces vs the C# delta model | 0 divergences in all three; 15 hand-made refusals carry no reason |

Facts about the backends:
- **Voxel Tools backend**: every edit is validated and recorded by our delta list first; only the cells it reports
  as changed reach `VoxelTool.set_voxel`. No SQLite stream is used; save = the delta list, load = replay onto a fresh
  terrain. The plugin's own state equalled the delta list after all 74 steps. The out-of-bounds write the plugin
  accepts is refused before it gets there.
- **Hand-made adapter** only maps statuses, validates box edits itself (the sandbox has no box edit) and converts the
  list to the sandbox snapshot. `restore()` returns a bool, so it cannot name reasons, and a Dictionary cannot hold a
  duplicate cell, so the adapter's conversion (not the sandbox) refuses duplicates. The sandbox is unmodified.
- **Hybrid (third option)**: base = heightfield compiled to `BoxShape3D` prisms (collision only, our data); a Voxel
  Tools terrain is created only on the first edit, bounded to the edited 16-voxel block(s). Verified: a fresh site has no
  plugin terrain; one dig activates region 1 only, region 0 keeps colliding through base boxes; the plugin bound snaps
  to the 16-voxel block grid (so the smallest plugin unit is a block, not a cell); digging across the seam activates
  region 2 and the ray reaches z=7. Hand-over from base boxes to the plugin collider waits until a probe ray on the
  plugin's own collision layer hits. Not verified or not built: smooth/SDF meshing, base *visual* meshes, regions
  returning to base-only after edits are reverted (once active a region stays active), non-contiguous regions (bounds
  are a union box), a real heightmap larger than 16x16, GPU, `HeightMapShape3D` (not used: it interpolates between
  samples and cannot give stepped cliffs; reasoning only, not tested).

### Re-measurement with the delta list as save format (headless, no GPU, one run of 10 trials, 60 Hz tick quantised)

| | Earlier (SQLite stream / hand-made snapshot) | Delta list (this run) |
|---|---|---|
| save, 4 edits | 20,480 bytes SQLite; hand-made snapshot 188 bytes | **106 bytes** (JSON text) |
| save, 26 edits (earlier row said 28; overlapping cells make it 26) | 20,480 bytes; hand-made 716 bytes for 28 | **418 bytes** |
| load to ray: fresh Voxel Tools site already meshed, import list, until ray z=7 | not measured earlier (startup to meshed 118-132 ms) | median 20.7 ms (min 13.3, max 20.8) |
| same, hybrid (includes activating a region and the plugin meshing it) | n/a | median 96.6 ms (min 89.6, max 96.8) |
| hybrid first edit in a fresh region until plugin collider live (single run) | n/a | about 97-103 ms; later edits in a live region 35 us call cost |

The voxeltools "load" excludes building and meshing the site (separate 118-132 ms startup); the hybrid figure includes it
for the edited region only. Sizes compare different encodings (JSON text vs binary `store_var`), so only the order of
magnitude against SQLite's 20 KB pages is meaningful.
