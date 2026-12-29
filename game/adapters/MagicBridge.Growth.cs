using Godot;
using MAO.Core;
using System;
using System.Collections.Generic;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>Experience and level (DESIGN 3.10), as plain Godot data.</summary>
public partial class MagicBridge
{
    /// <summary>The character did something it can learn from: {experience, first, levels, store}.</summary>
    public GDictionary Learn(string kind, string subject, long when, string where)
    {
        var got = _model.Learn(kind, subject, when, where);
        return new GDictionary { ["experience"] = got.Experience, ["first"] = got.First, ["levels"] = got.Levels, ["store"] = got.Store };
    }

    /// <summary>{level, experience, into, needed, first_store, by_level, by_training}: into of needed is the way to the next level.</summary>
    public GDictionary Growth()
    {
        return new GDictionary
        {
            ["level"] = _model.Level,
            ["experience"] = _model.Experience,
            ["into"] = _model.LevelProgress,
            ["needed"] = _model.LevelCost,
            ["first_store"] = MagicModel.MaxMana,
            ["by_level"] = _model.LevelGain,
            ["by_training"] = _model.TrainingGain
        };
    }

    /// <summary>Everything learned from: [{kind, subject, count, when, where, experience}], in the order of the first times.</summary>
    public GArray Deeds()
    {
        var sorted = new List<KeyValuePair<string, Deed>>(_model.Deeds);
        sorted.Sort((a, b) => a.Value.When != b.Value.When ? a.Value.When.CompareTo(b.Value.When) : string.CompareOrdinal(a.Key, b.Key));
        var rows = new GArray();
        foreach (var pair in sorted)
        {
            var cut = pair.Key.IndexOf(':');
            var kind = DeedKinds.Find(pair.Key.Substring(0, cut))!;
            rows.Add(new GDictionary
            {
                ["kind"] = kind.Id, ["subject"] = pair.Key.Substring(cut + 1), ["count"] = pair.Value.Count, ["when"] = pair.Value.When,
                ["where"] = pair.Value.Where, ["experience"] = kind.WorthOf(pair.Value.Count)
            });
        }
        return rows;
    }

    private static GDictionary GrowthToData(GrowthSnapshot g)
    {
        var deeds = new GDictionary();
        foreach (var pair in g.Deeds) deeds[pair.Key] = new GDictionary { ["count"] = pair.Value.Count, ["when"] = pair.Value.When, ["where"] = pair.Value.Where };
        return new GDictionary { ["deeds"] = deeds };
    }

    /// <summary>The saved block, null when there is none. Only the shape is checked here; the core judges the content.</summary>
    private static bool ReadGrowth(GDictionary data, out GrowthSnapshot? growth)
    {
        growth = null;
        if (!data.ContainsKey("growth")) return true;
        if (!ReadDict(data, "growth", out var d) || !ReadDict(d, "deeds", out var rows) || rows.Count > Tunables.MaxDeeds) return false;
        var deeds = new Dictionary<string, Deed>(StringComparer.Ordinal);
        foreach (var key in rows.Keys)
        {
            if (key.VariantType != Variant.Type.String || rows[key].VariantType != Variant.Type.Dictionary) return false;
            var row = rows[key].AsGodotDictionary();
            if (!ReadInt(row, "count", out int count) || !row.ContainsKey("when") || row["when"].VariantType != Variant.Type.Int || !ReadText(row, "where", out var where)) return false;
            deeds[key.AsString()] = new Deed(count, row["when"].AsInt64(), where!);
        }
        growth = new GrowthSnapshot(deeds);
        return true;
    }
}
