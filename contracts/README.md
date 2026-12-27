# contracts/ — language-neutral data

Behaviour with more than one implementation is pinned by **data**, not by code. Everything here is plain
JSON or text, read by a runner on each side and compared automatically. Nothing in this folder depends on
any code, and it is the only place these files live (the runners find them here; there are no copies).

| Folder | Contract | Format / version | Consumed by |
|---|---|---|---|
| [`spell-graph/`](spell-graph/README.md) | 27 executable spell-graph scenarios, plus the legacy-`Cast` golden table | `mao.graph-scenarios/1`; `legacy-golden.txt` | `core/MAO.Core.Checks` |
| [`terrain/`](terrain/README.md) | the 74-step terrain contract and the golden traces of the three Godot backends | `schema 1`, baseline `field-lab-v1` | `core/MAO.Terrain.Checks`, `tools/terrain/compare.py`, `labs/terrain-voxeltools/contract/` |
| [`parity/`](parity/README.md) | 28 magic-model scenarios and the GDScript reference model's output | `format 1` | `tools/parity/run.py` (C# runner and GDScript runner) |

## Rules

- **Owner**: the design text each file comes from (listed per folder). A scenario changes only together with
  that text, and the commit says why. A golden file is rewritten only by its runner (`--update-golden`) after a
  reviewed change, never by hand.
- **Versions are explicit.** A format change is a new version string plus a migration, not an in-place edit
  (see `AGENTS.md`). Runners must reject a version they do not know.
- Contracts are proposals for the experiments they serve; they are not approved decisions (no D-record yet).
