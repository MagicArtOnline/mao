using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

/// <summary>A kind of place mana can be absorbed from: a named source with a rate (D118, DESIGN 3.8).</summary>
public sealed class ManaPlace
{
    public string Id { get; }
    /// <summary>Grains one tick gives to somebody on the move in the middle of the place.</summary>
    public int GrainsPerTick { get; }
    public ManaPlace(string id, int grainsPerTick) { Id = id; GrainsPerTick = grainsPerTick; }
}

/// <summary>The kinds of place, one row each. Open ground is everywhere; another place adds to it where it reaches.</summary>
public static class ManaPlaces
{
    public static readonly ManaPlace Open = new("open", Tunables.OpenGroundGrains);

    public static readonly IReadOnlyList<ManaPlace> All = new ReadOnlyCollection<ManaPlace>(new[]
    {
        Open,
        new ManaPlace("roots", Tunables.OldRootsGrains),
        new ManaPlace("frost", Tunables.FrostStainGrains)
    });

    public static bool TryGet(string? id, out ManaPlace place)
    {
        foreach (var row in All)
            if (string.Equals(row.Id, id, StringComparison.Ordinal)) { place = row; return true; }
        place = Open;
        return false;
    }
}
