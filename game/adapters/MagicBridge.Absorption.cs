using Godot;
using MAO.Core;
using System;
using System.Collections.Generic;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>Absorbing mana and training the store (DESIGN 3.8), as plain Godot data.</summary>
public partial class MagicBridge
{
    public int Capacity() => _model.Capacity;
    /// <summary>How deep the present concentration is, 0 to 1.</summary>
    public float CalmShare() => _model.Calm / (float)Tunables.DeepCalm;
    /// <summary>How much of the next mana is already in, 0 to 1.</summary>
    public float RemainderShare() => _model.Remainder / (float)Tunables.GrainsPerMana;
    /// <summary>Mana per tick a place would bring to a store with room for it.</summary>
    public float Flow(string place, int reach, int posture) => MagicModel.Flow(place, reach, ToPosture(posture)) / (float)Tunables.GrainsPerMana;

    /// <summary>One tick of absorption: {grains, mana, grew}.</summary>
    public GDictionary Absorb(string place, int reach, int posture, bool steadyBreath)
    {
        var result = _model.Absorb(place, reach, ToPosture(posture), steadyBreath);
        return new GDictionary { ["grains"] = result.Grains, ["mana"] = result.Mana, ["grew"] = result.Grew };
    }

    private static Posture ToPosture(int posture) => Enum.IsDefined(typeof(Posture), posture) ? (Posture)posture : Posture.Moving;

    private static GDictionary AbsorptionToData(AbsorptionSnapshot a)
    {
        var taken = new GDictionary();
        foreach (var pair in a.Taken) taken[pair.Key] = pair.Value;
        return new GDictionary
        {
            ["remainder"] = a.Remainder,
            ["capacity_gain"] = a.CapacityGain,
            ["progress"] = a.Progress,
            ["calm"] = a.Calm,
            ["taken"] = taken
        };
    }

    /// <summary>The saved block, null when there is none. Only the shape is checked here; the core judges the content.</summary>
    private static bool ReadAbsorption(GDictionary data, out AbsorptionSnapshot? absorption)
    {
        absorption = null;
        if (!data.ContainsKey("absorption")) return true;
        if (!ReadDict(data, "absorption", out var d) || !ReadInt(d, "remainder", out int remainder) || !ReadInt(d, "capacity_gain", out int gain)
            || !ReadInt(d, "progress", out int progress) || !ReadInt(d, "calm", out int calm)
            || !ReadDict(d, "taken", out var rows) || rows.Count > ManaPlaces.All.Count) return false;
        var taken = new Dictionary<string, long>(StringComparer.Ordinal);
        foreach (var key in rows.Keys)
        {
            if (key.VariantType != Variant.Type.String || rows[key].VariantType != Variant.Type.Int) return false;
            taken[key.AsString()] = rows[key].AsInt64();
        }
        absorption = new AbsorptionSnapshot(remainder, gain, progress, calm, taken);
        return true;
    }
}
