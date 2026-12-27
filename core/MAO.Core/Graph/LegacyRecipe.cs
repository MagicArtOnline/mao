using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// Compatibility path (DESIGN section 11): the old recipe as a graph. Pure and byte-stable: ids are
/// start, f, then heat/push in recipe order; edges as in scenario GS01 (data wires first, then flow).
/// The old rules (1..2 actions, no duplicates, unknown actions) stay in MagicModel.Cast, not in the validator.
/// </summary>
public static class LegacyRecipe
{
    private static readonly IReadOnlyDictionary<string, object?> NoParams = new Dictionary<string, object?>();

    /// <summary>Heat and Push become nodes; any other action value has no node (Cast reports it as UnknownAction).</summary>
    public static SpellGraph ToGraph(IReadOnlyList<SpellAction> actions)
    {
        var nodes = new List<GraphNode?>
        {
            new("start", "start@1", NoParams),
            new("f", "find@1", NoParams)
        };
        var ids = new List<string>();
        foreach (var a in actions)
        {
            if (a == SpellAction.Heat) { nodes.Add(new("heat", "heat@1", NoParams)); ids.Add("heat"); }
            else if (a == SpellAction.Push) { nodes.Add(new("push", "push@1", NoParams)); ids.Add("push"); }
        }
        var edges = new List<GraphEdge?>();
        foreach (var id in ids) edges.Add(new("f.target", id + ".target"));
        foreach (var id in ids) edges.Add(new("start.out", id + ".in"));
        return new SpellGraph(SpellGraph.CurrentSchema, nodes, edges);
    }
}
