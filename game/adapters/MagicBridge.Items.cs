using Godot;
using MAO.Core;
using System;
using System.Collections.Generic;
using System.Linq;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>Things, the bag and what lies about (DESIGN 3.9), as plain Godot data.</summary>
public partial class MagicBridge
{
    private readonly Belongings _belongings;

    public MagicBridge() { _belongings = new Belongings(_model); }

    private static string Name(ItemStatus status) => status switch
    {
        ItemStatus.Ok => "ok",
        ItemStatus.NotThere => "item_not_there",
        ItemStatus.TooHeavy => "bag_too_heavy",
        ItemStatus.NoPlace => "bag_no_place",
        ItemStatus.TooManyThings => "too_many_things",
        ItemStatus.StoreFull => "store_full",
        _ => "item_not_usable"
    };

    /// <summary>The table of kinds in its order: [{id, name_key, material, category, grams, stack, uses}].</summary>
    public GArray ItemTable()
    {
        var rows = new GArray();
        foreach (var kind in ItemKinds.All)
        {
            var uses = new GArray();
            foreach (var use in new[] { ItemUse.Throw, ItemUse.Draw, ItemUse.Dig, ItemUse.Light })
                if (kind.Can(use)) uses.Add(use.ToString().ToLowerInvariant());
            rows.Add(new GDictionary
            {
                ["id"] = kind.Id, ["name_key"] = kind.NameKey, ["material"] = kind.Material, ["category"] = kind.Category.ToString().ToLowerInvariant(),
                ["grams"] = kind.Grams, ["stack"] = kind.StackSize, ["uses"] = uses, ["heaps"] = kind.Heaps
            });
        }
        return rows;
    }

    /// <summary>The places of the bag in order: [{kind, count, grams, temperature}]; kind "" for a thing nobody here knows.</summary>
    public GArray BagRows()
    {
        var rows = new GArray();
        foreach (var stack in _belongings.Bag.Stacks)
            rows.Add(new GDictionary { ["kind"] = stack.Kind?.Id ?? "", ["count"] = stack.Count, ["grams"] = stack.Grams, ["temperature"] = stack.Temperature });
        return rows;
    }

    public int BagGrams() => _belongings.Bag.Grams;
    public int BagLimit() => _belongings.Bag.Limit;
    public int BagPlaceLimit() => Tunables.BagPlaces;
    public int BagCount(string kind) => _belongings.Bag.CountOf(kind);
    public int BagPlaceOf(string kind) => _belongings.Bag.PlaceOf(kind);
    public int CountEverywhere(string kind) => _belongings.CountEverywhere(kind);
    public bool BagSplit(int place, int count) => _belongings.Bag.Split(place, count);
    public bool BagMove(int from, int to) => _belongings.Bag.Move(from, to);

    public void BagSort(string order) =>
        _belongings.Bag.Sort(order switch { "weight" => BagOrder.Weight, "count" => BagOrder.Count, _ => BagOrder.Kind });

    /// <summary>Everything that lies or grows about: {id: {kind, count, rooted}}.</summary>
    public GDictionary Things()
    {
        var rows = new GDictionary();
        foreach (var thing in _belongings.Things) rows[thing.Id] = ThingData(thing);
        return rows;
    }

    /// <summary>One of them, empty when there is none with this id.</summary>
    public GDictionary Thing(string id) => _belongings.TryGetThing(id, out var thing) ? ThingData(thing) : new GDictionary();

    private static GDictionary ThingData(WorldThing thing) => new() { ["kind"] = thing.Kind.Id, ["count"] = thing.Count, ["rooted"] = thing.Rooted };

    public string MayPickUp(string id) => Name(_belongings.MayPickUp(id));

    public GDictionary PickUp(string id)
    {
        var (status, taken) = _belongings.PickUp(id);
        return new GDictionary { ["status"] = Name(status), ["kind"] = taken.Kind?.Id ?? "", ["count"] = taken.Count };
    }

    public GDictionary PutDown(int place, int count)
    {
        var (status, ids) = _belongings.PutDown(place, count);
        return new GDictionary { ["status"] = Name(status), ["ids"] = ids.ToArray() };
    }

    public bool CanDig() => _belongings.CanDig;
    /// <summary>"" when the earth is in the bag, else the id of the heap that did not fit.</summary>
    public string Dig() => _belongings.Dig();
    public bool Fill() => _belongings.Fill();
    public void BringEarth(int count) => _belongings.BringEarth(count);

    public string Hand() => _belongings.Hand;
    public bool Hold(string kind) => _belongings.Hold(kind);
    public string[] Quick() => _belongings.Quick.ToArray();
    public bool SetQuick(int place, string kind) => _belongings.SetQuick(place, kind);
    public string DrawSplinter() => Name(_belongings.Draw());
    public int SplinterMana() => Tunables.SplinterMana;
    public bool Learn(string kind) => _belongings.Learn(kind);
    public bool Knows(string kind) => _belongings.Known.Contains(kind);

    /// <summary>{kind: how many more or fewer there are than the account says}; empty when all is right.</summary>
    public GDictionary Unexplained()
    {
        var rows = new GDictionary();
        foreach (var pair in _belongings.Unexplained()) rows[pair.Key] = pair.Value;
        return rows;
    }

    // ---- saving. A row this version cannot read is written again exactly as it came.

    public GDictionary BelongingsSnapshot()
    {
        var saved = _belongings.Snapshot();
        var bag = new GArray();
        foreach (var stack in saved.Bag)
            bag.Add(stack.IsKnown ? new GDictionary { ["kind"] = stack.Kind!.Id, ["count"] = stack.Count, ["warmth"] = stack.Warmth } : GD.StrToVar(stack.Raw));
        var things = new GArray();
        foreach (var row in saved.Things)
            things.Add(new GDictionary { ["id"] = row.Id, ["kind"] = row.Kind, ["count"] = row.Count, ["warmth"] = row.Warmth, ["rooted"] = row.Rooted });
        var account = new GDictionary();
        foreach (var pair in saved.Account) account[pair.Key] = pair.Value;
        return new GDictionary
        {
            ["version"] = MAO.Core.BelongingsSnapshot.Version, ["bag"] = bag, ["things"] = things, ["account"] = account,
            ["known"] = saved.Known.ToArray(), ["quick"] = saved.Quick.ToArray(), ["hand"] = saved.Hand, ["next"] = saved.NextThing
        };
    }

    public bool RestoreBelongings(GDictionary data)
    {
        if (!ReadInt(data, "version", out int version) || version != MAO.Core.BelongingsSnapshot.Version || !ReadInt(data, "next", out int next)
            || !ReadList(data, "bag", out var bagRows) || !ReadList(data, "things", out var thingRows) || !ReadDict(data, "account", out var accountRows)) return false;

        var bag = new List<ItemStack>();
        foreach (var row in bagRows)
        {
            var raw = GD.VarToStr(row);
            bag.Add(row.VariantType == Variant.Type.Dictionary && ReadLot(row.AsGodotDictionary(), out var kind, out var count, out var warmth)
                ? MAO.Core.BelongingsSnapshot.ReadStack(kind, count, warmth, raw) : ItemStack.Unknown(raw));
        }
        var things = new List<ThingRow>();
        foreach (var row in thingRows)
        {
            var raw = GD.VarToStr(row);
            // what has no readable place in the world is kept in the bag
            if (row.VariantType == Variant.Type.Dictionary && row.AsGodotDictionary() is var d && ReadLot(d, out var kind, out var count, out var warmth)
                && d.TryGetValue("id", out var id) && id.VariantType == Variant.Type.String && d.TryGetValue("rooted", out var rooted) && rooted.VariantType == Variant.Type.Bool)
                things.Add(new ThingRow(id.AsString(), kind, count, warmth, rooted.AsBool(), raw));
            else bag.Add(ItemStack.Unknown(raw));
        }
        var account = new Dictionary<string, long>(StringComparer.Ordinal);
        foreach (var key in accountRows.Keys)
        {
            if (key.VariantType != Variant.Type.String || accountRows[key].VariantType != Variant.Type.Int) return false;
            account[key.AsString()] = accountRows[key].AsInt64();
        }
        var hand = data.TryGetValue("hand", out var held) && held.VariantType == Variant.Type.String ? held.AsString() : "";
        return _belongings.TryRestore(new BelongingsSnapshot(bag, things, account, Words(data, "known"), Words(data, "quick"), hand, next));
    }

    private static bool ReadLot(GDictionary row, out string kind, out int count, out long warmth)
    {
        kind = "";
        count = 0;
        warmth = 0;
        if (!row.TryGetValue("kind", out var k) || k.VariantType != Variant.Type.String || !ReadInt(row, "count", out count)
            || !row.TryGetValue("warmth", out var w) || w.VariantType != Variant.Type.Int) return false;
        kind = k.AsString();
        warmth = w.AsInt64();
        return true;
    }

    private static bool ReadList(GDictionary data, string key, out GArray list)
    {
        list = null!;
        if (!data.TryGetValue(key, out var value) || value.VariantType != Variant.Type.Array) return false;
        list = value.AsGodotArray();
        return true;
    }

    private static string[] Words(GDictionary data, string key) =>
        !data.TryGetValue(key, out var value) ? Array.Empty<string>()
        : value.VariantType == Variant.Type.PackedStringArray ? value.AsStringArray()
        : value.VariantType == Variant.Type.Array ? value.AsGodotArray().Where(v => v.VariantType == Variant.Type.String).Select(v => v.AsString()).ToArray()
        : Array.Empty<string>();
}
