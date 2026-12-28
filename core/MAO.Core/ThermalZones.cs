using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// The lab's thermal zones (DESIGN 3.6, D145): a heating target is one supported zone on a body, never "the whole pot". A zone is an ordinary
/// target id with its own capacity; it starts at the initial temperature and is recorded in the model (and in a snapshot) only once a heat
/// has changed it, so a model that never uses a zone is byte-for-byte what it was before. Capacities are lab numbers (Tunables), not calibration.
/// </summary>
internal static class ThermalZones
{
    /// <summary>The lab method name every typed read reports; a different method is a different version of read (D145, D68).</summary>
    public const string TouchMethod = "touch.band3";

    private readonly struct Zone
    {
        public readonly int Capacity;
        public readonly bool Accessible;
        public Zone(int capacity, bool accessible) { Capacity = capacity; Accessible = accessible; }
    }

    private static readonly Dictionary<string, Zone> Table = new(StringComparer.Ordinal)
    {
        ["potside"] = new(Tunables.PotSideHeatCapacity, true),
        ["potbase"] = new(Tunables.PotBaseHeatCapacity, true),
        ["water"] = new(Tunables.WaterHeatCapacity, false)
    };

    public static bool IsZone(string? id) => id is not null && Table.ContainsKey(id);

    /// <summary>Ids in a fixed (ordinal) order, for snapshots and tests.</summary>
    public static IReadOnlyList<string> Ids()
    {
        var ids = new List<string>(Table.Keys);
        ids.Sort(StringComparer.Ordinal);
        return ids;
    }

    /// <summary>A zone that is not reachable by touch cannot be read or heated, and nothing is inferred for it from a neighbour (D145).</summary>
    public static bool IsAccessible(string id) => !Table.TryGetValue(id, out var z) || z.Accessible;

    /// <summary>The state of a zone nobody has changed. Zones are never movable.</summary>
    public static bool TryDefault(string id, out TargetState state)
    {
        if (Table.TryGetValue(id, out var z)) { state = new TargetState(Tunables.InitialTemperature, z.Capacity, false); return true; }
        state = default;
        return false;
    }
}
