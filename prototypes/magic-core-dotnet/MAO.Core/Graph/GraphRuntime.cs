using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>What the runtime needs from the model: world facts and the single place where actions are checked and committed.</summary>
internal interface IGraphWorld
{
    bool TryGetTarget(string id, out TargetState state);
    /// <summary>DESIGN 8.2: checks in fixed order, then commit. The only writer of mana and target state.</summary>
    BranchResult ApplyAction(SpellAction action, string? targetId, bool contact, bool reactionValid);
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

    public GraphInstance(int id, SpellGraph graph, string? targetId)
    {
        Id = id; Graph = graph; TargetId = targetId;
    }
}

internal readonly struct Request
{
    public readonly GraphInstance Instance;
    public readonly int Node;
    public Request(GraphInstance instance, int node) { Instance = instance; Node = node; }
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
        public Obs(bool absent, string band, int lo, int hi) { Absent = absent; Band = band; Lo = lo; Hi = hi; }
    }

    /// <summary>OPEN-1: fixed three-band table [PT-3]. A band edge never moves without a version bump of read.</summary>
    private static Obs Band(int temperature)
    {
        if (temperature < 50) return new(false, "cold", 0, 49);
        if (temperature < 100) return new(false, "warm", 50, 99);
        return new(false, "hot", 100, 200);
    }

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
    internal static void OrderRequests(List<Request> requests)
    {
        requests.Sort((a, b) =>
        {
            var c = a.Instance.Id.CompareTo(b.Instance.Id);
            return c != 0 ? c : a.Node.CompareTo(b.Node);
        });
    }

    /// <summary>Read phase for one instance at <paramref name="beat"/>. Mutates only the instance's pending list.</summary>
    public static void Plan(GraphInstance inst, int beat, Env env, bool fireStart, IGraphWorld world,
        GraphTrace trace, List<Request> requests)
    {
        var c = inst.Compiled!;
        var active = new bool[c.Nodes.Length];
        if (fireStart) active[c.Start] = true;
        for (var i = inst.Pending.Count - 1; i >= 0; i--)
        {
            var d = inst.Pending[i];
            if (d.Due > beat) continue;
            active[c.Index[CompiledGraph.Split(d.To).Node]] = true;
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
            if (!active[i]) continue;
            switch (c.Names[i])
            {
                case "start":
                    Fire(i, "out", beat);
                    break;
                case "when":
                {
                    var cond = PullCondition(inst, c, i, "cond", env, world, trace, obsCache);
                    trace.Add(new GraphDecision(c.Nodes[i].Id!, cond));
                    Fire(i, cond == GraphCondition.Yes ? "yes" : cond == GraphCondition.No ? "no" : "unknown", beat);
                    break;
                }
                case "wait":
                {
                    NodeRegistry.TryInt(c.Nodes[i].Params["beats"], out var beats);
                    Fire(i, "out", beat + (int)beats);
                    break;
                }
                case "heat":
                case "push":
                    requests.Add(new Request(inst, i));
                    break;
            }
        }
    }

    /// <summary>Write phase: process requests in order; an applied action schedules its done edge at beat+1 [D49].</summary>
    public static void Apply(IGraphWorld world, List<Request> requests, int beat, Env env, GraphTrace trace)
    {
        OrderRequests(requests);
        foreach (var r in requests)
        {
            var c = r.Instance.Compiled!;
            var action = c.Names[r.Node] == "heat" ? SpellAction.Heat : SpellAction.Push;
            var target = PullTarget(r.Instance, c, r.Node, "target");
            // anchor and route are optional; a wired anchor is valid iff the adapter says so, same as the default [PT-5].
            var result = world.ApplyAction(action, target, env.Contact, env.ReactionValid);
            trace.Add(new GraphRow(c.Nodes[r.Node].Id, action, result.Status, GraphReason.None,
                result.ManaCost, result.HeatEnergy, result.Impulse));
            if (result.Status != CastStatus.Applied) continue;
            foreach (var (_, to) in c.Targets(r.Node, "done"))
                r.Instance.Pending.Add(new Delivery(to, beat + 1));
        }
    }

    private static string? PullTarget(GraphInstance inst, CompiledGraph c, int node, string port)
    {
        if (!c.Source.TryGetValue((node, port), out var src)) return null;
        // Only find produces a target. No id param means the cast context target [code: targetId].
        return c.Nodes[src.Node].Params.TryGetValue("id", out var id) ? id as string : inst.TargetId;
    }

    private static GraphCondition PullCondition(GraphInstance inst, CompiledGraph c, int when, string port, Env env,
        IGraphWorld world, GraphTrace trace, Dictionary<int, Obs> cache)
    {
        var cmp = c.Source[(when, port)].Node;
        var op = (string)c.Nodes[cmp].Params["op"]!;
        var lhs = PullObs(inst, c, c.Source[(cmp, "lhs")].Node, env, world, trace, cache);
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

    private static Obs PullObs(GraphInstance inst, CompiledGraph c, int read, Env env, IGraphWorld world,
        GraphTrace trace, Dictionary<int, Obs> cache)
    {
        if (cache.TryGetValue(read, out var cached)) return cached;
        var target = PullTarget(inst, c, read, "target");
        Obs obs;
        // Touch sensing: no contact, or no such body, means no observation [D67][SA02].
        if (target is null || !env.Contact || !world.TryGetTarget(target, out var state))
            obs = new Obs(true, "absent", 0, 0);
        else
            obs = Band(state.Temperature);
        cache[read] = obs;
        trace.Add(new GraphRead(c.Nodes[read].Id!, target, obs.Absent, obs.Band, obs.Lo, obs.Hi));
        return obs;
    }
}
