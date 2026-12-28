# MAO.SourceLedger — isolated source scheduler experiment

Engine-independent .NET Standard 2.1, no packages. This is **not** part of Magic Graph by default: `MAO.Core` can put it behind the model's mana as an opt-in profile, see [SOURCE-SEAM](../../docs/magic-graph/SOURCE-SEAM.md). It is not wired into the game or any shipped save format; this module's own checks and fixtures are unchanged. The design authority is the private planning repository; see [D81–D83](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/decisions/SOURCE-QUEUE-01-APPROVED.md) and [D78](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/decisions/EVENT-ORDER-01-APPROVED.md). Example quantities and logical window IDs are test data, not balance or world-time decisions.

- One single-use batch at a time. Stable ordered connection IDs, one atomic request per connection, at most one traversal. Requests may arrive in arbitrary order.
- Reserve against both opening balance and per-window rate. The cursor is staged after the last allocated connection; applying a subset or no allocations still finalizes that cursor. A new window starts with its own rate.
- The caller must supply the subset validated at the common application boundary. Commit is a ledger transition, **not** the world's atomic source/target transaction. Loss before application permits no accepted effect; loss in the committed batch can honor accepted effects. `RemainderToWorld` reports energy leaving this ledger for world resolution (not annihilated energy).
- Committed-state DTO version 1 only; snapshot while pending is rejected. Persisting the DTO, tying it to world snapshots and preventing duplicate distributed application remain outside this experiment.
- No refill, disconnection/reordering, source generations, partial actions, multi-source transactions, permission system, public/player-safe trace, clock mapping, or any graph integration beyond the opt-in adapter in `MAO.Core`. These must not be assumed solved.

## Checks

From the repository root:

```sh
python3 tools/source-queue/check_fixtures.py
dotnet run --project core/MAO.SourceLedger.Checks -c Release -- contracts/source-queue/source-queue.json
```

The Python script checks fixture arithmetic independently; the C# host executes the same expected traces against the ledger and adds invalid-call/replay/restore checks. The Python result alone is not C# runtime verification. The separate source-ledger workflow executes both on Linux and Windows.
