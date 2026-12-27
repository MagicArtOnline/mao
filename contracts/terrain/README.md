# contracts/terrain

| File | What | Version |
|---|---|---|
| `terrain-contract.json` | the shared scenario: 74 steps on baseline `field-lab-v1` (ridge, dig across the chunk seam, ray, fill, save/reload, refused imports) | `schema 1` |
| `golden/handmade.json`, `voxeltools.json`, `hybrid.json` | normalized traces of the three Godot-side backends on that scenario | follows the scenario |

- **Owner**: the terrain experiment (D140 covers its direction only); the delta list format is the
  `{"version":1,"baseline":"field-lab-v1","edits":[...]}` export described in
  [core/MAO.Terrain](../../core/MAO.Terrain/README.md).
- **Consumers**: `core/MAO.Terrain.Checks` (finds `contracts/terrain/terrain-contract.json` by walking up from
  its output folder), `tools/terrain/compare.py` (C# live vs the golden traces; `--live` re-runs the Godot
  backends and fails on a stale golden; `--update-golden` rewrites it), and the Godot runner
  `labs/terrain-voxeltools/contract/` (which is handed the scenario path).
