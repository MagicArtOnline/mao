namespace MAO.Core;

/// <summary>
/// Where the model's mana comes from. The model asks for a debit and learns only whether it was granted; it never
/// changes the balance any other way. Today the single lab pool (<see cref="ManaPool"/>) is the only implementation;
/// the seam exists so the source ledger can stand behind it later (#36) without touching the action rules.
/// </summary>
internal interface IManaSource
{
    /// <summary>The balance a snapshot saves and the model reports.</summary>
    int Available { get; }

    /// <summary>Debit <paramref name="amount"/> (a positive whole number) when the balance covers it; otherwise change nothing.</summary>
    bool TryDebit(int amount);

    /// <summary>Set the balance from a validated snapshot (no replay, no debit).</summary>
    void Restore(int balance);
}

/// <summary>The lab's single mana pool: a bounded integer balance.</summary>
internal sealed class ManaPool : IManaSource
{
    public int Available { get; private set; }

    public ManaPool(int initial) { Available = initial; }

    public bool TryDebit(int amount)
    {
        if (amount <= 0 || amount > Available) return false;
        Available -= amount;
        return true;
    }

    public void Restore(int balance) { Available = balance; }
}
