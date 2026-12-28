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
    MemoryConflict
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
    /// <summary>Version 2 only: the logical beat. 0 for version 1.</summary>
    public int Beat { get; }
    /// <summary>Version 2 only: next instance id. 1 for version 1.</summary>
    public int NextInstanceId { get; }
    /// <summary>Version 2 only: saved (active or dormant) instances; null for version 1. Done instances are never saved.</summary>
    public IReadOnlyList<InstanceInfo>? Instances { get; }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets)
        : this(version, mana, castCount, targets, 0, 1, null)
    {
    }

    public MagicSnapshot(int version, int mana, int castCount, IReadOnlyDictionary<string, TargetState> targets,
        int beat, int nextInstanceId, IEnumerable<InstanceInfo>? instances)
    {
        if (targets is null) throw new ArgumentNullException(nameof(targets));
        Version = version;
        Mana = mana;
        CastCount = castCount;
        var copy = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var pair in targets) copy.Add(pair.Key, pair.Value);
        Targets = new ReadOnlyDictionary<string, TargetState>(copy);
        Beat = beat;
        NextInstanceId = nextInstanceId;
        Instances = instances is null ? null : new List<InstanceInfo>(instances).AsReadOnly();
    }
}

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

    private static InstanceInfo Info(GraphInstance i) => new(i.Id, i.Status, i.Reason, i.TargetId, i.Graph, i.Pending, i.Cells);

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

    /// <summary>
    /// Version 1 while there is no runtime state (beat 0, no active or dormant instance), so old consumers and the
    /// parity suite see an unchanged shape; version 2 otherwise. Done instances are not saved [D76].
    /// </summary>
    public MagicSnapshot Snapshot()
    {
        var saved = new List<InstanceInfo>();
        foreach (var i in _instances) if (i.Status != InstanceStatus.Done) saved.Add(Info(i));
        if (_beat == 0 && saved.Count == 0) return new MagicSnapshot(Version, Mana, CastCount, _targets);
        var v3 = false;
        foreach (var i in saved) if (UsesSnapshot3(i.Graph)) v3 = true;
        return new MagicSnapshot(v3 ? SnapshotVersion3 : SnapshotVersion, Mana, CastCount, _targets, _beat, _nextInstanceId, saved);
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
        if (snapshot is null || (snapshot.Version != Version && snapshot.Version != SnapshotVersion && snapshot.Version != SnapshotVersion3) ||
            snapshot.Mana < 0 || snapshot.Mana > MaxMana || snapshot.CastCount < 0 || snapshot.CastCount > MaxCastCount)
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
        var beat = 0;
        var nextId = 1;
        var instances = new List<GraphInstance>();
        if (snapshot.Version == SnapshotVersion || snapshot.Version == SnapshotVersion3)
        {
            if (!TryRestoreInstances(snapshot, out instances)) return false;
            beat = snapshot.Beat;
            nextId = snapshot.NextInstanceId;
        }
        else if (snapshot.Beat != 0 || (snapshot.Instances != null && snapshot.Instances.Count > 0))
            return false; // a version 1 snapshot carries no runtime state [PT-8]

        _targets = candidate;
        Mana = snapshot.Mana;
        CastCount = snapshot.CastCount;
        _instances.Clear();
        _instances.AddRange(instances);
        _beat = beat;
        _nextInstanceId = nextId;
        return true;
    }

    /// <summary>
    /// Version 2 runtime state (DESIGN 10.2). Builds the instances without touching the model; any inconsistency
    /// refuses the whole snapshot. An instance whose graph uses a node the build cannot run becomes dormant (OPEN-6).
    /// </summary>
    private static bool TryRestoreInstances(MagicSnapshot snapshot, out List<GraphInstance> result)
    {
        result = new List<GraphInstance>();
        if (snapshot.Beat < 0 || snapshot.Beat > MaxBeat || snapshot.NextInstanceId < 1) return false;
        var saved = snapshot.Instances;
        // Version 2 always carries its instance list (possibly empty); a bare "version 2" is not a snapshot of this build.
        if (saved is null) return false;
        if (saved.Count > GraphLimits.MaxActiveInstances + GraphLimits.MaxRetainedDone) return false;
        var ids = new HashSet<int>();
        var active = 0;
        foreach (var s in saved)
        {
            if (s is null || s.Id < 1 || s.Id >= snapshot.NextInstanceId || !ids.Add(s.Id) || s.Graph is null) return false;
            var inst = new GraphInstance(s.Id, s.Graph, s.TargetId);
            // Cells exist only from version 3 on; every cell must be a well-formed observation taken no later than the snapshot.
            if (s.Cells.Count > 0 && snapshot.Version < SnapshotVersion3) return false;
            if (s.Cells.Count > GraphLimits.MaxCells) return false;
            foreach (var cell in s.Cells)
            {
                if (cell.Value is null || !GraphValidator.IsValidId(cell.Key) || !GraphRuntime.CellShapeValid(cell.Value) ||
                    cell.Value.Beat < 0 || cell.Value.Beat > snapshot.Beat || !inst.Cells.TryAdd(cell.Key, cell.Value))
                    return false;
            }
            // Every retained graph, runnable or not, is bounded like a live one (a dormant graph is saved again and again).
            if (s.Status != InstanceStatus.Dormant && s.Status != InstanceStatus.Active) return false; // done instances are never saved
            if (!GraphValidator.IsWellFormed(s.Graph) || GraphValidator.CheckContent(s.Graph).Reason != GraphReason.None) return false;
            if (s.Status == InstanceStatus.Dormant)
            {
                if (!GraphRuntime.CausesDormant(s.DormantReason)) return false;
                // The graph is judged again: it must still be unrunnable for a dormant cause (the build's own verdict replaces the
                // stored reason), or valid, when a newer build can run what an older one could not; it stays dormant either way (OPEN-6).
                // Any other failure means the save lies about its reason or is corrupt.
                var verdict = GraphValidator.Validate(s.Graph);
                if (!verdict.Ok && !GraphRuntime.CausesDormant(verdict.Reason)) return false;
                if (!PendingShapeValid(s.Pending, snapshot.Version)) return false;
                inst.Status = InstanceStatus.Dormant;
                inst.Reason = verdict.Ok ? s.DormantReason : verdict.Reason;
                inst.Pending.AddRange(s.Pending); // kept verbatim and inert: a build that can run the graph finds its work (OPEN-6, OPEN-8)
            }
            else if (s.Status == InstanceStatus.Active)
            {
                var check = GraphValidator.Validate(s.Graph);
                if (!check.Ok)
                {
                    // Not a corrupt save but a build that cannot run it: keep it, produce nothing, guess nothing.
                    if (!GraphRuntime.CausesDormant(check.Reason)) return false;
                    if (!PendingShapeValid(s.Pending, snapshot.Version)) return false;
                    inst.Status = InstanceStatus.Dormant;
                    inst.Reason = check.Reason;
                    inst.Pending.AddRange(s.Pending);
                }
                else
                {
                    inst.Compiled = CompiledGraph.Build(s.Graph);
                    if (s.Pending.Count == 0 || !PendingValid(inst.Compiled, s.Pending, snapshot.Beat, snapshot.Version)) return false;
                    foreach (var cell in inst.Cells) if (!GraphUsesCell(inst.Compiled, cell.Key)) return false;
                    inst.Pending.AddRange(s.Pending);
                    inst.Status = InstanceStatus.Active;
                    if (++active > GraphLimits.MaxActiveInstances) return false;
                }
            }
            else return false; // done instances are never saved
            result.Add(inst);
        }
        result.Sort((a, b) => a.Id.CompareTo(b.Id));
        return true;
    }

    /// <summary>
    /// Shape-only check of the deliveries a dormant instance keeps (the graph cannot be compiled, so ports cannot be
    /// checked): bounded count, well-formed "node.port", due within the beat bound, left at least -1 and only from version 3.
    /// Due may be at or before the snapshot beat: a dormant instance does not advance, so the beat moves on without it.
    /// </summary>
    private static bool PendingShapeValid(IReadOnlyList<Delivery> pending, int version)
    {
        if (pending.Count > GraphLimits.MaxPendingPerInstance) return false;
        foreach (var d in pending)
        {
            if (d is null || d.To is null || d.Due < 0 || d.Due > MaxBeat + GraphLimits.MaxWaitBeats || d.Left < -1) return false;
            if (d.Left >= 0 && version < SnapshotVersion3) return false;
            var dot = d.To.IndexOf('.');
            if (dot <= 0 || dot == d.To.Length - 1 || dot > GraphLimits.MaxIdLength || d.To.Length - dot - 1 > GraphLimits.MaxIdLength) return false;
        }
        return true;
    }

    /// <summary>Every pending delivery must name a flow input of the graph and lie in the future of the snapshot beat.</summary>
    private static bool GraphUsesCell(CompiledGraph c, string cell)
    {
        for (var i = 0; i < c.Nodes.Length; i++)
            if ((c.Names[i] == "recall" || (c.Names[i] == "remember" && c.Versions[i] == 2)) &&
                (string?)c.Nodes[i].Params["cell"] == cell) return true;
        return false;
    }

    /// <summary>
    /// Version 2 keeps its original rule (one delivery per input, no ticks). Version 3 allows several deliveries to one
    /// input at different times and repeat ticks, which must sit on a wait@2 "in" with a count that wait can still have.
    /// </summary>
    private static bool PendingValid(CompiledGraph c, IReadOnlyList<Delivery> pending, int beat, int version)
    {
        var seen = new HashSet<string>(StringComparer.Ordinal);
        if (version >= SnapshotVersion3 && pending.Count > GraphLimits.MaxPendingPerInstance) return false;
        foreach (var d in pending)
        {
            if (d is null || d.To is null || d.Due <= beat || d.Due > MaxBeat + GraphLimits.MaxWaitBeats ||
                d.Left < -1 || !seen.Add(version >= SnapshotVersion3 ? d.To + "|" + d.Due + "|" + d.Left : d.To))
                return false;
            if (d.Left >= 0 && version < SnapshotVersion3) return false;
            var dot = d.To.IndexOf('.');
            if (dot <= 0 || dot == d.To.Length - 1 || !c.Index.TryGetValue(d.To.Substring(0, dot), out var node)) return false;
            NodeRegistry.TryGet(c.Names[node], out var info);
            var port = GraphValidator.FindPort(info.PortsOf(c.Nodes[node]), d.To.Substring(dot + 1));
            if (port is null || !port.IsInput || port.Type != PortType.Flow) return false;
            if (d.Left >= 0)
            {
                if (c.Names[node] != "wait" || c.Versions[node] != 2 || port.Name != "in") return false;
                NodeRegistry.TryInt(c.Nodes[node].Params["repeat"], out var repeat);
                if (d.Left > repeat - 1) return false;
            }
        }
        return true;
    }
}
