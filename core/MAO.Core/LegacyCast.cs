using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// The legacy recipe API (1..2 actions, no duplicates) evaluated as a graph (DESIGN 11). The 1..2 / no-duplicate
/// rules live here, not in the graph validator. Extracted from MagicModel without a change of behaviour (#35).
/// </summary>
internal static class LegacyCast
{
    internal static IReadOnlyList<BranchResult> Run(
        MagicModel model, IReadOnlyList<SpellAction>? actions, string? targetId, bool contact, bool reactionValid)
    {
        if (actions is null || actions.Count < 1 || actions.Count > 2 ||
            (actions.Count == 2 && actions[0] == actions[1]))
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.InvalidRecipe) });
        if (model.CastCount >= MagicModel.MaxCastCount)
            return Array.AsReadOnly(new[] { new BranchResult(SpellAction.Unknown, CastStatus.CounterLimit) });

        // A legacy graph has no wait, so its instance is done at once: the active-instance bound does not apply.
        var cast = model.SpawnCore(LegacyRecipe.ToGraph(actions), targetId, new Env(contact, reactionValid), false);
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
}
