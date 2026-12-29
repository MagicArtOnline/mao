using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// Where the model's mana comes from (#36, docs/magic-graph/SOURCE-SEAM.md). Two ways to ask:
/// <list type="bullet">
/// <item>the stand-alone debit (<see cref="TryDebit"/>), which the lab pool and the world operations use;</item>
/// <item>a batch (<see cref="Reserve"/> then <see cref="Commit"/>) for one application at one boundary: all claims of that
/// application are reserved together in a visible order, the model validates shared state per claim, and only the accepted
/// subset is committed (D143).</item>
/// </list>
/// The only other change is <see cref="Credit"/>, mana absorbed from the world (DESIGN 3.8). The single lab pool (<see cref="ManaPool"/>) is the degenerate
/// implementation and stays the default; the ledger-backed source (<see cref="LedgerManaSource"/>) is opt-in.
/// </summary>
internal interface IManaSource
{
    /// <summary>The balance a snapshot saves and the model reports.</summary>
    int Available { get; }

    /// <summary>
    /// True when the source decides an allocation order and allocates against the opening balance (the ledger), so the model must
    /// validate after reserving. False for the pool: claims are served in the given order and every request sees the balance left by
    /// the previous accepted one, as before.
    /// </summary>
    bool Batched { get; }

    /// <summary>False once the source was destroyed (ledger only).</summary>
    bool Alive { get; }

    /// <summary>Energy that left the source when it was destroyed and that the world must resolve; never credited back (D143).</summary>
    long Released { get; }

    /// <summary>Debit <paramref name="amount"/> (a positive whole number) at <paramref name="beat"/> when the balance covers it; otherwise change nothing.</summary>
    bool TryDebit(int amount, int beat);

    /// <summary>
    /// Whole mana that arrives from the world (DESIGN 3.8). The caller has taken it from a named place and checked that it fits;
    /// it is never the return of a debit.
    /// </summary>
    void Credit(int amount);

    /// <summary>Set the balance from a validated snapshot (no replay, no debit).</summary>
    void Restore(int balance);

    /// <summary>Whether <paramref name="count"/> more consumers can still be registered (an engineering bound, not a rule).</summary>
    bool CanRegister(int count);

    /// <summary>Register consumers in the order they are served. A no-op for the pool, and for a source that no longer exists.</summary>
    void Register(IReadOnlyList<string> consumers);

    /// <summary>Whether an application at <paramref name="beat"/> can still be numbered.</summary>
    bool CanReserve(int beat);

    /// <summary>Reserve the claims of one application. Grants come back in the source's visible allocation order. Never throws for a valid claim set.</summary>
    SourceBatch Reserve(int beat, IReadOnlyList<SourceClaim> claims);

    /// <summary>Commit exactly the accepted consumers of <paramref name="batch"/> (a subset of the granted ones), then apply the world's verdict on the source.</summary>
    void Commit(SourceBatch batch, IReadOnlyList<string> accepted, SourceLoss loss);

    /// <summary>The committed ledger state for a version 4 snapshot; null for the pool.</summary>
    SourceSnapshot? Describe();
}

internal enum GrantStatus { Granted, NoEnergy, RateLimited, SourceLost }

internal readonly struct SourceClaim
{
    public readonly string Consumer;
    public readonly int Amount;
    public SourceClaim(string consumer, int amount) { Consumer = consumer; Amount = amount; }
}

internal readonly struct SourceGrant
{
    public readonly string Consumer;
    public readonly int Amount;
    public readonly GrantStatus Status;
    public SourceGrant(string consumer, int amount, GrantStatus status) { Consumer = consumer; Amount = amount; Status = status; }
}

/// <summary>One reservation: the grants in allocation order plus whatever the source needs to commit them.</summary>
internal sealed class SourceBatch
{
    public IReadOnlyList<SourceGrant> Grants { get; }
    internal object? State { get; }
    internal int Beat { get; }
    internal SourceBatch(int beat, IReadOnlyList<SourceGrant> grants, object? state) { Beat = beat; Grants = grants; State = state; }
}

/// <summary>The lab's single mana pool: a bounded integer balance. Degenerate source: no order of its own, no rate.</summary>
internal sealed class ManaPool : IManaSource
{
    public int Available { get; private set; }
    public bool Batched => false;
    public bool Alive => true;
    public long Released => 0;

    public ManaPool(int initial) { Available = initial; }

    public bool TryDebit(int amount, int beat)
    {
        if (amount <= 0 || amount > Available) return false;
        Available -= amount;
        return true;
    }

    public void Credit(int amount) { Available += amount; }
    public void Restore(int balance) { Available = balance; }
    public bool CanRegister(int count) => true;
    public void Register(IReadOnlyList<string> consumers) { }
    public bool CanReserve(int beat) => true;

    /// <summary>Claims are served in the order given; each is granted when what is left of the balance covers it. Nothing is debited yet.</summary>
    public SourceBatch Reserve(int beat, IReadOnlyList<SourceClaim> claims)
    {
        var left = Available;
        var grants = new List<SourceGrant>(claims.Count);
        foreach (var c in claims)
        {
            var ok = c.Amount > 0 && c.Amount <= left;
            if (ok) left -= c.Amount;
            grants.Add(new SourceGrant(c.Consumer, c.Amount, ok ? GrantStatus.Granted : GrantStatus.NoEnergy));
        }
        return new SourceBatch(beat, grants, null);
    }

    public void Commit(SourceBatch batch, IReadOnlyList<string> accepted, SourceLoss loss)
    {
        var amounts = new Dictionary<string, int>(System.StringComparer.Ordinal);
        foreach (var g in batch.Grants) if (g.Status == GrantStatus.Granted) amounts[g.Consumer] = g.Amount;
        foreach (var id in accepted) if (amounts.TryGetValue(id, out var a)) Available -= a;
    }

    public SourceSnapshot? Describe() => null;
}
