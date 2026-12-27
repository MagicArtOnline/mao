# contracts/spell-graph

| File | What | Version |
|---|---|---|
| `SCENARIOS.json` | 27 executable spell-graph scenarios (GS01-GS27; GS21-GS27 add repeating waits and remembered cells) | `mao.graph-scenarios/1` |
| `SCENARIOS.md` | the same scenarios as prose, with the format description | follows the JSON |
| `legacy-golden.txt` | 4480 rows: the legacy `MagicModel.Cast` behaviour captured before the graph work | fixed capture |

- **Owner**: [docs/magic-graph/DESIGN.md](../../docs/magic-graph/DESIGN.md) (rules) and
  [IMPLEMENTATION-PLAN.md](../../docs/magic-graph/IMPLEMENTATION-PLAN.md). Numbers are the lab constants of `MagicModel`.
- **Consumers**: `core/MAO.Core.Checks` (the csproj copies both files next to the executable; they print as
  `SCENARIOS 27/27` and `LEGACY-GOLDEN 4480/4480`). No GDScript runner reads them.
- `legacy-golden.txt` may only be regenerated (`--emit-legacy-golden`) against the pre-graph `Cast`; see
  `core/MAO.Core.Checks/LegacyGolden.cs`.
