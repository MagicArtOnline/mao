using System;

namespace MAO.Core;

/// <summary>
/// One place of a bag: a number of things of one kind, and how warm they are together. Warmth is the sum of their temperatures, so splitting
/// and joining only move it: nothing gets warmer or colder by being sorted. An unknown stack is a row of a save this version cannot read; it
/// is carried word for word.
/// </summary>
public readonly struct ItemStack : IEquatable<ItemStack>
{
    /// <summary>Null for a stack nobody here knows.</summary>
    public ItemKind? Kind { get; }
    public int Count { get; }
    public long Warmth { get; }
    /// <summary>What the save said, for an unknown stack; empty otherwise.</summary>
    public string Raw { get; }

    private ItemStack(ItemKind? kind, int count, long warmth, string raw)
    {
        Kind = kind;
        Count = count;
        Warmth = warmth;
        Raw = raw;
    }

    public ItemStack(ItemKind kind, int count, long warmth) : this(kind, count, warmth, "") { }
    /// <summary>Things nobody has warmed.</summary>
    public static ItemStack Plain(ItemKind kind, int count) => new(kind, count, (long)count * Tunables.InitialTemperature);
    public static ItemStack Unknown(string raw) => new(null, 1, 0, raw);

    public bool IsKnown => Kind is not null;
    public int Grams => Kind is null ? 0 : Kind.Grams * Count;
    public int Temperature => Count == 0 ? 0 : (int)(Warmth / Count);

    /// <summary>What the rules can have made: a known kind, a number that fits one place, a warmth within the limits of temperature.</summary>
    public bool IsSound => Kind is not null && Count >= 1 && Count <= Kind.StackSize && HasSoundWarmth(Count, Warmth);
    public static bool HasSoundWarmth(int count, long warmth) => warmth >= 0 && warmth <= (long)count * Tunables.MaxTemperature;

    /// <summary>Takes some off. The rounding stays with what is left behind, so the two together are as warm as before.</summary>
    public (ItemStack Taken, ItemStack Left) Part(int count)
    {
        if (count == Count) return (this, new ItemStack(Kind, 0, 0, Raw));
        var warmth = Warmth * count / Count;
        return (new ItemStack(Kind, count, warmth, Raw), new ItemStack(Kind, Count - count, Warmth - warmth, Raw));
    }

    public ItemStack With(ItemStack more) => new(Kind, Count + more.Count, Warmth + more.Warmth, Raw);

    /// <summary>Whether two lots feel alike, by the bands a hand can tell apart. Only such lots go together by themselves.</summary>
    public bool FeelsLike(ItemStack other) => IsKnown && Kind == other.Kind && Band(Temperature) == Band(other.Temperature);
    private static int Band(int temperature) => temperature < Tunables.BandWarmFrom ? 0 : temperature < Tunables.BandHotFrom ? 1 : 2;

    public bool Equals(ItemStack other) => Kind == other.Kind && Count == other.Count && Warmth == other.Warmth && Raw == other.Raw;
    public override bool Equals(object? obj) => obj is ItemStack other && Equals(other);
    public override int GetHashCode() => HashCode.Combine(Kind?.Id, Count, Warmth, Raw);
}
