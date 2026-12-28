using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

/// <summary>
/// Candidate port of the first sandbox's bounded, synchronous logical model.
/// Not production scheduling, conservation, authority, or arbitrary graph execution.
/// No Godot, graphics, physics, filesystem or clock dependencies.
/// </summary>
public sealed class MagicModel : IGraphWorld
{
    /// <summary>The legacy snapshot version (no graph runtime). Snapshot() still writes it when there is no runtime state.</summary>
    public const int Version = 1;
    /// <summary>Snapshot with beat and pending instances. Written only when there is something to save.</summary>
    public const int SnapshotVersion = 2;
    /// <summary>
    /// Version 3 adds what version 2 cannot hold: repeat ticks (`left` on a pending delivery), memory cells, and more
    /// than one delivery to the same input. Written only when an instance uses wait@2, remember@2 or recall@1; version 2
    /// keeps its meaning and is still read and still written for everything else (OPEN-5, OPEN-7).
    /// </summary>
    public const int SnapshotVersion3 = 3;
    public const int MaxMana = Tunables.MaxMana;
    public const int HeatCost = Tunables.HeatCost;
    public const int PushCost = Tunables.PushCost;
    public const int HeatEnergy = Tunables.HeatEnergy;
    public const int MaxTemperature = Tunables.MaxTemperature;
    public const float PushImpulse = Tunables.PushImpulse;
    public const int MaxCastCount = Tunables.MaxCastCount;

    internal static Dictionary<string, TargetState> NewTargets() => new(StringComparer.Ordinal)
    {
        ["amber"] = new(Tunables.InitialTemperature, Tunables.AmberHeatCapacity, true),
        ["slate"] = new(Tunables.InitialTemperature, Tunables.SlateHeatCapacity, true),
        ["bench"] = new(Tunables.InitialTemperature, Tunables.BenchHeatCapacity, false)
    };

    private Dictionary<string, TargetState> _targets = NewTargets();
    /// <summary>Thermal zones a heat has changed (DESIGN 3.6). Empty for every model that never heated a zone; an untouched zone is its default.</summary>
    private Dictionary<string, TargetState> _zones = new(StringComparer.Ordinal);

    public MagicModel() : this(new ManaPool(MaxMana), SchedulerProfile.LegacySameBoundary) { }

    /// <summary>A model following the given scheduler profile (D141, D144, D147). The default constructor keeps the legacy profile.</summary>
    public MagicModel(SchedulerProfile profile) : this(new ManaPool(MaxMana), profile) { }

    /// <summary>The seam for a different mana source (the ledger, #36). The model only asks it to debit; the lab pool is the sole shipped source.</summary>
    internal MagicModel(IManaSource mana, SchedulerProfile profile = SchedulerProfile.LegacySameBoundary)
    {
        _mana = mana ?? throw new ArgumentNullException(nameof(mana));
        Scheduler = profile;
    }
    private readonly IManaSource _mana;

    /// <summary>The boundary rules this model follows. Fixed at construction; not part of a snapshot.</summary>
    public SchedulerProfile Scheduler { get; }
    public int Mana => _mana.Available;
    public int CastCount { get; private set; }

    public bool TryGetTarget(string id, out TargetState state)
    {
        if (_targets.TryGetValue(id, out state)) return true;
        return _zones.TryGetValue(id, out state) || ThermalZones.TryDefault(id, out state);
    }

    /// <summary>Largest beat the model accepts; keeps beat + wait inside int range.</summary>
    public const int MaxBeat = Tunables.MaxBeat;

    private readonly List<GraphInstance> _instances = new();
    private int _beat;
    private int _nextInstanceId = 1;

    SchedulerProfile IGraphWorld.Profile => Scheduler;

    public int Beat => _beat;
    public int NextInstanceId => _nextInstanceId;

    /// <summary>Copies of all instances (active, done, dormant) in id order.</summary>
    public IReadOnlyList<InstanceInfo> Instances()
    {
        var list = new List<InstanceInfo>(_instances.Count);
        foreach (var i in _instances) list.Add(Info(i));
        return list.AsReadOnly();
    }

    private static InstanceInfo Info(GraphInstance i) => new(i.Id, i.Status, i.Reason, i.TargetId, i.Graph, i.Pending, i.Cells);

    /// <summary>
    /// Compatibility path: the legacy recipe API, now evaluated as a graph (DESIGN 11). Same signature and
    /// results as before; the rules live in <see cref="LegacyCast"/>.
    /// </summary>
    public IReadOnlyList<BranchResult> Cast(
        IReadOnlyList<SpellAction>? actions, string? targetId, bool contact, bool reactionValid = true) =>
        LegacyCast.Run(this, actions, targetId, contact, reactionValid);

    /// <summary>
    /// Create an instance and evaluate the current beat for it (DESIGN 7.4). Order: validate, counter bound,
    /// instance bound, then CastCount++ and evaluation. A refusal debits nothing and creates nothing.
    /// </summary>
    public GraphCastResult Spawn(SpellGraph? graph, string? targetId, Env env) => SpawnCore(graph, targetId, env, true);

    internal GraphCastResult SpawnCore(SpellGraph? graph, string? targetId, Env env, bool enforceInstanceBound)
    {
        var trace = new GraphTrace();
        var check = GraphValidator.Validate(graph);
        var rejected = new List<string>();
        var rejectedRows = new List<GraphRow>();
        if (!check.Ok && Scheduler == SchedulerProfile.Boundary1)
        {
            // D144: refuse only the isolated branch, run the eligible closure. An invalid envelope stays a whole refusal.
            var eligibility = GraphEligibilityRules.Analyze(graph);
            if (eligibility.Runnable is not null)
            {
                graph = eligibility.Runnable;
                check = new GraphValidation(GraphReason.None);
                foreach (var (node, reason) in eligibility.Rejected)
                {
                    rejected.Add(node);
                    rejectedRows.Add(new GraphRow(node, SpellAction.Unknown, CastStatus.GraphInvalid, reason));
                }
            }
        }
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
        foreach (var row in rejectedRows) trace.Add(row);
        var requests = new List<PlannedRequest>();
        GraphRuntime.Plan(inst, _beat, env, true, this, trace, requests);
        GraphRuntime.Apply(this, requests, _beat, env, trace);
        Finish(inst);
        return new GraphCastResult(true, CastStatus.Applied, GraphReason.None, inst.Id, trace, rejected);
    }

    /// <summary>
    /// The world reaches <paramref name="beat"/> (DESIGN 7.4): every active instance plans against the committed
    /// state, then all requests apply in order. A call that is refused changes nothing at all: the status on the returned
    /// trace says why. A beat that does not move forward is never replayed. In the boundary profile only the next boundary
    /// is accepted, so time never skips silently (D147).
    /// </summary>
    public GraphTrace Advance(int beat, Env env)
    {
        var trace = new GraphTrace();
        if (beat <= _beat) { trace.Status = AdvanceStatus.NotForward; return trace; }
        if (beat > MaxBeat) { trace.Status = AdvanceStatus.BeyondLimit; return trace; }
        if (Scheduler == SchedulerProfile.Boundary1 && beat != _beat + 1) { trace.Status = AdvanceStatus.NotConsecutive; return trace; }
        _beat = beat;
        var requests = new List<PlannedRequest>();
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
        if (targetId is null || !TryGetTarget(targetId, out var target))
            return new(action, CastStatus.NoTarget);
        if (!contact)
            return new(action, CastStatus.OutOfContact);
        // D145: a heat lands on one supported zone reachable by contact; an interior zone is not a heating target.
        if (action == SpellAction.Heat && !ThermalZones.IsAccessible(targetId))
            return new(action, CastStatus.ZoneNotAccessible);
        if (action == SpellAction.Push && (!target.Movable || !reactionValid))
            return new(action, CastStatus.InvalidMovementOrReaction);
        if (action == SpellAction.Heat &&
            target.Temperature + HeatEnergy / target.HeatCapacity > MaxTemperature)
            return new(action, CastStatus.ThermalLimit);

        var cost = action == SpellAction.Heat ? HeatCost : PushCost;
        if (!_mana.TryDebit(cost))
            return new(action, CastStatus.InsufficientMana);

        if (action == SpellAction.Heat)
        {
            var heated = new TargetState(target.Temperature + HeatEnergy / target.HeatCapacity, target.HeatCapacity, target.Movable);
            if (ThermalZones.IsZone(targetId)) _zones[targetId] = heated; else _targets[targetId] = heated;
            return new(action, CastStatus.Applied, cost, heatEnergy: HeatEnergy);
        }
        return new(action, CastStatus.Applied, cost, impulse: PushImpulse);
    }

    /// <summary>Lab-only debit for a validated synchronous world operation.</summary>
    public bool TrySpend(int amount)
    {
        return _mana.TryDebit(amount);
    }

    /// <summary>
    /// Version 1 while there is no runtime state (beat 0, no active or dormant instance), so old consumers and the
    /// parity suite see an unchanged shape; version 2 otherwise. Done instances are not saved [D76].
    /// </summary>
    public MagicSnapshot Snapshot()
    {
        var saved = new List<InstanceInfo>();
        foreach (var i in _instances) if (i.Status != InstanceStatus.Done) saved.Add(Info(i));
        if (_beat == 0 && saved.Count == 0 && _zones.Count == 0) return new MagicSnapshot(Version, Mana, CastCount, _targets);
        // A changed thermal zone is state a version 1 or 2 reader would silently drop, so it is version 3 only (DESIGN 3.6, 10.2).
        var v3 = _zones.Count > 0;
        foreach (var i in saved) if (UsesSnapshot3(i.Graph)) v3 = true;
        return new MagicSnapshot(v3 ? SnapshotVersion3 : SnapshotVersion, Mana, CastCount, _targets, _beat, _nextInstanceId, saved, _zones);
    }

    private static bool UsesSnapshot3(SpellGraph graph)
    {
        foreach (var n in graph.Nodes ?? (IReadOnlyList<GraphNode?>)Array.Empty<GraphNode?>())
        {
            if (n?.Kind is null) continue;
            NodeRegistry.SplitKind(n.Kind, out var name, out var version);
            if (NodeRegistry.NeedsSnapshot3(name, version)) return true;
        }
        return false;
    }

    /// <summary>Validate all fields before replacing any live state. No replay.</summary>
    public bool TryRestore(MagicSnapshot? snapshot)
    {
        if (!SnapshotRestorer.TryBuild(snapshot, out var restored)) return false;
        _targets = restored.Targets;
        _zones = restored.Zones;
        _mana.Restore(restored.Mana);
        CastCount = restored.CastCount;
        _instances.Clear();
        _instances.AddRange(restored.Instances);
        _beat = restored.Beat;
        _nextInstanceId = restored.NextInstanceId;
        return true;
    }
}
