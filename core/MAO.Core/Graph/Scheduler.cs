using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// Which boundary rules a model follows. A named lab profile, not a decision about the real game clock (docs/magic-graph/DESIGN.md
/// section 14). The profile is a property of the model, not of a snapshot: a snapshot restores into either profile.
/// </summary>
public enum SchedulerProfile
{
    /// <summary>
    /// The behaviour before D141/D144/D147, kept as the compatibility profile for the legacy golden and GS01-GS30:
    /// a decision made from a reading acts in the same boundary, a graph with any defect is refused whole, and
    /// <c>Advance</c> may jump forward over boundaries.
    /// </summary>
    LegacySameBoundary = 0,
    /// <summary>
    /// D141: a decision based on NEW sensing at boundary n requests its action for n+1 at the earliest (an initiated press
    /// may take the first eligible boundary). D144: a defect inside one isolated branch refuses that branch and what depends
    /// on it, the rest runs; only an invalid envelope refuses the whole graph. D147: <c>Advance</c> moves exactly one boundary.
    /// </summary>
    Boundary1 = 1
}

/// <summary>What an <c>Advance</c> call did. Anything but <see cref="Advanced"/> changed nothing at all.</summary>
public enum AdvanceStatus
{
    Advanced,
    /// <summary>The boundary was already reached (or an earlier one): never replayed.</summary>
    NotForward,
    /// <summary>Boundary profile only: more than one boundary ahead. The missing boundaries must be passed one by one.</summary>
    NotConsecutive,
    /// <summary>Beyond <see cref="MagicModel.MaxBeat"/>.</summary>
    BeyondLimit
}

/// <summary>D144 split of a graph into the part that may run and the isolated branches refused.</summary>
internal readonly struct GraphEligibility
{
    public readonly GraphValidation Verdict;
    /// <summary>The graph to run: the input itself when valid, the eligible closure when only isolated branches were refused.</summary>
    public readonly SpellGraph? Runnable;
    /// <summary>Ids of the nodes whose own defect refused their branch (dependents are dropped too but not listed).</summary>
    public readonly IReadOnlyList<(string Node, GraphReason Reason)> Rejected;
    public GraphEligibility(GraphValidation verdict, SpellGraph? runnable, IReadOnlyList<(string, GraphReason)> rejected)
    { Verdict = verdict; Runnable = runnable; Rejected = rejected; }
}

internal static class GraphEligibilityRules
{
    /// <summary>
    /// D144. A defect that stays inside one node (a bad parameter, a type mismatch on its input, a missing input) refuses that
    /// node and everything that depends on it; the other branches still run. Any other defect is a defect of the envelope
    /// (identity, structure, version, bounds) and refuses the whole graph with the same reason <see cref="GraphValidator"/> gives.
    /// A graph whose eligible part contains no unit that does anything is refused whole as before.
    /// </summary>
    public static GraphEligibility Analyze(SpellGraph? graph)
    {
        var verdict = GraphValidator.Validate(graph);
        if (verdict.Ok) return new GraphEligibility(verdict, graph, Array.Empty<(string, GraphReason)>());
        var rejected = new List<(string, GraphReason)>();
        var current = graph!;
        var removed = new HashSet<string>(StringComparer.Ordinal);
        var step = verdict;
        // Each round removes at least one node, so the loop ends within MaxNodes rounds.
        for (var round = 0; round <= GraphLimits.MaxNodes; round++)
        {
            if (!IsLocal(step.Reason) || !TryOwner(step, out var owner)) return Whole(verdict);
            if (!rejected.Exists(r => r.Item1 == owner)) rejected.Add((owner, step.Reason));
            current = Without(current, owner, removed);
            step = GraphValidator.Validate(current);
            if (step.Ok) return HasEffect(current) ? new GraphEligibility(verdict, current, rejected) : Whole(verdict);
        }
        return Whole(verdict);
    }

    private static GraphEligibility Whole(GraphValidation v) => new(v, null, Array.Empty<(string, GraphReason)>());

    private static bool IsLocal(GraphReason r) =>
        r == GraphReason.BadParam || r == GraphReason.TypeMismatch || r == GraphReason.MissingInput;

    /// <summary>The node whose own defect it is: the node of "id", of "id.port", or the receiving end of "from>to".</summary>
    private static bool TryOwner(GraphValidation v, out string owner)
    {
        owner = "";
        if (v.Where is null) return false;
        var w = v.Where;
        var arrow = w.IndexOf('>');
        if (arrow >= 0) w = w.Substring(arrow + 1);
        var dot = w.IndexOf('.');
        owner = dot >= 0 ? w.Substring(0, dot) : w;
        return owner.Length > 0;
    }

    private static bool HasEffect(SpellGraph g)
    {
        foreach (var n in g.Nodes!)
        {
            NodeRegistry.SplitKind(n!.Kind!, out var name, out _);
            if (name == "heat" || name == "push" || name == "remember") return true;
        }
        return false;
    }

    /// <summary>The graph without <paramref name="owner"/> and every node reachable from it along edges, and without their edges.</summary>
    private static SpellGraph Without(SpellGraph g, string owner, HashSet<string> removed)
    {
        removed.Add(owner);
        var grew = true;
        while (grew)
        {
            grew = false;
            foreach (var e in g.Edges!)
            {
                var from = NodeOf(e!.From!);
                var to = NodeOf(e.To!);
                if (removed.Contains(from) && removed.Add(to)) grew = true;
            }
        }
        var nodes = new List<GraphNode?>();
        foreach (var n in g.Nodes!) if (!removed.Contains(n!.Id!)) nodes.Add(n);
        var edges = new List<GraphEdge?>();
        foreach (var e in g.Edges!)
            if (!removed.Contains(NodeOf(e!.From!)) && !removed.Contains(NodeOf(e.To!))) edges.Add(e);
        return new SpellGraph(g.Schema, nodes, edges);
    }

    private static string NodeOf(string endpoint)
    {
        var dot = endpoint.IndexOf('.');
        return dot < 0 ? endpoint : endpoint.Substring(0, dot);
    }
}
