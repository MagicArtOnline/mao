using Godot;
using MAO.Core;
using System;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>Candidate Godot cross-language adapter, not part of the simulation core.</summary>
public partial class MagicBridge : RefCounted
{
    private readonly MagicModel _model = new();

    public string BackendName() => "CSharp";
    public int MaxMana() => MagicModel.MaxMana;
    public int GetMana() => _model.Mana;
    public int GetCastCount() => _model.CastCount;
    public bool TrySpend(int amount) => _model.TrySpend(amount);

    public GDictionary GetTargets()
    {
        var dict = new GDictionary();
        foreach (var pair in _model.Snapshot().Targets)
        {
            var target = pair.Value;
            dict[pair.Key] = new GDictionary
            {
                ["temperature"] = target.Temperature,
                ["capacity"] = target.HeatCapacity,
                ["movable"] = target.Movable
            };
        }
        return dict;
    }

    public GArray Cast(GArray actions, string target, bool contact, bool reactionValid)
    {
        if (actions.Count < 1 || actions.Count > 2)
            return new GArray { new GDictionary { ["action"] = "recipe", ["status"] = "invalid recipe", ["cost"] = 0 } };

        var parsed = new SpellAction[actions.Count];
        for (var i = 0; i < actions.Count; i++)
        {
            parsed[i] = actions[i].VariantType == Variant.Type.String
                ? actions[i].AsString() switch { "heat" => SpellAction.Heat, "push" => SpellAction.Push, _ => SpellAction.Unknown }
                : SpellAction.Unknown;
        }

        var result = new GArray();
        var rows = _model.Cast(parsed, target, contact, reactionValid);
        for (var i = 0; i < rows.Count; i++)
        {
            var row = rows[i];
            // Echo the caller's own action value (as the GDScript model does), so an unknown
            // action is reported by name instead of the typed core's anonymous "Unknown".
            var item = new GDictionary
            {
                ["action"] = row.Status is CastStatus.InvalidRecipe or CastStatus.CounterLimit ? "recipe" : actions[i],
                ["status"] = StatusText(row.Status),
                ["cost"] = row.ManaCost
            };
            if (row.HeatEnergy > 0) item["energy"] = row.HeatEnergy;
            if (row.Impulse > 0) item["impulse"] = row.Impulse;
            result.Add(item);
        }
        return result;
    }

    private static string StatusText(CastStatus status) => status switch
    {
        CastStatus.Applied => "ok",
        CastStatus.InvalidRecipe => "invalid recipe",
        CastStatus.UnknownAction => "unknown action",
        CastStatus.NoTarget => "no target",
        CastStatus.OutOfContact => "out of contact",
        CastStatus.InvalidMovementOrReaction => "no valid movement/reaction",
        CastStatus.ThermalLimit => "thermal limit",
        CastStatus.InsufficientMana => "insufficient mana",
        CastStatus.CounterLimit => "cast counter limit",
        _ => "unknown result"
    };

    public GDictionary Snapshot() => new()
    {
        ["version"] = MagicModel.Version,
        ["mana"] = _model.Mana,
        ["cast_count"] = _model.CastCount,
        ["targets"] = GetTargets()
    };

    private static bool ReadInt(GDictionary dict, string key, out int value)
    {
        value = 0;
        if (!dict.ContainsKey(key) || dict[key].VariantType != Variant.Type.Int) return false;
        long raw = dict[key].AsInt64();
        if (raw < int.MinValue || raw > int.MaxValue) return false;
        value = (int)raw;
        return true;
    }

    public bool Restore(GDictionary data)
    {
        if (!ReadInt(data, "version", out int version) || !ReadInt(data, "mana", out int mana)
            || !ReadInt(data, "cast_count", out int casts) || !data.ContainsKey("targets")
            || data["targets"].VariantType != Variant.Type.Dictionary)
            return false;
        var input = data["targets"].AsGodotDictionary();
        var targets = new System.Collections.Generic.Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (input.Count != 3) return false;
        foreach (var id in new[] { "amber", "slate", "bench" })
        {
            if (!input.ContainsKey(id) || input[id].VariantType != Variant.Type.Dictionary) return false;
            var row = input[id].AsGodotDictionary();
            if (!ReadInt(row, "temperature", out int temp) || !ReadInt(row, "capacity", out int capacity)
                || !row.ContainsKey("movable") || row["movable"].VariantType != Variant.Type.Bool)
                return false;
            targets[id] = new TargetState(temp, capacity, row["movable"].AsBool());
        }
        return _model.TryRestore(new MagicSnapshot(version, mana, casts, targets));
    }
}
