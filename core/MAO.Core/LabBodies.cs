using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.Core;

/// <summary>One body of the lab: what the rules need to know about it and nothing else (mass, shape and looks belong to the scene).</summary>
public sealed class LabBody
{
    public string Id { get; }
    public int HeatCapacity { get; }
    public bool Movable { get; }
    /// <summary>One of the three bodies every snapshot version carries in <c>targets</c>. All others are saved in <c>bodies</c>, once changed.</summary>
    public bool InEverySnapshot { get; }

    internal LabBody(string id, int heatCapacity, bool movable, bool inEverySnapshot = false)
    {
        Id = id;
        HeatCapacity = heatCapacity;
        Movable = movable;
        InEverySnapshot = inEverySnapshot;
    }

    /// <summary>The state of a body nobody has touched.</summary>
    public TargetState Untouched => new(Tunables.InitialTemperature, HeatCapacity, Movable);
}

/// <summary>
/// The catalogue of lab bodies (DESIGN 3.7): the one table of what a spell can act on besides the thermal zones. A body is one lump with one
/// temperature; a thing whose parts must differ is a set of zones instead (<see cref="ThermalZones"/>). To add a body, add a row here (or
/// one more to the count of its kind), its capacity to <see cref="Tunables"/> and its place in the scene's own table; a new row needs no new snapshot version. Lab numbers, not balance.
/// </summary>
public static class LabBodies
{
    public static IReadOnlyList<LabBody> All { get; } = Array.AsReadOnly(new[]
    {
        new[]
        {
            new LabBody("amber", Tunables.AmberHeatCapacity, true, inEverySnapshot: true),
            new LabBody("slate", Tunables.SlateHeatCapacity, true, inEverySnapshot: true),
            new LabBody("bench", Tunables.BenchHeatCapacity, false, inEverySnapshot: true)
        },
        Alike(5, "crate", Tunables.CrateHeatCapacity, true),
        Alike(2, "barrel", Tunables.BarrelHeatCapacity, true),
        Alike(3, "log", Tunables.LogHeatCapacity, true),
        Alike(1, "sack", Tunables.SackHeatCapacity, true),
        Alike(1, "jar", Tunables.JarHeatCapacity, true),
        Alike(2, "bucket", Tunables.BucketHeatCapacity, true),
        Alike(1, "pebble", Tunables.PebbleHeatCapacity, true),
        Alike(1, "cobble", Tunables.CobbleHeatCapacity, true),
        Alike(1, "boulder", Tunables.BoulderHeatCapacity, true),
        Alike(1, "lantern", Tunables.LanternHeatCapacity, true),
        Alike(1, "wall", Tunables.WallHeatCapacity, false),
        Alike(1, "rock", Tunables.RockHeatCapacity, false),
        Alike(1, "post", Tunables.PostHeatCapacity, false),
        Alike(1, "hearth", Tunables.HearthHeatCapacity, false),
        Alike(1, "mast", Tunables.MastHeatCapacity, false),
        Alike(1, "bridge", Tunables.BridgeHeatCapacity, false),
        Alike(1, "woodpile", Tunables.WoodpileHeatCapacity, false),
        Alike(1, "shelter", Tunables.ShelterHeatCapacity, false),
        Alike(1, "gauge", Tunables.GaugeHeatCapacity, false),
        Alike(2, "rail", Tunables.RailHeatCapacity, false),
        Alike(3, "pole", Tunables.PoleHeatCapacity, false),
        Alike(10, "outcrop", Tunables.OutcropHeatCapacity, false)
    }.SelectMany(row => row).ToArray());

    /// <summary>One row for things of a kind: "crate", then "crate_2", "crate_3" and so on. Each is a body of its own with its own temperature.</summary>
    private static LabBody[] Alike(int count, string id, int heatCapacity, bool movable) =>
        Enumerable.Range(1, count).Select(n => new LabBody(n == 1 ? id : $"{id}_{n}", heatCapacity, movable)).ToArray();

    private static readonly Dictionary<string, LabBody> ById = Index();

    private static Dictionary<string, LabBody> Index()
    {
        var index = new Dictionary<string, LabBody>(StringComparer.Ordinal);
        foreach (var body in All) index.Add(body.Id, body);
        return index;
    }

    public static bool TryGet(string? id, out LabBody body)
    {
        body = null!;
        return id is not null && ById.TryGetValue(id, out body!);
    }

    /// <summary>Every body, untouched, in catalogue order.</summary>
    internal static Dictionary<string, TargetState> NewStates()
    {
        var states = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var body in All) states.Add(body.Id, body.Untouched);
        return states;
    }
}
