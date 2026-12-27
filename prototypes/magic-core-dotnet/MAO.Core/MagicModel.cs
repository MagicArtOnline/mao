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
    CounterLimit,
    // Added with the graph runtime; existing values keep their numbers.
    GraphInvalid,
    TooManyInstances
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
public sealed class MagicModel : IGraphWorld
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

    /// <summary>Largest beat the model accepts; keeps beat + wait inside int range.</summary>
    public const int MaxBeat = 1_000_000_000;

    private readonly List<GraphInstance> _instances = new();
    private int _beat;
    private int _nextInstanceId = 1;

    public int Beat => _beat;
    public int NextInstanceId => _nextInstanceId;

    /// <summary>Copies of all instances (active, done, dormant) in id order.</summary>
    public IReadOnlyList<InstanceInfo> Instances()
    {
        var list = new List<InstanceInfo>(_instances.Count);
        foreach (var i in _instances) list.Add(Info(i));
        return list.AsReadOnly();
    }

    private static InstanceInfo Info(GraphInstance i) => new(i.Id, i.Status, i.Reason, i.TargetId, i.Graph, i.Pending);

    /// <summary>
    /// Compatibility path: the legacy recipe API, now evaluated as a graph (DESIGN 11). Same signature and
    /// results as before; the 1..2 / no-duplicate rules live here, not in the graph validator.
    /// </summary>
    public IReadOnlyList<BranchResult> Cast(
        IReadOnlyList<SpellAction>? actions, string? targetId, bool contact, bool reactionValid = true)
    {
        if (actions is null || actions.Count < 1 || actions.Count > 2 ||
            (actions.Count == 2 && actions[0] == actions[1]))
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.InvalidRecipe) });
        if (CastCount >= MaxCastCount)
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.CounterLimit) });

        // A legacy graph has no wait, so its instance is done at once: the active-instance bound does not apply.
        var cast = SpawnCore(LegacyRecipe.ToGraph(actions), targetId, new Env(contact, reactionValid), false);
        if (!cast.Accepted) throw new InvalidOperationException("legacy recipe graph was refused: " + cast.Reason);
        var rows = cast.Trace.Rows;
        var results = new List<BranchResult>(actions.Count);
        var next = 0;
        foreach (var action in actions)
        {
            if (action != SpellAction.Heat && action != SpellAction.Push)
            {
                results.Add(new BranchResult(action, CastStatus.UnknownAction));
                continue;
            }
            var row = rows[next++];
            results.Add(new BranchResult(row.Action, row.Status, row.ManaCost, row.HeatEnergy, row.Impulse));
        }
        return results.AsReadOnly();
    }

    /// <summary>
    /// Create an instance and evaluate the current beat for it (DESIGN 7.4). Order: validate, counter bound,
    /// instance bound, then CastCount++ and evaluation. A refusal debits nothing and creates nothing.
    /// </summary>
    public GraphCastResult Spawn(SpellGraph? graph, string? targetId, Env env) => SpawnCore(graph, targetId, env, true);

    private GraphCastResult SpawnCore(SpellGraph? graph, string? targetId, Env env, bool enforceInstanceBound)
    {
        var trace = new GraphTrace();
        var check = GraphValidator.Validate(graph);
        if (!check.Ok)
        {
            trace.Add(new GraphRow(null, SpellAction.Unknown, CastStatus.GraphInvalid, check.Reason));
            return new GraphCastResult(false, CastStatus.GraphInvalid, check.Reason, 0, trace);
        }
        if (CastCount >= MaxCastCount)
        {
            trace.Add(new GraphRow(null, SpellAction.Unknown, CastStatus.CounterLimit));
            return new GraphCastResult(false, CastStatus.CounterLimit, GraphReason.None, 0, trace);
        }
        if (enforceInstanceBound && ActiveCount() >= GraphLimits.MaxActiveInstances)
        {
            trace.Add(new GraphRow(null, SpellAction.Unknown, CastStatus.TooManyInstances));
            return new GraphCastResult(false, CastStatus.TooManyInstances, GraphReason.None, 0, trace);
        }

        CastCount++;
        var inst = new GraphInstance(_nextInstanceId++, graph!, targetId)
        {
            Compiled = CompiledGraph.Build(graph!),
            Status = InstanceStatus.Active
        };
        _instances.Add(inst);
        var requests = new List<Request>();
        GraphRuntime.Plan(inst, _beat, env, true, this, trace, requests);
        GraphRuntime.Apply(this, requests, _beat, env, trace);
        Finish(inst);
        return new GraphCastResult(true, CastStatus.Applied, GraphReason.None, inst.Id, trace);
    }

    /// <summary>
    /// The world reaches <paramref name="beat"/> (DESIGN 7.4): every active instance plans against the committed
    /// state, then all requests apply in order. A beat that does not move forward changes nothing.
    /// </summary>
    public GraphTrace Advance(int beat, Env env)
    {
        var trace = new GraphTrace();
        if (beat <= _beat || beat > MaxBeat) return trace;
        _beat = beat;
        var requests = new List<Request>();
        foreach (var inst in _instances)
            if (inst.Status == InstanceStatus.Active)
                GraphRuntime.Plan(inst, _beat, env, false, this, trace, requests);
        GraphRuntime.Apply(this, requests, _beat, env, trace);
        foreach (var inst in _instances.ToArray())
            if (inst.Status == InstanceStatus.Active) Finish(inst);
        return trace;
    }

    private int ActiveCount()
    {
        var n = 0;
        foreach (var i in _instances) if (i.Status == InstanceStatus.Active) n++;
        return n;
    }

    /// <summary>No pending delivery left means done (DESIGN 7.3 step 5). Only a bounded tail of done instances is kept.</summary>
    private void Finish(GraphInstance inst)
    {
        if (inst.Pending.Count > 0) return;
        inst.Status = InstanceStatus.Done;
        var done = 0;
        foreach (var i in _instances) if (i.Status == InstanceStatus.Done) done++;
        for (var k = 0; done > GraphLimits.MaxRetainedDone && k < _instances.Count; )
        {
            if (_instances[k].Status == InstanceStatus.Done) { _instances.RemoveAt(k); done--; }
            else k++;
        }
    }

    BranchResult IGraphWorld.ApplyAction(SpellAction action, string? targetId, bool contact, bool reactionValid) =>
        Apply(action, targetId, contact, reactionValid);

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
        // A version 1 snapshot has no graph runtime: no instances, beat 0 [PT-8].
        _instances.Clear();
        _beat = 0;
        _nextInstanceId = 1;
        return true;
    }
}
