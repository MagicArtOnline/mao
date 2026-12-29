using System.Text.Json;
using System.Text.Json.Serialization;

namespace MAO.Creatures;

internal sealed record SaveData(string Version, long Seed, long Step, List<ColdSpot> ColdSpots, List<Region> Regions, List<Creature> Creatures, List<Thing> Things);

/// <summary>The lab's own save text. Numbers are written so that they read back to the same bits.</summary>
internal static class SaveFormat
{
    public const string Version = "mao.creature-lab/1";

    private static readonly JsonSerializerOptions Options = new()
    {
        Converters = { new JsonStringEnumConverter() },
        RespectRequiredConstructorParameters = true,
        RespectNullableAnnotations = true
    };

    public static string Write(SaveData data) => JsonSerializer.Serialize(data, Options);

    public static SaveData Read(string text)
    {
        SaveData? data;
        try { data = JsonSerializer.Deserialize<SaveData>(text, Options); }
        catch (Exception e) when (e is JsonException or NotSupportedException) { throw new FormatException("not a creature save", e); }
        if (data is null || data.Version != Version) throw new FormatException("unknown save version");
        if (Problem(data) is { } problem) throw new FormatException(problem);
        return data;
    }

    /// <summary>The first thing that would let an individual or an object exist twice, or point at nothing.</summary>
    private static string? Problem(SaveData d)
    {
        var regions = new Dictionary<RegionId, Region>();
        foreach (var r in d.Regions)
        {
            var whole = r.Capacity.Length == Species.All.Count && r.Homes.Length == Species.All.Count && r.Generations.Length == Species.All.Count
                && r.Homes.All(h => h.Length == Lab.HomesPerRegion);
            if (!whole || !regions.TryAdd(r.Id, r)) return $"region {r.Id} is damaged or listed twice";
        }
        var creatures = new Dictionary<CreatureId, Creature>();
        foreach (var c in d.Creatures)
        {
            if (!Enum.IsDefined(c.Id.Species) || !creatures.TryAdd(c.Id, c)) return $"{c.Id} is unknown or listed twice";
            if (!regions.ContainsKey(c.Home) || c.Group is < 0 or >= Lab.HomesPerRegion) return $"{c.Id} has no home";
            if (!regions.TryGetValue(new RegionId(c.Id.X, c.Id.Z), out var born)) return $"{c.Id} was born nowhere";
            var places = born.Generations[(int)c.Id.Species];
            if (c.Id.Index < 0 || c.Id.Index >= places.Length || places[c.Id.Index] != c.Id.Generation) return $"{c.Id} does not match its birth place";
        }
        var things = new Dictionary<int, Thing>();
        foreach (var t in d.Things) if (!things.TryAdd(t.Id, t)) return $"thing {t.Id} is listed twice";
        var held = d.Creatures.SelectMany(c => c.Swallowed.Select(t => (Thing: t, By: (CreatureId?)c.Id))).ToList();
        var sound = held.Count == things.Values.Count(t => t.HeldBy is not null)
            && held.Select(h => h.Thing).Distinct().Count() == held.Count
            && held.All(h => things.TryGetValue(h.Thing, out var t) && t.HeldBy == h.By);
        return sound ? null : "a swallowed thing and its holder disagree";
    }
}
