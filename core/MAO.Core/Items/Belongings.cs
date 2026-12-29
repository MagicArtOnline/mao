using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.Core;

public enum ItemStatus { Ok, NotThere, TooHeavy, NoPlace, TooManyThings, NotUsable, StoreFull }

/// <summary>
/// Everything that can be carried: the bag, what lies about in the world, and which tool is in the hand (DESIGN 3.9). Each thing is in
/// exactly one of these places, and one account per kind says how many there have to be, so that nothing appears or is lost unnoticed.
/// Things in the world are targets of the model, which owns their temperature.
/// </summary>
public sealed class Belongings
{
    private readonly MagicModel _model;
    private readonly Dictionary<string, WorldThing> _things = new(StringComparer.Ordinal);
    private readonly Dictionary<string, long> _account = new(StringComparer.Ordinal);
    private readonly SortedSet<string> _known = new(StringComparer.Ordinal);
    private readonly string[] _quick = Enumerable.Repeat("", Tunables.QuickPlaces).ToArray();
    private int _nextThing = 1;

    public Bag Bag { get; } = new();
    /// <summary>The kind held in the hand, "" for none. It stays in the bag's count and weight.</summary>
    public string Hand { get; private set; } = "";
    public IReadOnlyList<string> Quick => _quick;
    /// <summary>Kinds the player has read closely.</summary>
    public IReadOnlyCollection<string> Known => _known;
    public IReadOnlyCollection<WorldThing> Things => _things.Values;

    public Belongings(MagicModel model)
    {
        _model = model ?? throw new ArgumentNullException(nameof(model));
        FillStartingBag();
        foreach (var (id, kind, count, rooted) in StartingThings.All)
        {
            ItemKinds.TryGet(kind, out var row);
            Enter(row.Id, count);
            Place(id, ItemStack.Plain(row, count), rooted);
        }
    }

    private void FillStartingBag()
    {
        foreach (var id in ItemKinds.StartingBag)
        {
            ItemKinds.TryGet(id, out var kind);
            Enter(id, 1);
            Bag.Put(ItemStack.Plain(kind, 1));
        }
    }

    // ---- the accounts

    private void Enter(string kind, long change)
    {
        _account.TryGetValue(kind, out var before);
        _account[kind] = before + change;
    }

    public int CountEverywhere(string kind) => Bag.CountOf(kind) + _things.Values.Where(t => t.Kind.Id == kind).Sum(t => t.Count);

    /// <summary>Kinds of which there is more (positive) or less than the account says. Empty unless a save was damaged or changed.</summary>
    public IReadOnlyDictionary<string, long> Unexplained()
    {
        var odd = new SortedDictionary<string, long>(StringComparer.Ordinal);
        foreach (var kind in ItemKinds.All)
        {
            _account.TryGetValue(kind.Id, out var due);
            if (CountEverywhere(kind.Id) - due is var difference && difference != 0) odd[kind.Id] = difference;
        }
        return odd;
    }

    // ---- between the world and the bag

    public bool TryGetThing(string id, out WorldThing thing) => _things.TryGetValue(id, out thing!);

    /// <summary>What a pick-up would do now, without doing it.</summary>
    public ItemStatus MayPickUp(string id) =>
        !_things.TryGetValue(id, out var thing) ? ItemStatus.NotThere : Bag.RoomFor(Lot(thing).Part(1).Taken) > 0 ? ItemStatus.Ok : FullBecause(thing.Kind);

    private ItemStatus FullBecause(ItemKind kind) => Bag.Grams + kind.Grams > Bag.Limit ? ItemStatus.TooHeavy : ItemStatus.NoPlace;

    /// <summary>One off what is rooted; else as much of the thing as the bag takes. What is left stays where it is.</summary>
    public (ItemStatus Status, ItemStack Taken) PickUp(string id)
    {
        if (MayPickUp(id) is var status && status != ItemStatus.Ok) return (status, default);
        var thing = _things[id];
        var lot = Lot(thing);
        var (taken, rest) = lot.Part(thing.Rooted ? 1 : Bag.RoomFor(lot));
        Bag.Put(taken);
        _model.RemoveThing(id);
        _things.Remove(id);
        if (rest.Count > 0) Place(id, rest, thing.Rooted);
        Ready(thing.Kind);
        return (ItemStatus.Ok, taken);
    }

    /// <summary>Things from one place of the bag into the world. Returns their ids: one heap, or each by itself.</summary>
    public (ItemStatus Status, IReadOnlyList<string> Ids) PutDown(int place, int count)
    {
        var none = Array.Empty<string>();
        if (place < 0 || place >= Bag.Stacks.Count || Bag.Stacks[place].Kind is not { } kind) return (ItemStatus.NotThere, none);
        if (count < 1 || count > Bag.Stacks[place].Count) return (ItemStatus.NotThere, none);
        if (_things.Count + (kind.Heaps ? 1 : count) > Tunables.MaxThings) return (ItemStatus.TooManyThings, none);
        Bag.TryTake(place, count, out var lot);
        var ids = new List<string>();
        while (lot.Count > 0)
        {
            var (part, rest) = lot.Part(kind.Heaps ? lot.Count : 1);
            ids.Add(PlaceNew(part));
            lot = rest;
        }
        if (Bag.CountOf(Hand) == 0) Hand = "";
        return (ItemStatus.Ok, ids);
    }

    private string PlaceNew(ItemStack lot)
    {
        var id = $"loose_{_nextThing++}";
        Place(id, lot, false);
        return id;
    }

    private void Place(string id, ItemStack lot, bool rooted)
    {
        var kind = lot.Kind!;
        _things[id] = new WorldThing(id, kind, lot.Count, rooted, lot.Warmth - (long)lot.Temperature * lot.Count);
        // a heat has to be felt in the largest heap too, so its capacity ends where one heat still is one degree
        _model.PlaceThing(id, new TargetState(lot.Temperature, Math.Min(Tunables.HeatEnergy, kind.HeatCapacity * lot.Count), !rooted));
    }

    private ItemStack Lot(WorldThing thing)
    {
        _model.TryGetTarget(thing.Id, out var state);
        return new ItemStack(thing.Kind, thing.Count, (long)state.Temperature * thing.Count + thing.Rest);
    }

    // ---- earth

    private static ItemKind EarthKind => ItemKinds.TryGet(ItemKinds.Earth, out var kind) ? kind : throw new InvalidOperationException();

    /// <summary>Whether what is dug next has somewhere to go: into the bag, or beside it as a heap.</summary>
    public bool CanDig => Bag.RoomFor(ItemStack.Plain(EarthKind, 1)) > 0 || _things.Count < Tunables.MaxThings;

    /// <summary>One cell of the ground was dug. Returns "" when it is in the bag, else the id of the heap that did not fit.</summary>
    public string Dig()
    {
        if (!CanDig) throw new InvalidOperationException("ask CanDig first");
        var lot = ItemStack.Plain(EarthKind, 1);
        Enter(ItemKinds.Earth, 1);
        if (Bag.RoomFor(lot) == 0) return PlaceNew(lot);
        Bag.Put(lot);
        return "";
    }

    /// <summary>Earth from the bag became a cell of the ground, which has no temperature of its own in the lab.</summary>
    public bool Fill()
    {
        if (!Bag.TryTake(Bag.PlaceOf(ItemKinds.Earth), 1, out _)) return false;
        Enter(ItemKinds.Earth, -1);
        return true;
    }

    /// <summary>Earth a save from before there were bags kept as a number. It all goes into the bag, however heavy.</summary>
    public void BringEarth(int count)
    {
        if (count <= 0) return;
        Enter(ItemKinds.Earth, count);
        Bag.Put(ItemStack.Plain(EarthKind, count));
    }

    // ---- use

    /// <summary>Takes a tool in the hand, or nothing with "".</summary>
    public bool Hold(string kind)
    {
        if (kind != "" && (Bag.CountOf(kind) == 0 || !ItemKinds.TryGet(kind, out var row) || !(row.Can(ItemUse.Dig) || row.Can(ItemUse.Light)))) return false;
        Hand = kind;
        return true;
    }

    /// <summary>Puts a kind that has a use ready beside the tool, or clears the place with "". A kind is ready in one place only.</summary>
    public bool SetQuick(int place, string kind)
    {
        if (place < 0 || place >= _quick.Length || (kind != "" && !IsQuick(kind))) return false;
        for (var i = 0; i < _quick.Length; i++) if (kind != "" && _quick[i] == kind) _quick[i] = _quick[place];
        _quick[place] = kind;
        return true;
    }

    private static bool IsQuick(string id) => ItemKinds.TryGet(id, out var kind) && (kind.Can(ItemUse.Throw) || kind.Can(ItemUse.Draw));

    /// <summary>The first usable things somebody finds are put ready by themselves.</summary>
    private void Ready(ItemKind kind)
    {
        var free = Array.IndexOf(_quick, "");
        if (free >= 0 && IsQuick(kind.Id) && Array.IndexOf(_quick, kind.Id) < 0) _quick[free] = kind.Id;
    }

    /// <summary>Draws the mana of one splinter into the store: a transfer (D48), so what is left is an empty splinter.</summary>
    public ItemStatus Draw()
    {
        var place = Bag.PlaceOf(ItemKinds.Splinter);
        if (place < 0) return ItemStatus.NotThere;
        if (!_model.TryTakeIn(Tunables.SplinterMana)) return ItemStatus.StoreFull;
        Bag.TryTake(place, 1, out var splinter);
        ItemKinds.TryGet(ItemKinds.SpentSplinter, out var spent);
        Enter(ItemKinds.Splinter, -1);
        Enter(ItemKinds.SpentSplinter, 1);
        Bag.Put(new ItemStack(spent, 1, splinter.Warmth));
        return ItemStatus.Ok;
    }

    /// <summary>The player has read a kind closely. True the first time.</summary>
    public bool Learn(string kind) => ItemKinds.TryGet(kind, out _) && _known.Add(kind);

    // ---- saving

    public BelongingsSnapshot Snapshot() => new(
        Bag.Stacks.ToArray(),
        _things.Values.Select(t => new ThingRow(t.Id, t.Kind.Id, t.Count, Lot(t).Warmth, t.Rooted)).ToArray(),
        new Dictionary<string, long>(_account, StringComparer.Ordinal), _known.ToArray(), _quick.ToArray(), Hand, _nextThing);

    /// <summary>
    /// Takes a saved state over. A row that is unknown or cannot be right is not dropped: it goes into the bag as an unknown thing. Only a
    /// snapshot whose accounts, ids or counter are impossible is refused, and then nothing changes.
    /// </summary>
    public bool TryRestore(BelongingsSnapshot saved)
    {
        if (saved.NextThing < 1 || saved.Things.Count > Tunables.MaxThings) return false;
        var ids = new HashSet<string>(StringComparer.Ordinal);
        foreach (var row in saved.Things)
            if (!ids.Add(row.Id) || !IsThingId(row.Id, saved.NextThing)) return false;
        foreach (var pair in saved.Account)
            if (pair.Value < -Tunables.MaxItemAccount || pair.Value > Tunables.MaxItemAccount) return false;

        foreach (var id in _things.Keys) _model.RemoveThing(id);
        _things.Clear();
        _account.Clear();
        _known.Clear();
        foreach (var pair in saved.Account) _account[pair.Key] = pair.Value;
        foreach (var kind in saved.Known) Learn(kind);
        var bag = new List<ItemStack>(saved.Bag);
        foreach (var row in saved.Things)
        {
            if (ItemKinds.TryGet(row.Kind, out var kind) && row.Count >= 1 && (kind.Heaps || row.Rooted || row.Count == 1)
                && row.Count <= Tunables.MaxItemAccount && ItemStack.HasSoundWarmth(row.Count, row.Warmth))
                Place(row.Id, new ItemStack(kind, row.Count, row.Warmth), row.Rooted);
            else bag.Add(ItemStack.Unknown(row.Raw));
        }
        Bag.Restore(bag);
        _nextThing = saved.NextThing;
        for (var i = 0; i < _quick.Length; i++) _quick[i] = "";
        for (var i = 0; i < _quick.Length && i < saved.Quick.Count; i++) SetQuick(i, saved.Quick[i]);
        Hand = "";
        Hold(saved.Hand);
        return true;
    }

    /// <summary>A spot of the untouched lab, or a number that has been given out already.</summary>
    private static bool IsThingId(string id, int next)
    {
        foreach (var row in StartingThings.All) if (row.Id == id) return true;
        return id.StartsWith("loose_", StringComparison.Ordinal) && int.TryParse(id.Substring(6), System.Globalization.NumberStyles.None,
            System.Globalization.CultureInfo.InvariantCulture, out var n) && n >= 1 && n < next && id == $"loose_{n}";
    }
}
