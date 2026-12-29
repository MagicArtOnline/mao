using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

/// <summary>What a character did with one subject: heated stone, found the ridge.</summary>
public sealed class Deed
{
    /// <summary>Times it was done.</summary>
    public int Count { get; }
    /// <summary>When it was done first, in the caller's own seconds. The core has no clock: it keeps the number and never reads it.</summary>
    public long When { get; }
    /// <summary>The land where it was done first, "" when nobody said.</summary>
    public string Where { get; }
    public Deed(int count, long when, string where) { Count = count; When = when; Where = where; }
}

/// <summary>What one call of <see cref="MagicModel.Learn"/> did.</summary>
public readonly struct LearnResult
{
    /// <summary>Experience it gave; 0 for something done too often, or for a deed the core does not know.</summary>
    public int Experience { get; }
    /// <summary>True the first time.</summary>
    public bool First { get; }
    /// <summary>Levels gained by it.</summary>
    public int Levels { get; }
    /// <summary>Mana the store became larger by.</summary>
    public int Store { get; }
    public LearnResult(int experience, bool first, int levels, int store) { Experience = experience; First = first; Levels = levels; Store = store; }
}

/// <summary>The saved deeds (snapshot version 7, DESIGN 10.1), by "kind:subject". Plain data; the restorer judges it.</summary>
public sealed class GrowthSnapshot
{
    public IReadOnlyDictionary<string, Deed> Deeds { get; }
    public GrowthSnapshot(IReadOnlyDictionary<string, Deed> deeds)
    {
        if (deeds is null) throw new ArgumentNullException(nameof(deeds));
        var copy = new Dictionary<string, Deed>(StringComparer.Ordinal);
        foreach (var pair in deeds) copy.Add(pair.Key, pair.Value);
        Deeds = new ReadOnlyDictionary<string, Deed>(copy);
    }
}

/// <summary>
/// Experience and level (D61, D62, D66, D100; DESIGN 3.10). Only the deeds are state. Experience, level and what the level adds to the store
/// follow from them, so a save cannot claim a level its deeds did not earn. There is no highest level, and nothing here ever goes down.
/// </summary>
internal sealed class Growth
{
    private readonly SortedDictionary<string, Deed> _deeds = new(StringComparer.Ordinal);

    public long Experience { get; private set; }
    public int Level { get; private set; } = 1;
    /// <summary>What the levels added to the store.</summary>
    public int Store { get; private set; }
    public IReadOnlyDictionary<string, Deed> Deeds => _deeds;

    /// <summary>Experience from this level to the next: dearer every time.</summary>
    public static long CostOf(int level) => Tunables.LevelFirstCost + (long)Tunables.LevelCostStep * (level - 1);

    /// <summary>Experience needed in all to reach a level.</summary>
    public static long TotalFor(int level) => (level - 1) * (long)Tunables.LevelFirstCost + (level - 1L) * (level - 2L) / 2 * Tunables.LevelCostStep;

    public static int LevelAt(long experience)
    {
        var level = 1;
        while (level < int.MaxValue && TotalFor(level + 1) <= experience) level++;
        return level;
    }

    /// <summary>What a level adds to the store: a share of the store itself for each level, so later levels add more.</summary>
    public static int StoreAt(int level)
    {
        long store = Tunables.MaxMana;
        for (var i = 1; i < level && store < Tunables.LargestStore; i++) store += Math.Max(1, store * Tunables.LevelStorePercent / 100);
        return (int)(Math.Min(store, Tunables.LargestStore) - Tunables.MaxMana);
    }

    public LearnResult Learn(string? kindId, string? subject, long when, string? where)
    {
        where ??= "";
        if (DeedKinds.Find(kindId) is not { } kind || subject is null || !GraphValidator.IsValidId(subject) || !Placed(when, where)) return default;
        var key = kind.Id + ":" + subject;
        var known = _deeds.TryGetValue(key, out var before);
        if (!known && _deeds.Count >= Tunables.MaxDeeds) return default;
        var count = known ? before!.Count : 0;
        if (count >= Tunables.MaxDeedCount) return default;
        _deeds[key] = known ? new Deed(count + 1, before!.When, before.Where) : new Deed(1, when, where);
        var got = kind.Worth(count + 1);
        var (level, store) = (Level, Store);
        Experience += got;
        Settle();
        return new LearnResult(got, !known, Level - level, Store - store);
    }

    private void Settle()
    {
        var level = LevelAt(Experience);
        if (level == Level) return;
        Level = level;
        Store = StoreAt(level);
    }

    private static bool Placed(long when, string where) =>
        when >= 0 && when <= Tunables.LatestStamp && (where.Length == 0 || GraphValidator.IsValidId(where));

    /// <summary>Null while nothing was learned, so an untouched model keeps its older snapshot version.</summary>
    public GrowthSnapshot? Describe() => _deeds.Count == 0 ? null : new GrowthSnapshot(_deeds);

    /// <summary>The growth a snapshot describes, or null when it is damaged. No block means level 1.</summary>
    public static Growth? TryRestore(GrowthSnapshot? saved)
    {
        var state = new Growth();
        if (saved is null) return state;
        if (saved.Deeds.Count is 0 or > Tunables.MaxDeeds) return null;
        foreach (var pair in saved.Deeds)
        {
            var cut = pair.Key.IndexOf(':');
            if (cut < 1 || DeedKinds.Find(pair.Key.Substring(0, cut)) is not { } kind || !GraphValidator.IsValidId(pair.Key.Substring(cut + 1))) return null;
            var deed = pair.Value;
            if (deed is null || deed.Count < 1 || deed.Count > Tunables.MaxDeedCount || deed.Where is null || !Placed(deed.When, deed.Where)) return null;
            state._deeds[pair.Key] = deed;
            state.Experience += kind.WorthOf(deed.Count);
        }
        state.Settle();
        return state;
    }
}
