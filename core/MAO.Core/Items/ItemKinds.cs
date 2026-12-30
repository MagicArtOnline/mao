using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// The one table of item kinds (DESIGN 3.9). To add a kind, add a row here, its words to the scene's text table and its shape to the scene.
/// Every number is a lab value: weights are what such a thing weighs, except earth, whose one unit is a whole dug cell and weighs far too little.
/// </summary>
public static class ItemKinds
{
    public const string Stone = "stone", Slate = "slate", Branch = "branch", Herb = "herb", Clay = "clay", Splinter = "splinter",
        SpentSplinter = "spent_splinter", Earth = "earth", Spade = "spade", Lantern = "lantern";

    public static IReadOnlyList<ItemKind> All { get; } = Array.AsReadOnly(new[]
    {
        //           id             material   category               grams  stack  heat  uses
        new ItemKind(Stone,         "stone",   ItemCategory.Stuff,     900,   10,    2,   ItemUse.Throw),
        new ItemKind(Slate,         "stone",   ItemCategory.Stuff,     600,   10,    2,   ItemUse.Throw),
        new ItemKind(Branch,        "wood",    ItemCategory.Stuff,     450,   10,    1,   ItemUse.Throw),
        new ItemKind(Clay,          "clay",    ItemCategory.Stuff,     800,   10,    2,   ItemUse.Throw),
        new ItemKind(Earth,         "earth",   ItemCategory.Stuff,    1500,   20,    4,   ItemUse.None, heaps: true),
        new ItemKind(Herb,          "plant",   ItemCategory.Plants,     20,   20,    1,   ItemUse.None),
        new ItemKind(Splinter,      "crystal", ItemCategory.Magic,     120,    5,    1,   ItemUse.Draw),
        new ItemKind(SpentSplinter, "crystal", ItemCategory.Magic,     120,    5,    1,   ItemUse.Throw),
        new ItemKind(Spade,         "metal",   ItemCategory.Tools,    1800,    1,    2,   ItemUse.Dig),
        new ItemKind(Lantern,       "metal",   ItemCategory.Tools,     900,    1,    2,   ItemUse.Light)
    });

    /// <summary>What everybody starts with, and what a save from before there were bags opens with.</summary>
    public static IReadOnlyList<string> StartingBag { get; } = Array.AsReadOnly(new[] { Spade, Lantern });

    private static readonly Dictionary<string, ItemKind> ById = Index();

    private static Dictionary<string, ItemKind> Index()
    {
        var index = new Dictionary<string, ItemKind>(StringComparer.Ordinal);
        foreach (var kind in All) index.Add(kind.Id, kind);
        return index;
    }

    public static bool TryGet(string? id, out ItemKind kind)
    {
        kind = null!;
        return id is not null && ById.TryGetValue(id, out kind!);
    }
}
