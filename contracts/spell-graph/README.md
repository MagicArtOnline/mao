# contracts/spell-graph

| File | What | Version |
|---|---|---|
| `SCENARIOS.json` | 68 executable spell-graph scenarios (GS01-GS30; GS21-GS27 add repeating waits and remembered cells, GS28-GS30 persistence of a running spell, GS31-GS39 the boundary scheduler, atomic units and consecutive time, GS03R-GS28R the boundary successors of the eight legacy scenarios the approved records contradict, GS40-GS51 the opt-in source ledger, GS60-GS67 thermal zones and typed observations, GS70 the ledger with thermal zones) | `mao.graph-scenarios/4` |
| `SCENARIOS.md` | the same scenarios as prose, with the format description | follows the JSON |
| `legacy-golden.txt` | 4480 rows: the legacy `MagicModel.Cast` behaviour captured before the graph work | fixed capture |

- **Owner**: [docs/magic-graph/DESIGN.md](../../docs/magic-graph/DESIGN.md) (rules) and
  [IMPLEMENTATION-PLAN.md](../../docs/magic-graph/IMPLEMENTATION-PLAN.md). Numbers are the lab constants of `MagicModel`.
- **Consumers**: `core/MAO.Core.Checks` (the csproj copies both files next to the executable; they print as
  `SCENARIOS 68/68` and `LEGACY-GOLDEN 4480/4480`). No GDScript runner reads them.
- `legacy-golden.txt` may only be regenerated (`--emit-legacy-golden`) against the pre-graph `Cast`; see
  `core/MAO.Core.Checks/LegacyGolden.cs`.
