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
    /// <summary>
    /// Version 4 is version 3 plus the committed state of the ledger-backed source (<see cref="MagicSnapshot.Source"/>). Written only by a
    /// model constructed with a ledger <see cref="SourceProfile"/>; a pool model neither writes nor reads it and refuses it unchanged.
    /// An older version restores into a ledger model by mapping onto a fresh ledger (SOURCE-SEAM).
    /// </summary>
    public const int SnapshotVersion4 = 4;
    /// <summary>
    /// Version 5 is version 3 (or, from a ledger-backed model, version 4) plus <see cref="MagicSnapshot.Bodies"/>: the bodies beyond the first
    /// three that differ from untouched (DESIGN 3.7). Written only when there is such a body, so everything else keeps its old version.
    /// </summary>
    public const int SnapshotVersion5 = 5;
    /// <summary>
    /// Version 6 is version 5 (with or without changed bodies, and with a source block from a ledger-backed model) plus
    /// <see cref="MagicSnapshot.Absorption"/>. Written once anything was absorbed or trained (DESIGN 3.8).
    /// </summary>
    public const int SnapshotVersion6 = 6;
    /// <summary>
    /// Version 7 is version 6 (with or without its absorption block) plus <see cref="MagicSnapshot.Growth"/>. Written once anything was
    /// learned (DESIGN 3.10).
    /// </summary>
    public const int SnapshotVersion7 = 7;
    /// <summary>The untrained store. The store this model has now is <see cref="Capacity"/>.</summary>
    public const int MaxMana = Tunables.MaxMana;
    public const int HeatCost = Tunables.HeatCost;
    public const int PushCost = Tunables.PushCost;
    public const int HeatEnergy = Tunables.HeatEnergy;
    public const int MaxTemperature = Tunables.MaxTemperature;
    public const float PushImpulse = Tunables.PushImpulse;
    public const int MaxCastCount = Tunables.MaxCastCount;

    /// <summary>Every body of the catalogue (DESIGN 3.7), untouched ones included.</summary>
    private Dictionary<string, TargetState> _targets = LabBodies.NewStates();
    /// <summary>Thermal zones a heat has changed (DESIGN 3.6). Empty for every model that never heated a zone; an untouched zone is its default.</summary>
    private Dictionary<string, TargetState> _zones = new(StringComparer.Ordinal);

    /// <summary>Things that lie about in the world and have an owner outside this model (<see cref="Belongings"/>). Spells act on them like on
    /// any body; a snapshot leaves them out, because their owner saves them.</summary>
    private readonly Dictionary<string, TargetState> _things = new(StringComparer.Ordinal);

    public MagicModel() : this(new ManaPool(MaxMana), SchedulerProfile.Boundary1) { }

    /// <summary>A model following the given scheduler profile (D141, D144, D147). The default constructor follows the approved boundary profile; the legacy profile is only ever asked for explicitly.</summary>
    public MagicModel(SchedulerProfile profile) : this(new ManaPool(MaxMana), profile) { }

    /// <summary>
    /// Opt in to a different source (#36, #47; docs/magic-graph/SOURCE-SEAM.md). <see cref="SourceProfile.Pool"/> is the default and
    /// every other constructor; a ledger profile puts MAO.SourceLedger behind the model: one reservation per boundary application,
    /// validation of shared state per request, then the commit of the accepted subset. Snapshots of such a model are version 4.
    /// </summary>
    public MagicModel(SchedulerProfile profile, SourceProfile source) : this(NewSource(source), profile) { Source = source; }

    private static IManaSource NewSource(SourceProfile source) => source switch
    {
        SourceProfile.Pool => new ManaPool(MaxMana),
        SourceProfile.LedgerUnbound => new LedgerManaSource(Tunables.LedgerRateUnbound, MaxMana),
        SourceProfile.LedgerPaced => new LedgerManaSource(Tunables.LedgerRatePaced, MaxMana),
        SourceProfile.LedgerNarrow => new LedgerManaSource(Tunables.LedgerRateNarrow, MaxMana),
        _ => throw new ArgumentOutOfRangeException(nameof(source))
    };

    private static int RateOf(SourceProfile source) => source switch
    {
        SourceProfile.LedgerUnbound => Tunables.LedgerRateUnbound,
        SourceProfile.LedgerPaced => Tunables.LedgerRatePaced,
        _ => Tunables.LedgerRateNarrow
    };

    /// <summary>The seam for a different mana source (the ledger, #36). The lab pool is the default.</summary>
    internal MagicModel(IManaSource mana, SchedulerProfile profile = SchedulerProfile.Boundary1)
    {
        _mana = mana ?? throw new ArgumentNullException(nameof(mana));
        Scheduler = profile;
    }
    private IManaSource _mana;

    /// <summary>The source behind the mana. Fixed at construction; not part of a snapshot (the snapshot carries the source's state, not its profile).</summary>
    public SourceProfile Source { get; }

    /// <summary>Energy that left a destroyed source and that the world must resolve (D143). Always 0 for the pool.</summary>
    public long SourceReleased => _mana.Released;

    /// <summary>The boundary rules this model follows. Fixed at construction; not part of a snapshot.</summary>
    public SchedulerProfile Scheduler { get; }
    public int Mana => _mana.Available;

    private Absorption _absorption = new();
    /// <summary>The most mana the store holds: <see cref="MaxMana"/> and what training (DESIGN 3.8) and the levels (3.10) added.</summary>
    public int Capacity => _absorption.Capacity;
    /// <summary>How deep the present concentration is, 0 to <see cref="Tunables.DeepCalm"/>.</summary>
    public int Calm => _absorption.Calm;
    /// <summary>Grains of the next mana that are already in.</summary>
    public int Remainder => _absorption.Remainder;

    /// <summary>
    /// One tick of the world's mana reaching the body (DESIGN 3.8). Not tied to the beat of running spells and never a refund: what is
    /// taken in comes from the named place. An unknown place counts as open ground. <paramref name="reach"/> is how much of the place
    /// is felt here, in percent.
    /// </summary>
    public AbsorbResult Absorb(string? place, int reach, Posture posture, bool steadyBreath = false)
    {
        ManaPlaces.TryGet(place, out var row);
        return _absorption.Tick(_mana, row, reach, posture, steadyBreath);
    }

    private Growth _growth = new();
    /// <summary>The character's level, from 1 on without an end (DESIGN 3.10). It opens and locks nothing.</summary>
    public int Level => _growth.Level;
    public long Experience => _growth.Experience;
    /// <summary>Experience since this level began, of <see cref="LevelCost"/>.</summary>
    public long LevelProgress => Experience - Growth.TotalFor(Level);
    /// <summary>Experience from this level to the next.</summary>
    public long LevelCost => Growth.CostOf(Level);
    /// <summary>What the levels, and what training, added to the store.</summary>
    public int LevelGain => _growth.Store;
    public int TrainingGain => _absorption.CapacityGain;
    public IReadOnlyDictionary<string, Deed> Deeds => _growth.Deeds;

    /// <summary>
    /// The character did something it can learn from (DESIGN 3.10): a kind of <see cref="DeedKinds"/> with a subject, a moment and a land the
    /// caller names. A larger store is not a fuller one: a level gives no mana. Never called for something that was refused.
    /// </summary>
    public LearnResult Learn(string? kind, string? subject, long when = 0, string? where = null)
    {
        var result = _growth.Learn(kind, subject, when, where);
        _absorption.LevelGain = _growth.Store;
        return result;
    }

    /// <summary>Grains one tick would bring to a store with room for them: how strongly a place is felt. Changes nothing.</summary>
    public static int Flow(string? place, int reach, Posture posture)
    {
        ManaPlaces.TryGet(place, out var row);
        var (open, extra) = Absorption.Flow(row, reach, posture);
        return open + extra;
    }

    public int CastCount { get; private set; }

    public bool TryGetTarget(string id, out TargetState state)
    {
        if (_targets.TryGetValue(id, out state) || _things.TryGetValue(id, out state)) return true;
        return _zones.TryGetValue(id, out state) || ThermalZones.TryDefault(id, out state);
    }

    private Dictionary<string, TargetState> StoreFor(string id) => ThermalZones.IsZone(id) ? _zones : _things.ContainsKey(id) ? _things : _targets;

    /// <summary>A thing lies in the world from now on, or has changed there. False for an id the lab itself uses.</summary>
    internal bool PlaceThing(string id, TargetState state)
    {
        if (_targets.ContainsKey(id) || ThermalZones.IsZone(id)) return false;
        _things[id] = state;
        return true;
    }

    /// <summary>The thing is no longer in the world. A spell that still runs for it finds no target, like for any other missing one.</summary>
    internal bool RemoveThing(string id) => _things.Remove(id);

    /// <summary>
    /// Mana that came out of a thing goes into the store: all of it or none, so that nothing is lost without the player's knowledge.
    /// A store that would be exactly full must not already hold a part of the next mana.
    /// </summary>
    internal bool TryTakeIn(int amount)
    {
        var after = _mana.Available + amount;
        if (amount <= 0 || !_mana.Alive || after > Capacity || (after == Capacity && Remainder != 0)) return false;
        _mana.Credit(amount);
        return true;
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

        List<string>? consumers = null;
        if (_mana.Batched)
        {
            // Engineering bounds of the ledger (no disconnection, a bounded window count per beat): refuse whole, before anything changes.
            consumers = LedgerManaSource.ConsumersOf(_nextInstanceId, graph!);
            if (consumers.Count > 0 && (!_mana.CanRegister(consumers.Count) || !_mana.CanReserve(_beat)))
            {
                trace.Add(new GraphRow(null, SpellAction.Unknown, CastStatus.SourceLimit));
                return new GraphCastResult(false, CastStatus.SourceLimit, GraphReason.None, 0, trace);
            }
        }

        CastCount++;
        var inst = new GraphInstance(_nextInstanceId++, graph!, targetId)
        {
            Compiled = CompiledGraph.Build(graph!),
            Status = InstanceStatus.Active
        };
        _instances.Add(inst);
        if (consumers is { Count: > 0 }) _mana.Register(consumers);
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

    /// <summary>The checks of DESIGN 8.2 that need only the opening state of one request, in their fixed order; null when it may go on to the source.</summary>
    private BranchResult? Precheck(SpellAction action, string? targetId, bool contact, bool reactionValid)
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
            return new BranchResult(action, CastStatus.InvalidMovementOrReaction);
        if (action == SpellAction.Heat &&
            target.Temperature + HeatEnergy / target.HeatCapacity > MaxTemperature)
            return new BranchResult(action, CastStatus.ThermalLimit);
        return null;
    }

    private BranchResult Apply(SpellAction action, string? targetId, bool contact, bool reactionValid)
    {
        if (Precheck(action, targetId, contact, reactionValid) is { } refused) return refused;
        TryGetTarget(targetId!, out var target);

        var cost = action == SpellAction.Heat ? HeatCost : PushCost;
        if (!_mana.TryDebit(cost, _beat))
            return new(action, CastStatus.InsufficientMana);

        if (action == SpellAction.Heat)
        {
            var heated = new TargetState(target.Temperature + HeatEnergy / target.HeatCapacity, target.HeatCapacity, target.Movable);
            StoreFor(targetId!)[targetId!] = heated;
            return new(action, CastStatus.Applied, cost, heatEnergy: HeatEnergy);
        }
        return new(action, CastStatus.Applied, cost, impulse: PushImpulse);
    }

    bool IGraphWorld.BatchedSource => _mana.Batched;

    /// <summary>
    /// One application of a ledger-backed source (D143): requests that are invalid by themselves at the opening state never claim energy;
    /// the rest are reserved together, served in the ledger's visible allocation order, and checked against the target's remaining
    /// capacity in that order, each against the opening reserve less what earlier accepted ones took, not against a temperature that was
    /// already changed. A request that fails there is refused whole; what it reserved is not given to anyone else. Effects are then
    /// applied together and exactly the accepted subset is committed. Returns one entry per action: the results by application order,
    /// where requests that took part in the allocation fill the slots they occupied in declaration order.
    /// </summary>
    IReadOnlyList<(int Index, BranchResult Result)> IGraphWorld.ApplyBatch(int beat, IReadOnlyList<BatchAction> actions, Env env)
    {
        var n = actions.Count;
        var results = new BranchResult[n];
        var claimed = new List<int>();
        var claims = new List<SourceClaim>();
        for (var i = 0; i < n; i++)
        {
            var a = actions[i];
            if (Precheck(a.Action, a.TargetId, env.Contact, env.ReactionValid) is { } refused) { results[i] = refused; continue; }
            claimed.Add(i);
            claims.Add(new SourceClaim(a.Consumer, a.Action == SpellAction.Heat ? HeatCost : PushCost));
        }

        var lost = env.Loss == SourceLoss.BeforeApply;
        SourceBatch? batch = null;
        if (_mana.Alive && (claims.Count > 0 || env.Loss != SourceLoss.None))
            batch = _mana.Reserve(beat, lost ? Array.Empty<SourceClaim>() : claims);

        // Allocation order of the claimed requests (declaration order when the source decided nothing).
        var order = new List<int>(claimed.Count);
        var status = new Dictionary<int, GrantStatus>();
        if (batch != null && !lost)
        {
            var byConsumer = new Dictionary<string, int>(StringComparer.Ordinal);
            foreach (var i in claimed) byConsumer[actions[i].Consumer] = i;
            foreach (var g in batch.Grants)
                if (byConsumer.TryGetValue(g.Consumer, out var idx) && !status.ContainsKey(idx)) { order.Add(idx); status[idx] = g.Status; }
        }
        foreach (var i in claimed) if (!status.ContainsKey(i)) { order.Add(i); status[i] = GrantStatus.SourceLost; }

        var accepted = new List<string>();
        var added = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var idx in order)
        {
            var a = actions[idx];
            var cost = a.Action == SpellAction.Heat ? HeatCost : PushCost;
            switch (status[idx])
            {
                case GrantStatus.NoEnergy: results[idx] = new BranchResult(a.Action, CastStatus.InsufficientMana); continue;
                case GrantStatus.RateLimited: results[idx] = new BranchResult(a.Action, CastStatus.SourceRateLimited); continue;
                case GrantStatus.SourceLost: results[idx] = new BranchResult(a.Action, CastStatus.SourceLost); continue;
            }
            if (a.Action == SpellAction.Heat)
            {
                TryGetTarget(a.TargetId!, out var t);
                var delta = HeatEnergy / t.HeatCapacity;
                added.TryGetValue(a.TargetId!, out var taken);
                if (t.Temperature + taken + delta > MaxTemperature) { results[idx] = new BranchResult(a.Action, CastStatus.ThermalLimit); continue; }
                added[a.TargetId!] = taken + delta;
                results[idx] = new BranchResult(a.Action, CastStatus.Applied, cost, heatEnergy: HeatEnergy);
            }
            else results[idx] = new BranchResult(a.Action, CastStatus.Applied, cost, impulse: PushImpulse);
            accepted.Add(a.Consumer);
        }
        foreach (var pair in added)
        {
            TryGetTarget(pair.Key, out var t);
            var heated = new TargetState(t.Temperature + pair.Value, t.HeatCapacity, t.Movable);
            StoreFor(pair.Key)[pair.Key] = heated;
        }
        if (batch != null) _mana.Commit(batch, accepted, env.Loss);

        var isClaimed = new bool[n];
        foreach (var i in claimed) isClaimed[i] = true;
        var list = new List<(int, BranchResult)>(n);
        var k = 0;
        for (var p = 0; p < n; p++)
        {
            var idx = isClaimed[p] ? order[k++] : p;
            list.Add((idx, results[idx]));
        }
        return list;
    }

    /// <summary>Lab-only debit for a validated synchronous world operation.</summary>
    public bool TrySpend(int amount)
    {
        return _mana.TryDebit(amount, _beat);
    }

    /// <summary>
    /// Version 1 while there is no runtime state (beat 0, no active or dormant instance), so old consumers and the
    /// parity suite see an unchanged shape; version 2 otherwise. Done instances are not saved [D76].
    /// </summary>
    public MagicSnapshot Snapshot()
    {
        var saved = new List<InstanceInfo>();
        foreach (var i in _instances) if (i.Status != InstanceStatus.Done) saved.Add(Info(i));
        var first = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        var bodies = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var body in LabBodies.All)
        {
            var state = _targets[body.Id];
            if (body.InEverySnapshot) first.Add(body.Id, state);
            else if (state.Temperature != Tunables.InitialTemperature) bodies.Add(body.Id, state);
        }
        if (_growth.Describe() is { } grown)
            return new MagicSnapshot(SnapshotVersion7, Mana, CastCount, first, _beat, _nextInstanceId, saved, _zones, _mana.Batched ? _mana.Describe() : null, bodies, _absorption.Describe(), grown);
        if (_absorption.Describe() is { } absorbed)
            return new MagicSnapshot(SnapshotVersion6, Mana, CastCount, first, _beat, _nextInstanceId, saved, _zones, _mana.Batched ? _mana.Describe() : null, bodies, absorbed);
        // A changed body beyond the first three is state every older reader would drop or refuse, so it is version 5 only (DESIGN 3.7).
        if (bodies.Count > 0)
            return new MagicSnapshot(SnapshotVersion5, Mana, CastCount, first, _beat, _nextInstanceId, saved, _zones, _mana.Batched ? _mana.Describe() : null, bodies);
        // A ledger-backed model always saves its source state: the cursor and the connections cannot be rebuilt from the instances alone.
        if (_mana.Batched) return new MagicSnapshot(SnapshotVersion4, Mana, CastCount, first, _beat, _nextInstanceId, saved, _zones, _mana.Describe());
        if (_beat == 0 && saved.Count == 0 && _zones.Count == 0) return new MagicSnapshot(Version, Mana, CastCount, first);
        // A changed thermal zone is state a version 1 or 2 reader would silently drop, so it is version 3 only (DESIGN 3.6, 10.2).
        var v3 = _zones.Count > 0;
        foreach (var i in saved) if (UsesSnapshot3(i.Graph)) v3 = true;
        return new MagicSnapshot(v3 ? SnapshotVersion3 : SnapshotVersion, Mana, CastCount, first, _beat, _nextInstanceId, saved, _zones);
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
        if (!SnapshotRestorer.TryBuild(snapshot, _mana.Batched ? RateOf(Source) : null, out var restored)) return false;
        _targets = restored.Targets;
        _zones = restored.Zones;
        if (restored.Ledger is { } ledger) _mana = ledger; else _mana.Restore(restored.Mana);
        _absorption = restored.Absorption;
        _growth = restored.Growth;
        CastCount = restored.CastCount;
        _instances.Clear();
        _instances.AddRange(restored.Instances);
        _beat = restored.Beat;
        _nextInstanceId = restored.NextInstanceId;
        return true;
    }
}
