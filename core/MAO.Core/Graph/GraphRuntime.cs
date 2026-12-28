using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>What the runtime needs from the model: world facts and the single place where actions are checked and committed.</summary>
internal interface IGraphWorld
{
    bool TryGetTarget(string id, out TargetState state);
    /// <summary>The boundary rules in force (D141).</summary>
    SchedulerProfile Profile { get; }
    /// <summary>DESIGN 8.2: checks in fixed order, then commit. The only writer of mana and target state.</summary>
    BranchResult ApplyAction(SpellAction action, string? targetId, bool contact, bool reactionValid);
    /// <summary>True when a ledger-backed source stands behind the mana: the actions of one application are then reserved together (D143).</summary>
    bool BatchedSource { get; }
    /// <summary>
    /// One application against a batched source. Returns one entry per action, in application order; entry k belongs to the k-th action slot
    /// and names the action that took it (the source's allocation order decides who sits where; the others keep their slot).
    /// </summary>
    IReadOnlyList<(int Index, BranchResult Result)> ApplyBatch(int beat, IReadOnlyList<BatchAction> actions, Env env);
}

/// <summary>One heat or push request of an application: what it does, to what, and the consumer id the source knows it by.</summary>
internal readonly struct BatchAction
{
    public readonly SpellAction Action;
    public readonly string? TargetId;
    public readonly string Consumer;
    public BatchAction(SpellAction action, string? targetId, string consumer) { Action = action; TargetId = targetId; Consumer = consumer; }
}

internal sealed class GraphInstance
{
    public int Id;
    public SpellGraph Graph;
    public CompiledGraph? Compiled;
    public string? TargetId;
    public InstanceStatus Status;
    public GraphReason Reason = GraphReason.None;
    public List<Delivery> Pending = new();
    /// <summary>OPEN-7: committed memory cells of this instance. Never shared between instances [SA05].</summary>
    public Dictionary<string, CellValue> Cells = new(StringComparer.Ordinal);

    public GraphInstance(int id, SpellGraph graph, string? targetId)
    {
        Id = id; Graph = graph; TargetId = targetId;
    }
}

internal readonly struct PlannedRequest
{
    public readonly GraphInstance Instance;
    public readonly int Node;
    /// <summary>Remember only: the observation read in the plan phase, written in the apply phase.</summary>
    public readonly CellValue? Value;
    public PlannedRequest(GraphInstance instance, int node, CellValue? value = null) { Instance = instance; Node = node; Value = value; }
}

/// <summary>
/// Pure beat evaluation of DESIGN 7.3: plan (read phase, committed state S_n), then apply (write phase).
/// </summary>
internal static class GraphRuntime
{
    private readonly struct Obs
    {
        public readonly bool Absent;
        public readonly string Band;
        public readonly int Lo, Hi;
        /// <summary>Beat the observation was taken (a recalled value keeps its original time).</summary>
        public readonly int At;
        /// <summary>Typed observation details (read@2, recall@2); null for a legacy observation.</summary>
        public readonly ObservationMeta? Meta;
        public Obs(bool absent, string band, int lo, int hi, int at = 0, ObservationMeta? meta = null)
        { Absent = absent; Band = band; Lo = lo; Hi = hi; At = at; Meta = meta; }
    }

    /// <summary>OPEN-1: fixed three-band table [PT-3]. A band edge never moves without a version bump of read.</summary>
    private static Obs Band(int temperature, int at)
    {
        if (temperature < Tunables.BandWarmFrom) return new(false, "cold", 0, Tunables.BandWarmFrom - 1, at);
        if (temperature < Tunables.BandHotFrom) return new(false, "warm", Tunables.BandWarmFrom, Tunables.BandHotFrom - 1, at);
        return new(false, "hot", Tunables.BandHotFrom, Tunables.MaxTemperature, at);
    }

    /// <summary>The band table is the only source of valid (band, lo, hi) triples; a snapshot cell must match one of them.</summary>
    internal static bool CellShapeValid(CellValue c)
    {
        if (!MetaShapeValid(c)) return false;
        if (c.Absent) return c.Band == "absent" && c.Lo == 0 && c.Hi == 0;
        return c.Band switch
        {
            "cold" => c.Lo == 0 && c.Hi == Tunables.BandWarmFrom - 1,
            "warm" => c.Lo == Tunables.BandWarmFrom && c.Hi == Tunables.BandHotFrom - 1,
            "hot" => c.Lo == Tunables.BandHotFrom && c.Hi == Tunables.MaxTemperature,
            _ => false
        };
    }

    /// <summary>Typed observation details of a snapshot cell (DESIGN 3.6): a legacy cell has none; a typed one is bounded and consistent (unknown if and only if it has a reason).</summary>
    private static bool MetaShapeValid(CellValue c)
    {
        var m = c.Meta;
        if (m is null) return true;
        if (m.Method != ThermalZones.TouchMethod && m.Method != UnspecifiedMethod) return false;
        if (m.Region is not null && !GraphValidator.IsValidId(m.Region)) return false;
        if (m.ValidFor < 1 || m.ValidFor > Tunables.MaxBeat || !Enum.IsDefined(typeof(ObservationReason), m.Reason)) return false;
        return c.Absent == (m.Reason != ObservationReason.None);
    }

    /// <summary>Method name of a typed recall of a cell that a legacy read wrote: it states no method, so none is invented.</summary>
    internal const string UnspecifiedMethod = "unspecified";

    /// <summary>
    /// OPEN-6 (G06): which refusals of a SAVED instance mean "this build cannot run it" (the instance goes dormant)
    /// rather than "the save is corrupt" (the whole snapshot is refused). Temporary choice (a); D77 forbids auto-upgrade.
    /// </summary>
    internal static bool CausesDormant(GraphReason reason) =>
        reason == GraphReason.UnknownSchema || reason == GraphReason.UnknownNodeKind ||
        reason == GraphReason.UnknownNodeVersion || reason == GraphReason.ReservedNodeKind;

    /// <summary>
    /// OPEN-3: order of requests inside one beat. Temporary choice (a): (instance id, node declaration index),
    /// each checked against the state left by the previously accepted request. Isolated so (b)/(c) can replace it.
    /// </summary>
    internal static void OrderRequests(List<PlannedRequest> requests)
    {
        // (instance id, node index) is unique today (a node is active once per beat per instance), but nothing enforces it, and
        // List.Sort is not stable: ties keep their arrival order so the beat is deterministic whatever happens (OPEN-3).
        var keyed = new (PlannedRequest PlannedRequest, int Arrival)[requests.Count];
        for (var i = 0; i < keyed.Length; i++) keyed[i] = (requests[i], i);
        Array.Sort(keyed, (a, b) =>
        {
            var c = a.PlannedRequest.Instance.Id.CompareTo(b.PlannedRequest.Instance.Id);
            if (c == 0) c = a.PlannedRequest.Node.CompareTo(b.PlannedRequest.Node);
            return c != 0 ? c : a.Arrival.CompareTo(b.Arrival);
        });
        for (var i = 0; i < keyed.Length; i++) requests[i] = keyed[i].PlannedRequest;
    }

    /// <summary>Read phase for one instance at <paramref name="beat"/>. Mutates only the instance's pending list.</summary>
    public static void Plan(GraphInstance inst, int beat, Env env, bool fireStart, IGraphWorld world,
        GraphTrace trace, List<PlannedRequest> requests)
    {
        var c = inst.Compiled!;
        var active = new bool[c.Nodes.Length];
        // Repeat ticks due now, per wait@2 node (OPEN-5). Several chains can tick the same node in one beat.
        var ticks = new List<int>[c.Nodes.Length];
        if (fireStart) active[c.Start] = true;
        for (var i = inst.Pending.Count - 1; i >= 0; i--)
        {
            var d = inst.Pending[i];
            if (d.Due > beat) continue;
            var node = c.Index[CompiledGraph.Split(d.To).Node];
            if (d.Left >= 0) (ticks[node] ??= new List<int>()).Add(d.Left);
            else active[node] = true;
            inst.Pending.RemoveAt(i);
        }
        var obsCache = new Dictionary<int, Obs>();

        void Fire(int node, string port, int at)
        {
            foreach (var (target, to) in c.Targets(node, port))
            {
                if (at == beat) active[target] = true;
                else inst.Pending.Add(new Delivery(to, at));
            }
        }

        foreach (var i in c.Topo)
        {
            if (!active[i] && ticks[i] is null) continue;
            switch (c.Names[i])
            {
                case "start":
                    Fire(i, "out", beat);
                    break;
                case "when":
                {
                    var cond = PullCondition(inst, c, i, "cond", env, world, trace, obsCache, beat);
                    trace.Add(new GraphDecision(c.Nodes[i].Id!, cond));
                    // D141: what a NEW sensing decided at boundary n is requested for n+1 at the earliest. The request waits as a
                    // pending delivery; nothing is reserved meanwhile (D83) and nothing is measured again, only the action's own
                    // source, contact and path are checked at the target boundary.
                    var at = world.Profile == SchedulerProfile.Boundary1 && SensesNow(c, i) ? beat + 1 : beat;
                    Fire(i, cond == GraphCondition.Yes ? "yes" : cond == GraphCondition.No ? "no" : "unknown", at);
                    break;
                }
                case "wait":
                {
                    NodeRegistry.TryInt(c.Nodes[i].Params["beats"], out var beats);
                    if (c.Versions[i] == 1) { Fire(i, "out", beat + (int)beats); break; }
                    // wait@2: a fresh activation starts a chain whose first tick is `beats` away; each due tick
                    // fires `out` in this beat and, while repeats remain, schedules the next one. Never the same beat.
                    NodeRegistry.TryInt(c.Nodes[i].Params["repeat"], out var repeat);
                    var self = c.Nodes[i].Id + ".in";
                    if (active[i]) inst.Pending.Add(new Delivery(self, beat + (int)beats, (int)repeat - 1));
                    if (ticks[i] != null)
                    {
                        ticks[i]!.Sort();
                        Fire(i, "out", beat);
                        foreach (var left in ticks[i]!)
                            if (left > 0) inst.Pending.Add(new Delivery(self, beat + (int)beats, left - 1));
                    }
                    break;
                }
                case "heat":
                case "push":
                    requests.Add(new PlannedRequest(inst, i));
                    break;
                case "remember":
                {
                    // Read phase: the value is measured against the committed state S_n; the write lands in Apply.
                    var obs = PullObsAny(inst, c, c.Source[(i, "value")].Node, env, world, trace, obsCache, beat);
                    requests.Add(new PlannedRequest(inst, i, new CellValue(obs.Absent, obs.Band, obs.Lo, obs.Hi, obs.At, obs.Meta)));
                    break;
                }
            }
        }
    }

    /// <summary>Write phase: process requests in order; an applied action schedules its done edge at beat+1 [D49].</summary>
    public static void Apply(IGraphWorld world, List<PlannedRequest> requests, int beat, Env env, GraphTrace trace)
    {
        OrderRequests(requests);
        // OPEN-7 / SA-T10: two writers to one cell of one instance in one beat are both refused; no "last one wins".
        var writers = new Dictionary<(int, string), int>();
        foreach (var r in requests)
            if (r.Value != null)
            {
                var key = (r.Instance.Id, CellOf(r.Instance.Compiled!, r.Node));
                writers[key] = writers.TryGetValue(key, out var n) ? n + 1 : 1;
            }
        // A batched source reserves all actions of this application together; the results are then handed out slot by slot below.
        var batchedActions = new List<PlannedRequest>();
        IReadOnlyList<(int Index, BranchResult Result)>? batched = null;
        if (world.BatchedSource)
        {
            var actions = new List<BatchAction>();
            foreach (var r in requests)
            {
                if (r.Value != null) continue;
                var c = r.Instance.Compiled!;
                batchedActions.Add(r);
                actions.Add(new BatchAction(c.Names[r.Node] == "heat" ? SpellAction.Heat : SpellAction.Push,
                    PullTarget(r.Instance, c, r.Node, "target"), LedgerManaSource.ConsumerId(r.Instance.Id, c.Nodes[r.Node].Id!)));
            }
            batched = world.ApplyBatch(beat, actions, env);
        }
        var slot = 0;
        foreach (var slotted in requests)
        {
            var r = slotted;
            if (batched != null && r.Value == null) r = batchedActions[batched[slot].Index];
            var c = r.Instance.Compiled!;
            if (r.Value != null)
            {
                var cell = CellOf(c, r.Node);
                if (writers[(r.Instance.Id, cell)] > 1)
                {
                    trace.Add(new GraphRow(c.Nodes[r.Node].Id, SpellAction.Remember, CastStatus.MemoryConflict));
                    continue;
                }
                // Commit: visible to reads from the next plan phase on, never to this beat's reads (SA-T09).
                r.Instance.Cells[cell] = r.Value;
                trace.Add(new GraphRow(c.Nodes[r.Node].Id, SpellAction.Remember, CastStatus.Applied));
                foreach (var (_, to) in c.Targets(r.Node, "done"))
                    r.Instance.Pending.Add(new Delivery(to, beat + 1));
                continue;
            }
            var action = c.Names[r.Node] == "heat" ? SpellAction.Heat : SpellAction.Push;
            var target = PullTarget(r.Instance, c, r.Node, "target");
            // anchor and route are optional; a wired anchor is valid iff the adapter says so, same as the default [PT-5].
            var result = batched != null ? batched[slot++].Result : world.ApplyAction(action, target, env.Contact, env.ReactionValid);
            trace.Add(new GraphRow(c.Nodes[r.Node].Id, action, result.Status, GraphReason.None,
                result.ManaCost, result.HeatEnergy, result.Impulse));
            if (result.Status != CastStatus.Applied) continue;
            foreach (var (_, to) in c.Targets(r.Node, "done"))
                r.Instance.Pending.Add(new Delivery(to, beat + 1));
        }
    }

    /// <summary>
    /// True when the condition of this `when` is a fresh measurement (a read), false when it only recalls a fact committed
    /// before this boundary (D141: that is not new sensing; how old it may be before it counts as unknown stays open).
    /// </summary>
    private static bool SensesNow(CompiledGraph c, int when)
    {
        var cmp = c.Source[(when, "cond")].Node;
        return c.Names[c.Source[(cmp, "lhs")].Node] == "read";
    }

    private static string CellOf(CompiledGraph c, int node) => (string)c.Nodes[node].Params["cell"]!;

    private static string? PullTarget(GraphInstance inst, CompiledGraph c, int node, string port)
    {
        if (!c.Source.TryGetValue((node, port), out var src)) return null;
        // Only find produces a target. No id param means the cast context target [code: targetId].
        return c.Nodes[src.Node].Params.TryGetValue("id", out var id) ? id as string : inst.TargetId;
    }

    private static GraphCondition PullCondition(GraphInstance inst, CompiledGraph c, int when, string port, Env env,
        IGraphWorld world, GraphTrace trace, Dictionary<int, Obs> cache, int beat)
    {
        var cmp = c.Source[(when, port)].Node;
        var op = (string)c.Nodes[cmp].Params["op"]!;
        var lhs = PullObsAny(inst, c, c.Source[(cmp, "lhs")].Node, env, world, trace, cache, beat);
        var constNode = c.Source[(cmp, "rhs")].Node;
        NodeRegistry.TryInt(c.Nodes[constNode].Params["value"], out var rhs);
        return Compare(op, lhs, rhs);
    }

    /// <summary>Tri-state comparison of a range with a literal [SA03]: yes if every value satisfies, no if none does. Absent is unknown, never 0.</summary>
    private static GraphCondition Compare(string op, Obs lhs, long rhs)
    {
        if (lhs.Absent) return GraphCondition.Unknown;
        bool all, none;
        switch (op)
        {
            case "lt": all = lhs.Hi < rhs; none = lhs.Lo >= rhs; break;
            case "le": all = lhs.Hi <= rhs; none = lhs.Lo > rhs; break;
            case "gt": all = lhs.Lo > rhs; none = lhs.Hi <= rhs; break;
            default: all = lhs.Lo >= rhs; none = lhs.Hi < rhs; break; // ge
        }
        return all ? GraphCondition.Yes : none ? GraphCondition.No : GraphCondition.Unknown;
    }

    /// <summary>An observation source is a read (measure now) or a recall (the committed cell: an old observation, or absent).</summary>
    private static Obs PullObsAny(GraphInstance inst, CompiledGraph c, int node, Env env, IGraphWorld world,
        GraphTrace trace, Dictionary<int, Obs> cache, int beat)
    {
        if (c.Names[node] == "read") return PullObs(inst, c, node, env, world, trace, cache, beat);
        if (cache.TryGetValue(node, out var cached)) return cached;
        // recall: a cell never written is absent, never 0 [SA05][SA03]. It reads no world fact, so no contact is needed.
        var found = inst.Cells.TryGetValue(CellOf(c, node), out var v);
        var obs = found
            ? new Obs(v!.Absent, v.Band, v.Lo, v.Hi, v.Beat, v.Meta)
            : new Obs(true, "absent", 0, 0, 0);
        // recall@2 (D145, D141): the observation keeps what it says about itself, and one older than its validity is unknown, not a number.
        if (c.Versions[node] == 2)
        {
            var meta = !found ? new ObservationMeta(null, ThermalZones.TouchMethod, Tunables.ObservationValidBeats, ObservationReason.NeverObserved)
                : v!.Meta ?? new ObservationMeta(null, UnspecifiedMethod, Tunables.ObservationValidBeats, ObservationReason.None);
            if (found && !obs.Absent && beat - obs.At > meta.ValidFor)
            {
                meta = new ObservationMeta(meta.Region, meta.Method, meta.ValidFor, ObservationReason.Stale);
                obs = new Obs(true, "absent", 0, 0, obs.At, meta);
            }
            else obs = new Obs(obs.Absent, obs.Band, obs.Lo, obs.Hi, obs.At, meta);
        }
        cache[node] = obs;
        trace.Add(new GraphRead(c.Nodes[node].Id!, null, obs.Absent, obs.Band, obs.Lo, obs.Hi, obs.Meta, obs.At));
        return obs;
    }

    private static Obs PullObs(GraphInstance inst, CompiledGraph c, int read, Env env, IGraphWorld world,
        GraphTrace trace, Dictionary<int, Obs> cache, int beat)
    {
        if (cache.TryGetValue(read, out var cached)) return cached;
        var target = PullTarget(inst, c, read, "target");
        Obs obs;
        TargetState state = default;
        if (c.Versions[read] == 2)
        {
            // read@2 (D145): the same band table, but the observation states its zone, method, validity and, when unknown, why. An
            // interior zone is never readable and nothing is inferred from the surface around it.
            var reason = target is null || !world.TryGetTarget(target, out state) ? ObservationReason.NoSuchTarget
                : !ThermalZones.IsAccessible(target) ? ObservationReason.NotAccessible
                : !env.Contact ? ObservationReason.NoContact : ObservationReason.None;
            var meta = new ObservationMeta(target, ThermalZones.TouchMethod, Tunables.ObservationValidBeats, reason);
            var band = Band(state.Temperature, beat);
            obs = reason != ObservationReason.None ? new Obs(true, "absent", 0, 0, beat, meta)
                : new Obs(false, band.Band, band.Lo, band.Hi, beat, meta);
        }
        // Touch sensing: no contact, or no such body, means no observation [D67][SA02].
        else if (target is null || !env.Contact || !world.TryGetTarget(target, out state))
            obs = new Obs(true, "absent", 0, 0, beat);
        else
            obs = Band(state.Temperature, beat);
        cache[read] = obs;
        trace.Add(new GraphRead(c.Nodes[read].Id!, target, obs.Absent, obs.Band, obs.Lo, obs.Hi, obs.Meta, obs.At));
        return obs;
    }
}
