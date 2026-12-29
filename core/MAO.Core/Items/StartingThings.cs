using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.Core;

/// <summary>One thing in the world: where it lies is the scene's, how warm it is the model's.</summary>
public sealed class WorldThing
{
    public string Id { get; }
    public ItemKind Kind { get; }
    public int Count { get; internal set; }
    /// <summary>It grows or sticks where it is and is taken one by one; it cannot be pushed.</summary>
    public bool Rooted { get; }
    /// <summary>Warmth that does not divide by the number of things, so that it is not lost when a heap is put down.</summary>
    internal long Rest { get; set; }

    internal WorldThing(string id, ItemKind kind, int count, bool rooted, long rest = 0)
    {
        Id = id;
        Kind = kind;
        Count = count;
        Rooted = rooted;
        Rest = rest;
    }
}

/// <summary>What lies and grows about in an untouched lab (DESIGN 3.9). Nothing of it grows back. The scene has a spot for each id.</summary>
public static class StartingThings
{
    public static IReadOnlyList<(string Id, string Kind, int Count, bool Rooted)> All { get; } = new[]
    {
        Loose(6, ItemKinds.Stone), Loose(4, ItemKinds.Slate), Loose(6, ItemKinds.Branch),
        Rooted(5, ItemKinds.Herb, 1), Rooted(1, ItemKinds.Clay, 6), Rooted(1, ItemKinds.Splinter, 3)
    }.SelectMany(row => row).ToArray();

    private static IEnumerable<(string, string, int, bool)> Loose(int spots, string kind) =>
        Enumerable.Range(1, spots).Select(n => ($"wild_{kind}_{n}", kind, 1, false));

    private static IEnumerable<(string, string, int, bool)> Rooted(int spots, string kind, int each) =>
        Enumerable.Range(1, spots).Select(n => ($"wild_{kind}_{n}", kind, each, true));
}
