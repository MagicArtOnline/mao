# Source queue scenario data

Owner: magic source ledger experiment. Format: `mao.source-queue-scenarios/1`.
Consumers: [C# ledger checks](../../core/MAO.SourceLedger.Checks/Program.cs) and [Python fixture oracle](../../tools/source-queue/check_fixtures.py).

Each scenario supplies a committed initial state and ordered logical windows. Requests are pairs of stable connection ID and positive integer amount; an expected traversal contains every configured connection exactly once. Expected outcomes describe reservation, accepted subset, source fate, actual debit, remainder handed to world resolution, ending balance and cursor. Expected numbers are examples, not game constants. `restore` reconstructs the ledger from its committed-state DTO before the window; `append` registers new connections before allocation. `lastWindow=-1` means no committed window yet.

A changed fixture must remain consistent with the applicable design and both runners. This schema is test data, not a saved-game or network format.
