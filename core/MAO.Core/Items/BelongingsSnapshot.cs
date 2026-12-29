using System.Collections.Generic;

namespace MAO.Core;

/// <summary>One thing in the world as a save says it. <see cref="Raw"/> is the whole row, kept for the case that it cannot be read.</summary>
public sealed class ThingRow
{
    public string Id { get; }
    public string Kind { get; }
    public int Count { get; }
    public long Warmth { get; }
    public bool Rooted { get; }
    public string Raw { get; }

    public ThingRow(string id, string kind, int count, long warmth, bool rooted, string raw = "")
    {
        Id = id;
        Kind = kind;
        Count = count;
        Warmth = warmth;
        Rooted = rooted;
        Raw = raw;
    }
}

/// <summary>The saved state of <see cref="Belongings"/>. Its version is separate from the model's, whose snapshot does not mention things.</summary>
public sealed class BelongingsSnapshot
{
    public const int Version = 1;
    public IReadOnlyList<ItemStack> Bag { get; }
    public IReadOnlyList<ThingRow> Things { get; }
    /// <summary>How many of each kind there have to be, in the bag and in the world together.</summary>
    public IReadOnlyDictionary<string, long> Account { get; }
    public IReadOnlyList<string> Known { get; }
    public IReadOnlyList<string> Quick { get; }
    public string Hand { get; }
    public int NextThing { get; }

    public BelongingsSnapshot(IReadOnlyList<ItemStack> bag, IReadOnlyList<ThingRow> things, IReadOnlyDictionary<string, long> account,
        IReadOnlyList<string> known, IReadOnlyList<string> quick, string hand, int nextThing)
    {
        Bag = bag;
        Things = things;
        Account = account;
        Known = known;
        Quick = quick;
        Hand = hand;
        NextThing = nextThing;
    }

    /// <summary>A place of the bag as a save says it: known and sound, or kept as it is.</summary>
    public static ItemStack ReadStack(string? kind, int count, long warmth, string raw) =>
        ItemKinds.TryGet(kind, out var row) && new ItemStack(row, count, warmth) is { IsSound: true } sound ? sound : ItemStack.Unknown(raw);
}
