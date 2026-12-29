using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.Core;

public enum BagOrder { Kind, Weight, Count }

/// <summary>
/// A bag: places in an order the player sees, limited by weight. Deterministic, and nothing in it changes what there is: every operation
/// either moves things whole or refuses. A bag that is too heavy (an old save may bring one) keeps all it has and takes no more.
/// </summary>
public sealed class Bag
{
    private readonly List<ItemStack> _stacks = new();

    public IReadOnlyList<ItemStack> Stacks => _stacks;
    public int Limit => Tunables.BagGrams;
    public int Grams => _stacks.Sum(s => s.Grams);
    public int CountOf(string kind) => _stacks.Where(s => s.Kind?.Id == kind).Sum(s => s.Count);

    /// <summary>How many of a lot go in: what the weight allows, onto lots that feel alike and into free places.</summary>
    public int RoomFor(ItemStack lot)
    {
        if (lot.Kind is not { } kind) return 0;
        var places = Math.Max(0, Tunables.BagPlaces - _stacks.Count) * kind.StackSize + _stacks.Where(s => s.FeelsLike(lot)).Sum(s => kind.StackSize - s.Count);
        return Math.Min(lot.Count, Math.Min(places, Math.Max(0, Limit - Grams) / kind.Grams));
    }

    /// <summary>Puts a lot in: first onto lots that feel alike, then into new places. The caller has asked <see cref="RoomFor"/>.</summary>
    internal void Put(ItemStack lot)
    {
        for (var i = 0; i < _stacks.Count && lot.Count > 0; i++)
        {
            if (!_stacks[i].FeelsLike(lot)) continue;
            var fits = Math.Min(lot.Count, lot.Kind!.StackSize - _stacks[i].Count);
            if (fits <= 0) continue;
            var (part, rest) = lot.Part(fits);
            _stacks[i] = _stacks[i].With(part);
            lot = rest;
        }
        while (lot.Count > 0)
        {
            var (part, rest) = lot.Part(Math.Min(lot.Count, lot.Kind?.StackSize ?? lot.Count));
            _stacks.Add(part);
            lot = rest;
        }
    }

    /// <summary>Takes some of one place out of the bag.</summary>
    internal bool TryTake(int place, int count, out ItemStack taken)
    {
        taken = default;
        if (!Has(place) || !_stacks[place].IsKnown || count < 1 || count > _stacks[place].Count) return false;
        (taken, var rest) = _stacks[place].Part(count);
        if (rest.Count > 0) _stacks[place] = rest; else _stacks.RemoveAt(place);
        return true;
    }

    /// <summary>The place that one of a kind is taken from: the last one, so that full places stay full. -1 when there is none.</summary>
    public int PlaceOf(string? kind) => kind is null ? -1 : _stacks.FindLastIndex(s => s.Kind?.Id == kind);

    /// <summary>Puts part of a place into a new place next to it.</summary>
    public bool Split(int place, int count)
    {
        if (!Has(place) || count < 1 || count >= _stacks[place].Count || _stacks.Count >= Tunables.BagPlaces) return false;
        var (part, rest) = _stacks[place].Part(count);
        _stacks[place] = rest;
        _stacks.Insert(place + 1, part);
        return true;
    }

    /// <summary>
    /// Moves a place onto another. Two of a kind join as far as they fit, and what joins becomes equally warm; anything else changes places.
    /// </summary>
    public bool Move(int from, int to)
    {
        if (!Has(from) || !Has(to) || from == to) return false;
        var (a, b) = (_stacks[from], _stacks[to]);
        var fits = a.IsKnown && a.Kind == b.Kind ? Math.Min(a.Count, a.Kind!.StackSize - b.Count) : 0;
        if (fits <= 0) { (_stacks[from], _stacks[to]) = (b, a); return true; }
        var (part, rest) = a.Part(fits);
        _stacks[to] = b.With(part);
        if (rest.Count > 0) _stacks[from] = rest; else _stacks.RemoveAt(from);
        return true;
    }

    /// <summary>Orders the places and closes gaps between lots that feel alike. Equal places keep their order; unknown ones go last.</summary>
    public void Sort(BagOrder order)
    {
        var lots = _stacks.ToArray();
        _stacks.Clear();
        foreach (var lot in lots.Where(s => s.IsKnown)) Put(lot);
        var rows = _stacks.OrderBy(s => order switch { BagOrder.Weight => -s.Grams, BagOrder.Count => -s.Count, _ => 0 })
            .ThenBy(s => Rank(s.Kind!)).ThenByDescending(s => s.Count).ToArray();
        _stacks.Clear();
        _stacks.AddRange(rows);
        _stacks.AddRange(lots.Where(s => !s.IsKnown));
    }

    private static int Rank(ItemKind kind)
    {
        for (var i = 0; i < ItemKinds.All.Count; i++) if (ItemKinds.All[i] == kind) return i;
        return ItemKinds.All.Count;
    }

    private bool Has(int place) => place >= 0 && place < _stacks.Count;

    /// <summary>As a save says it, without judging weight or the number of places.</summary>
    internal void Restore(IEnumerable<ItemStack> stacks) { _stacks.Clear(); _stacks.AddRange(stacks); }
}
