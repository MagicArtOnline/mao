using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

public enum SpellAction { Unknown, Heat, Push, Remember }

public enum CastStatus
{
    Applied,
    InvalidRecipe,
    UnknownAction,
    NoTarget,
    OutOfContact,
    InvalidMovementOrReaction,
    ThermalLimit,
    InsufficientMana,
    CounterLimit,
    // Added with the graph runtime; existing values keep their numbers.
    GraphInvalid,
    TooManyInstances,
    /// <summary>Two writers to one memory cell in one beat: neither is committed (OPEN-7, SA-T10).</summary>
    MemoryConflict,
    /// <summary>A heat aimed at a thermal zone that cannot be reached by contact (D145): refused, nothing debited. Appended; earlier values keep their numbers.</summary>
    ZoneNotAccessible,
    // Added with the opt-in ledger-backed source (SOURCE-SEAM); the pool never produces them.
    /// <summary>The source's rate for this boundary does not allow the request (D143): skipped with a reason, no debit, not retried in the window.</summary>
    SourceRateLimited,
    /// <summary>The source no longer exists, or was lost before this boundary applied (D143, D78): no debit.</summary>
    SourceLost,
    /// <summary>An engineering bound of the ledger-backed source (connections or windows in one beat) is reached; refused whole, nothing changes.</summary>
    SourceLimit
}

/// <summary>Pure logical result. The adapter must apply the accepted physical intent exactly once.</summary>
public readonly struct BranchResult
{
    public SpellAction Action { get; }
    public CastStatus Status { get; }
    public int ManaCost { get; }
    public int HeatEnergy { get; }
    public float Impulse { get; }

    internal BranchResult(SpellAction action, CastStatus status, int cost = 0, int heatEnergy = 0, float impulse = 0)
    {
        Action = action;
        Status = status;
        ManaCost = cost;
        HeatEnergy = heatEnergy;
        Impulse = impulse;
    }
}

public readonly struct TargetState
{
    public int Temperature { get; }
    public int HeatCapacity { get; }
    public bool Movable { get; }

    public TargetState(int temperature, int heatCapacity, bool movable)
    {
        Temperature = temperature;
        HeatCapacity = heatCapacity;
        Movable = movable;
    }
}

public sealed class MagicSnapshot
{
    public int Version { get; }
    public int Mana { get; }
    public int CastCount { get; }
    /// <summary>Exactly the three bodies every version has (amber, slate, bench); the other bodies are in <see cref="Bodies"/>.</summary>
    public IReadOnlyDictionary<string, TargetState> Targets { get; }
    /// <summary>Version 2 only: the logical beat. 0 for version 1.</summary>
    public int Beat { get; }
    /// <summary>Version 2 only: next instance id. 1 for version 1.</summary>
    public int NextInstanceId { get; }
    /// <summary>Version 2 only: saved (active or dormant) instances; null for version 1. Done instances are never saved.</summary>
    public IReadOnlyList<InstanceInfo>? Instances { get; }
    /// <summary>Version 4, and version 5 of a ledger-backed model: the committed state of its source (SOURCE-SEAM). Null otherwise.</summary>
    public SourceSnapshot? Source { get; }
    /// <summary>Version 3 and later: thermal zones a heat has changed (DESIGN 3.6); empty when no zone was ever touched, which is every older save.</summary>
    public IReadOnlyDictionary<string, TargetState> Zones { get; }
    /// <summary>Version 5 and later: the bodies beyond the first three that differ from untouched (DESIGN 3.7); empty in every older version.</summary>
    public IReadOnlyDictionary<string, TargetState> Bodies { get; }
    /// <summary>Version 6, and version 7 of a character that also absorbed: what was absorbed and trained (DESIGN 3.8); null otherwise.</summary>
    public AbsorptionSnapshot? Absorption { get; }
    /// <summary>Version 7: what the character learned from (DESIGN 3.10); null in every older version.</summary>
    public GrowthSnapshot? Growth { get; }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets)
        : this(version, mana, castCount, targets, 0, 1, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances)
        : this(version, mana, castCount, targets, beat, nextInstanceId, instances, null, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances, IReadOnlyDictionary<string, TargetState>? zones)
        : this(version, mana, castCount, targets, beat, nextInstanceId, instances, zones, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances, IReadOnlyDictionary<string, TargetState>? zones, SourceSnapshot? source)
        : this(version, mana, castCount, targets, beat, nextInstanceId, instances, zones, source, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances, IReadOnlyDictionary<string, TargetState>? zones, SourceSnapshot? source,
        IReadOnlyDictionary<string, TargetState>? bodies)
        : this(version, mana, castCount, targets, beat, nextInstanceId, instances, zones, source, bodies, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances, IReadOnlyDictionary<string, TargetState>? zones, SourceSnapshot? source,
        IReadOnlyDictionary<string, TargetState>? bodies, AbsorptionSnapshot? absorption, GrowthSnapshot? growth = null)
    {
        Absorption = absorption;
        Growth = growth;
        Source = source;
        if (targets is null) throw new ArgumentNullException(nameof(targets));
        Version = version;
        Mana = mana;
        CastCount = castCount;
        var copy = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var pair in targets) copy.Add(pair.Key, pair.Value);
        Targets = new ReadOnlyDictionary<string, TargetState>(copy);
        var zoneCopy = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (zones is not null) foreach (var pair in zones) zoneCopy.Add(pair.Key, pair.Value);
        Zones = new ReadOnlyDictionary<string, TargetState>(zoneCopy);
        var bodyCopy = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (bodies is not null) foreach (var pair in bodies) bodyCopy.Add(pair.Key, pair.Value);
        Bodies = new ReadOnlyDictionary<string, TargetState>(bodyCopy);
        Beat = beat;
        NextInstanceId = nextInstanceId;
        Instances = instances is null ? null : new List<InstanceInfo>(instances).AsReadOnly();
    }
}
