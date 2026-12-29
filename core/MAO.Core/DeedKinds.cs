using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>One kind of thing a character learns from (DESIGN 3.10).</summary>
public sealed class DeedKind
{
    public string Id { get; }
    /// <summary>Experience of the first time.</summary>
    public int Experience { get; }
    /// <summary>True when doing it again still teaches something, half as much each time; false for what is found only once.</summary>
    public bool Repeats { get; }
    public DeedKind(string id, int experience, bool repeats) { Id = id; Experience = experience; Repeats = repeats; }

    /// <summary>Experience of the nth time, counted from 1: half of the time before.</summary>
    public int Worth(int time) => time == 1 ? Experience : Repeats && time <= 31 ? Experience >> (time - 1) : 0;

    /// <summary>Experience of the first n times together.</summary>
    public long WorthOf(int count)
    {
        long sum = 0;
        for (var i = 1; i <= Math.Min(count, 31); i++) sum += Worth(i);
        return sum;
    }
}

/// <summary>The one table of what gives experience. The numbers are lab values of <see cref="Tunables"/>.</summary>
public static class DeedKinds
{
    public static IReadOnlyList<DeedKind> All { get; } = new[]
    {
        new DeedKind("heat", Tunables.HeatDeed, true),
        new DeedKind("hot", Tunables.HotDeed, true),
        new DeedKind("push", Tunables.PushDeed, true),
        new DeedKind("read", Tunables.ReadDeed, true),
        new DeedKind("shape", Tunables.ShapeDeed, true),
        new DeedKind("calm", Tunables.CalmDeed, true),
        new DeedKind("land", Tunables.LandDeed, false),
        new DeedKind("place", Tunables.PlaceDeed, false)
    };

    public static DeedKind? Find(string? id)
    {
        foreach (var kind in All) if (kind.Id == id) return kind;
        return null;
    }
}
