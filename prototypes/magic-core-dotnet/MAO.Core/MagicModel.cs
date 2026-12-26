using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

public enum SpellAction { Unknown, Heat, Push }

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
    CounterLimit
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
    public IReadOnlyDictionary<string, TargetState> Targets { get; }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets)
    {
        if (targets is null) throw new ArgumentNullException(nameof(targets));
        Version = version;
        Mana = mana;
        CastCount = castCount;
        var copy = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var pair in targets) copy.Add(pair.Key, pair.Value);
        Targets = new ReadOnlyDictionary<string, TargetState>(copy);
    }
}

/// <summary>
/// Candidate port of the first sandbox's bounded, synchronous logical model.
/// Not production scheduling, conservation, authority, or arbitrary graph execution.
/// No Godot, graphics, physics, filesystem or clock dependencies.
/// </summary>
public sealed class MagicModel
{
    public const int Version = 1;
    public const int MaxMana = 100;
    public const int HeatCost = 2;
    public const int PushCost = 1;
    public const int HeatEnergy = 20;
    public const int MaxTemperature = 200;
    public const float PushImpulse = 3.0f;
    public const int MaxCastCount = 1_000_000_000;

    private static Dictionary<string, TargetState> NewTargets() => new(StringComparer.Ordinal)
    {
        ["amber"] = new(20, 2, true),
        ["slate"] = new(20, 4, true),
        ["bench"] = new(20, 10, false)
    };

    private Dictionary<string, TargetState> _targets = NewTargets();
    public int Mana { get; private set; } = MaxMana;
    public int CastCount { get; private set; }

    public bool TryGetTarget(string id, out TargetState state) => _targets.TryGetValue(id, out state);

    public IReadOnlyList<BranchResult> Cast(
        IReadOnlyList<SpellAction>? actions, string? targetId, bool contact, bool reactionValid = true)
    {
        if (actions is null || actions.Count < 1 || actions.Count > 2 ||
            (actions.Count == 2 && actions[0] == actions[1]))
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.InvalidRecipe) });
        if (CastCount >= MaxCastCount)
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.CounterLimit) });

        CastCount++;
        var results = new List<BranchResult>(actions.Count);
        for (var i = 0; i < actions.Count; i++)
            results.Add(Apply(actions[i], targetId, contact, reactionValid));
        return results.AsReadOnly();
    }

    private BranchResult Apply(SpellAction action, string? targetId, bool contact, bool reactionValid)
    {
        if (action != SpellAction.Heat && action != SpellAction.Push)
            return new(action, CastStatus.UnknownAction);
        if (targetId is null || !_targets.TryGetValue(targetId, out var target))
            return new(action, CastStatus.NoTarget);
        if (!contact)
            return new(action, CastStatus.OutOfContact);
        if (action == SpellAction.Push && (!target.Movable || !reactionValid))
            return new(action, CastStatus.InvalidMovementOrReaction);
        if (action == SpellAction.Heat &&
            target.Temperature + HeatEnergy / target.HeatCapacity > MaxTemperature)
            return new(action, CastStatus.ThermalLimit);

        var cost = action == SpellAction.Heat ? HeatCost : PushCost;
        if (Mana < cost)
            return new(action, CastStatus.InsufficientMana);

        Mana -= cost;
        if (action == SpellAction.Heat)
        {
            _targets[targetId] = new TargetState(target.Temperature + HeatEnergy / target.HeatCapacity,
                target.HeatCapacity, target.Movable);
            return new(action, CastStatus.Applied, cost, heatEnergy: HeatEnergy);
        }
        return new(action, CastStatus.Applied, cost, impulse: PushImpulse);
    }

    /// <summary>Lab-only debit for a validated synchronous world operation.</summary>
    public bool TrySpend(int amount)
    {
        if (amount <= 0 || amount > Mana) return false;
        Mana -= amount;
        return true;
    }

    public MagicSnapshot Snapshot() => new(Version, Mana, CastCount, _targets);

    /// <summary>Validate all fields before replacing any live state. No replay.</summary>
    public bool TryRestore(MagicSnapshot? snapshot)
    {
        if (snapshot is null || snapshot.Version != Version || snapshot.Mana < 0 ||
            snapshot.Mana > MaxMana || snapshot.CastCount < 0 || snapshot.CastCount > MaxCastCount)
            return false;
        var candidate = NewTargets();
        if (snapshot.Targets.Count != candidate.Count) return false;
        foreach (var pair in NewTargets())
        {
            if (!snapshot.Targets.TryGetValue(pair.Key, out var state) ||
                state.Temperature < 20 || state.Temperature > MaxTemperature ||
                state.HeatCapacity != pair.Value.HeatCapacity || state.Movable != pair.Value.Movable)
                return false;
            candidate[pair.Key] = state;
        }
        _targets = candidate;
        Mana = snapshot.Mana;
        CastCount = snapshot.CastCount;
        return true;
    }
}
