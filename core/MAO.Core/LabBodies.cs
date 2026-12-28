using System;
using System.Collections.Generic;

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
/// temperature; a thing whose parts must differ is a set of zones instead (<see cref="ThermalZones"/>). To add a body, add a row here, its
/// capacity to <see cref="Tunables"/> and its place in the scene's own table; a new row needs no new snapshot version. Lab numbers, not balance.
/// </summary>
public static class LabBodies
{
    public static IReadOnlyList<LabBody> All { get; } = Array.AsReadOnly(new[]
    {
        new LabBody("amber", Tunables.AmberHeatCapacity, true, inEverySnapshot: true),
        new LabBody("slate", Tunables.SlateHeatCapacity, true, inEverySnapshot: true),
        new LabBody("bench", Tunables.BenchHeatCapacity, false, inEverySnapshot: true),
        new LabBody("crate", Tunables.CrateHeatCapacity, true),
        new LabBody("barrel", Tunables.BarrelHeatCapacity, true),
        new LabBody("log", Tunables.LogHeatCapacity, true),
        new LabBody("sack", Tunables.SackHeatCapacity, true),
        new LabBody("jar", Tunables.JarHeatCapacity, true),
        new LabBody("pebble", Tunables.PebbleHeatCapacity, true),
        new LabBody("cobble", Tunables.CobbleHeatCapacity, true),
        new LabBody("boulder", Tunables.BoulderHeatCapacity, true),
        new LabBody("lantern", Tunables.LanternHeatCapacity, true),
        new LabBody("wall", Tunables.WallHeatCapacity, false),
        new LabBody("rock", Tunables.RockHeatCapacity, false),
        new LabBody("post", Tunables.PostHeatCapacity, false)
    });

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
