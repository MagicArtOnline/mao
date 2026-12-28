# MAO.Terrain — engine-independent Terrain port (prototype)

The small `Terrain` interface that [D140](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/decisions/D140-APPROVED.md) asks for, as plain C#
(.NET Standard 2.1, C# 10, nullable, no NuGet packages, no Godot references). An experiment, not a terrain
decision. Engine adapters implement the same behaviour; the delta list is the single source of truth for
saved edits, so any plugin cache (e.g. Voxel Tools' SQLite stream) is disposable.

Surface (`ITerrain`): `IsSolid`, `Edit` (one cell), `EditBox` (atomic bounded volume), `Raycast`
(via `ITerrainRayProvider`, implemented by the engine adapter; a grid walker is built in), `Export`/`ExportJson`,
`Import`/`ImportJson` (the result lists the `Changed` cells, the symmetric difference with the previous state, ascending), `ExportChunk`/`EditedChunks` (a per-chunk view of the same delta list; `ChunkKey.Of(cell, size)` is floor division in `long`, the size is always an argument and the terrain stores no chunks), and `Validate` (the status `Edit` would give, nothing changed, so a caller can check its own preconditions in the terrain's order). The game lab reaches this through `game/adapters/TerrainBridge.cs`. Edits return explicit statuses (`ok`, `no_change`, `outside_site`, `foundation_locked`,
`invalid_volume`, `volume_too_large`); the bounds guard lives here because the plugin has none.
Import validates everything into a scratch copy and replaces the model only on success (`version_mismatch`,
`baseline_mismatch`, `malformed`, `too_many_edits`, `out_of_bounds`, `foundation_locked`, `redundant_edit`,
`duplicate_edit`). A null text is `malformed`; a text longer than its edit cap allows (96 characters per possible edit plus a header) is `too_many_edits` before it is parsed; numbers follow the JSON grammar (no leading zeros, nothing that overflows). Export is canonical (ascending x,y,z; fixed key order), so it is deterministic and independent
of edit order and of any mesher. Integral floats (`7.0`) count as integers, because GDScript's JSON cannot tell.

```
{"version":1,"baseline":"field-lab-v1","edits":[[7,2,7,false],[7,2,8,false]]}
```

## Run

```sh
dotnet run --project core/MAO.Terrain.Checks -c Release # 22 checks incl. the 74-step scenario
python3 tools/terrain/compare.py                          # C# vs committed golden traces (what CI runs)
tools/terrain/run_all.sh                                # also runs every Godot backend if Godot + addon exist
```

[`contracts/terrain/terrain-contract.json`](../../contracts/terrain/README.md) is the language-neutral acceptance data (ridge z=11, four-cell dig across the
chunk seam, ray z=7, fill z=11, save/reload z=7, 16 refused imports with no mutation, out-of-bounds, box edits).
`contracts/terrain/golden/*.json` are normalized traces of the Godot backends (`tools/terrain/compare.py --live --update-golden` regenerates them).
Godot-side runner and backends: [`../terrain-voxeltools/contract/`](../../labs/terrain-voxeltools/README.md).
