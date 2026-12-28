using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// Which source stands behind the model's mana (#36, #47; docs/magic-graph/SOURCE-SEAM.md). A lab profile of the model, not a
/// decision about the game: <see cref="Pool"/> is the default and the behaviour of every existing suite. The ledger profiles differ
/// only in the lab rate per boundary (<see cref="Tunables"/>); like the scheduler profile it is fixed at construction and is not
/// part of a snapshot.
/// </summary>
public enum SourceProfile
{
    /// <summary>The single mana pool: each request sees the balance left by the previous accepted one.</summary>
    Pool = 0,
    /// <summary>MAO.SourceLedger behind the model, with a rate that never limits (D143).</summary>
    LedgerUnbound = 1,
    /// <summary>MAO.SourceLedger with a lab rate that serves one heat and one push per boundary but not two heats.</summary>
    LedgerPaced = 2,
    /// <summary>MAO.SourceLedger with a lab rate smaller than one heat.</summary>
    LedgerNarrow = 3
}

/// <summary>
/// A world fact the adapter supplies with <see cref="Env"/>: what happened to the source at this application (D143, D78).
/// Ignored by the pool, which is never destroyed.
/// </summary>
public enum SourceLoss
{
    None = 0,
    /// <summary>The source was lost before the boundary applies: nothing may be funded, the balance goes to the world.</summary>
    BeforeApply = 1,
    /// <summary>The source is destroyed as a consequence of this application: accepted effects are honoured, the remainder goes to the world.</summary>
    InBatch = 2
}

/// <summary>
/// Committed state of the ledger-backed source inside a version 4 snapshot (the balance is <see cref="MagicSnapshot.Mana"/>).
/// Plain data; the restore validates every field before anything live changes.
/// </summary>
public sealed class SourceSnapshot
{
    /// <summary>Consumer ids in registration order, the world connection first. Never reordered.</summary>
    public IReadOnlyList<string> Connections { get; }
    /// <summary>Index into <see cref="Connections"/> where the next allocation starts.</summary>
    public int Cursor { get; }
    /// <summary>The last window the ledger committed (beat times the windows-per-beat constant plus a sequence), -1 for none.</summary>
    public long LastWindow { get; }
    public bool Alive { get; }
    /// <summary>Total energy that left the ledger when the source was destroyed and that the world must resolve.</summary>
    public long Released { get; }
    /// <summary>The beat whose rate budget <see cref="UsedRate"/> was spent in, -1 for none.</summary>
    public int UsedBeat { get; }
    /// <summary>Rate already reserved by earlier applications of beat <see cref="UsedBeat"/>.</summary>
    public long UsedRate { get; }

    public SourceSnapshot(IEnumerable<string> connections, int cursor, long lastWindow, bool alive, long released, int usedBeat, long usedRate)
    {
        if (connections is null) throw new ArgumentNullException(nameof(connections));
        Connections = new List<string>(connections).AsReadOnly();
        Cursor = cursor; LastWindow = lastWindow; Alive = alive; Released = released; UsedBeat = usedBeat; UsedRate = usedRate;
    }
}
