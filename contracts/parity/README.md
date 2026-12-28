# contracts/parity

| File | What | Version |
|---|---|---|
| `scenarios.json` | 33 scenarios, 295 steps for the magic model (cast, spend, snapshot, restore) | `format 1` |
| `gdscript.json` | committed output of the GDScript reference model (`labs/magic-sandbox`) on those scenarios | follows the scenarios |

- **Owner**: `labs/magic-sandbox` defines the reference behaviour; `core/MAO.Core` must match it except for
  the divergences declared in the scenarios (`known_divergence`, 3 today).
- **Consumers**: `tools/parity/run.py`: the C# runner (`tools/parity/Parity.CSharp`) always, the GDScript
  runner with `--live`, the real C# bridge in `game/` with `--live --bridge`. `gdscript.json` is rewritten
  only by `--live --update-golden` after review.
