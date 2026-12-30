using System;

namespace MAO.Core;

public enum ItemCategory { Stuff, Plants, Magic, Tools }

/// <summary>What a thing can really be used for. Nothing is promised here that the game does not do.</summary>
[Flags]
public enum ItemUse
{
    None = 0,
    /// <summary>Thrown by hand.</summary>
    Throw = 1,
    /// <summary>Its mana can be drawn into the store, once.</summary>
    Draw = 2,
    /// <summary>Held in the hand, it digs and puts earth back.</summary>
    Dig = 4,
    /// <summary>Held in the hand or set down, it gives light.</summary>
    Light = 8
}

/// <summary>One kind of thing that can lie in the world or in a bag: what the rules know of it. Its shape and its name are the scene's.</summary>
public sealed class ItemKind
{
    public string Id { get; }
    /// <summary>A material word of the lab (stone, wood, clay, metal, plant, earth, crystal).</summary>
    public string Material { get; }
    public ItemCategory Category { get; }
    /// <summary>Weight of one.</summary>
    public int Grams { get; }
    /// <summary>The most of it in one place of the bag.</summary>
    public int StackSize { get; }
    public int HeatCapacity { get; }
    public ItemUse Uses { get; }
    /// <summary>Loose, any number of it is one heap; otherwise each lies by itself.</summary>
    public bool Heaps { get; }
    /// <summary>The key of its name in the scene's text table.</summary>
    public string NameKey => "item_" + Id;

    internal ItemKind(string id, string material, ItemCategory category, int grams, int stackSize, int heatCapacity, ItemUse uses, bool heaps = false)
    {
        Id = id;
        Material = material;
        Category = category;
        Grams = grams;
        StackSize = stackSize;
        HeatCapacity = heatCapacity;
        Uses = uses;
        Heaps = heaps;
    }

    public bool Can(ItemUse use) => (Uses & use) != 0;
}
