using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>
/// Pure validation (DESIGN section 6): returns the FIRST failing check in the fixed order of the table.
/// Never mutates anything; runs before any counter or mana is touched.
/// </summary>
public static class GraphValidator
{
    public static GraphValidation Validate(SpellGraph? graph)
    {
        if (graph is null) return new(GraphReason.Malformed);
        // 1
        if (graph.Schema != SpellGraph.CurrentSchema) return new(GraphReason.UnknownSchema);
        // 2
        if (graph.Nodes is null || graph.Edges is null) return new(GraphReason.Malformed);
        foreach (var n in graph.Nodes)
            if (n is null || n.Id is null || n.Kind is null) return new(GraphReason.Malformed);
        foreach (var e in graph.Edges)
            if (e is null || e.From is null || e.To is null) return new(GraphReason.Malformed);
        // 3, 4
        if (graph.Nodes.Count > GraphLimits.MaxNodes) return new(GraphReason.TooManyNodes);
        if (graph.Edges.Count > GraphLimits.MaxEdges) return new(GraphReason.TooManyEdges);

        // 4a: content bounds (temporary choices, DESIGN 6). Before the kind checks, so a graph of a kind this build does not
        // know (a dormant instance) is bounded exactly like one it knows.
        var content = CheckContent(graph);
        if (content.Reason != GraphReason.None) return content;

        var nodes = graph.Nodes;
        // 5
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var n in nodes)
        {
            if (!IsValidId(n!.Id!)) return new(GraphReason.BadNodeId, n.Id);
            if (!seen.Add(n.Id!)) return new(GraphReason.DuplicateNodeId, n.Id);
        }
        // 6, 7, 8 (each a pass over all nodes)
        var infos = new NodeKindInfo[nodes.Count];
        var versions = new int[nodes.Count];
        for (var i = 0; i < nodes.Count; i++)
        {
            NodeRegistry.SplitKind(nodes[i]!.Kind!, out var name, out versions[i]);
            if (!NodeRegistry.TryGet(name, out var info)) return new(GraphReason.UnknownNodeKind, nodes[i]!.Id);
            infos[i] = info;
        }
        for (var i = 0; i < nodes.Count; i++)
            if (!Contains(infos[i].Versions, versions[i])) return new(GraphReason.UnknownNodeVersion, nodes[i]!.Id);
        for (var i = 0; i < nodes.Count; i++)
            if (infos[i].IsReserved(versions[i])) return new(GraphReason.ReservedNodeKind, nodes[i]!.Id);
        // 9
        for (var i = 0; i < nodes.Count; i++)
            if (!infos[i].ParamsValid(nodes[i]!)) return new(GraphReason.BadParam, nodes[i]!.Id);
        // 9a, 9b: repetition and memory bounds (OPEN-5, OPEN-7). After the generic BadParam pass, so a malformed
        // value (zero, negative, not an integer) stays BadParam and only a well-formed but too large one is TooMany*.
        for (var i = 0; i < nodes.Count; i++)
            if (infos[i].Name == "wait" && versions[i] == 2 &&
                NodeRegistry.TryInt(nodes[i]!.Params["repeat"], out var rep) && rep > GraphLimits.MaxRepeat)
                return new(GraphReason.TooManyRepeats, nodes[i]!.Id);
        var cells = new HashSet<string>(StringComparer.Ordinal);
        for (var i = 0; i < nodes.Count; i++)
            if ((infos[i].Name == "recall" || (infos[i].Name == "remember" && versions[i] == 2)) &&
                cells.Add((string)nodes[i]!.Params["cell"]!) && cells.Count > GraphLimits.MaxCells)
                return new(GraphReason.TooManyCells, nodes[i]!.Id);
        // 10
        var starts = 0;
        for (var i = 0; i < nodes.Count; i++) if (infos[i].Name == "start") starts++;
        if (starts != 1) return new(GraphReason.StartCount);

        var index = new Dictionary<string, int>(StringComparer.Ordinal);
        for (var i = 0; i < nodes.Count; i++) index[nodes[i]!.Id!] = i;
        var edges = graph.Edges;
        var ends = new (int FromNode, PortInfo FromPort, int ToNode, PortInfo ToPort)[edges.Count];
        // 11
        for (var i = 0; i < edges.Count; i++)
        {
            var where = edges[i]!.From + ">" + edges[i]!.To;
            if (!TryEndpoint(edges[i]!.From!, index, out var fn, out var fp) ||
                !TryEndpoint(edges[i]!.To!, index, out var tn, out var tp))
                return new(GraphReason.DanglingEdge, where);
            var from = FindPort(infos[fn].PortsOf(nodes[fn]!), fp);
            var to = FindPort(infos[tn].PortsOf(nodes[tn]!), tp);
            if (from is null || to is null || from.IsInput || !to.IsInput) return new(GraphReason.UnknownPort, where);
            ends[i] = (fn, from, tn, to);
        }
        // 12
        var incoming = new HashSet<(int, string)>();
        for (var i = 0; i < ends.Length; i++)
            if (!incoming.Add((ends[i].ToNode, ends[i].ToPort.Name)))
                return new(GraphReason.MultipleInputs, edges[i]!.To);
        // 13
        for (var i = 0; i < ends.Length; i++)
            if (ends[i].FromPort.Type != ends[i].ToPort.Type)
                return new(GraphReason.TypeMismatch, edges[i]!.From + ">" + edges[i]!.To);
        // 14
        for (var i = 0; i < nodes.Count; i++)
            foreach (var p in infos[i].PortsOf(nodes[i]!))
                if (p.IsInput && p.Required && !incoming.Contains((i, p.Name)))
                    return new(GraphReason.MissingInput, nodes[i]!.Id + "." + p.Name);
        // 15, 16
        var preds = new List<int>[nodes.Count];
        var indeg = new int[nodes.Count];
        for (var i = 0; i < nodes.Count; i++) preds[i] = new List<int>();
        var succ = new List<int>[nodes.Count];
        for (var i = 0; i < nodes.Count; i++) succ[i] = new List<int>();
        foreach (var e in ends) { succ[e.FromNode].Add(e.ToNode); indeg[e.ToNode]++; }
        var depth = new int[nodes.Count];
        // Repeat product along a path: nested repeating waits multiply, and the product is bounded (check 17).
        var repeats = new long[nodes.Count];
        var upstream = new long[nodes.Count];
        for (var i = 0; i < nodes.Count; i++)
        {
            upstream[i] = 1;
            repeats[i] = infos[i].Name == "wait" && versions[i] == 2 && NodeRegistry.TryInt(nodes[i]!.Params["repeat"], out var rp) ? rp : 1;
        }
        var worst = 1L;
        var queue = new Queue<int>();
        for (var i = 0; i < nodes.Count; i++) if (indeg[i] == 0) { queue.Enqueue(i); depth[i] = 1; }
        var visited = 0;
        var longest = 0;
        while (queue.Count > 0)
        {
            var u = queue.Dequeue();
            visited++;
            if (depth[u] > longest) longest = depth[u];
            var through = Math.Min(upstream[u] * repeats[u], 1_000L); // clamp: only 'above the bound' matters
            if (through > worst) worst = through;
            foreach (var v in succ[u])
            {
                if (through > upstream[v]) upstream[v] = through;
                if (depth[u] + 1 > depth[v]) depth[v] = depth[u] + 1;
                if (--indeg[v] == 0) queue.Enqueue(v);
            }
        }
        if (visited != nodes.Count) return new(GraphReason.Cycle);
        if (longest > GraphLimits.MaxDepth) return new(GraphReason.TooDeep);
        // 17
        if (worst > GraphLimits.MaxRepeat) return new(GraphReason.TooManyRepeats);
        return new(GraphReason.None);
    }

    /// <summary>
    /// Bounds on the size and type of everything a graph carries, independent of node kinds: text length, params per node,
    /// scalar-only params. Also used on restore for graphs the build cannot run, which are retained and saved again.
    /// Null lists or elements are not judged here (Malformed is reported by <see cref="Validate"/>).
    /// </summary>
    internal static GraphValidation CheckContent(SpellGraph graph)
    {
        if (graph.Schema is not null && graph.Schema.Length > GraphLimits.MaxTextLength) return new(GraphReason.TextTooLong);
        if (graph.Nodes is null || graph.Edges is null) return new(GraphReason.Malformed);
        if (graph.Nodes.Count > GraphLimits.MaxNodes) return new(GraphReason.TooManyNodes);
        if (graph.Edges.Count > GraphLimits.MaxEdges) return new(GraphReason.TooManyEdges);
        foreach (var n in graph.Nodes)
        {
            if (n is null) continue;
            if (n.Id is not null && n.Id.Length > GraphLimits.MaxTextLength) return new(GraphReason.TextTooLong);
            if (n.Kind is not null && n.Kind.Length > GraphLimits.MaxTextLength) return new(GraphReason.TextTooLong, n.Id);
            if (n.Params.Count > GraphLimits.MaxParamsPerNode) return new(GraphReason.TooManyParams, n.Id);
            foreach (var p in n.Params)
            {
                if (p.Key.Length > GraphLimits.MaxTextLength) return new(GraphReason.TextTooLong, n.Id);
                switch (p.Value)
                {
                    case null: case int: case long: case bool: break;
                    case string s:
                        if (s.Length > GraphLimits.MaxTextLength) return new(GraphReason.TextTooLong, n.Id);
                        if (!WellFormedUtf16(s)) return new(GraphReason.BadParam, n.Id);
                        break;
                    default: return new(GraphReason.BadParam, n.Id);
                }
            }
        }
        foreach (var e in graph.Edges)
        {
            if (e is null) continue;
            if ((e.From?.Length ?? 0) > GraphLimits.MaxTextLength || (e.To?.Length ?? 0) > GraphLimits.MaxTextLength)
                return new(GraphReason.TextTooLong);
        }
        return new(GraphReason.None);
    }

    /// <summary>
    /// True when the graph has both lists and no null node, edge, id, kind or endpoint. A graph the build cannot run (a dormant
    /// instance) is still kept and saved again, so a hole in it must be refused on restore, not carried and written out.
    /// </summary>
    internal static bool IsWellFormed(SpellGraph graph)
    {
        if (graph.Nodes is null || graph.Edges is null) return false;
        foreach (var n in graph.Nodes) if (n is null || n.Id is null || n.Kind is null) return false;
        foreach (var e in graph.Edges) if (e is null || e.From is null || e.To is null) return false;
        return true;
    }

    /// <summary>No lone surrogate: such text cannot be written as JSON and read back unchanged.</summary>
    private static bool WellFormedUtf16(string s)
    {
        for (var i = 0; i < s.Length; i++)
        {
            if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1])) { i++; continue; }
            if (char.IsSurrogate(s[i])) return false;
        }
        return true;
    }

    private static bool Contains(IReadOnlyList<int> list, int v)
    {
        for (var i = 0; i < list.Count; i++) if (list[i] == v) return true;
        return false;
    }

    internal static bool IsValidId(string id)
    {
        if (id.Length < 1 || id.Length > GraphLimits.MaxIdLength) return false;
        if (id[0] < 'a' || id[0] > 'z') return false;
        for (var i = 1; i < id.Length; i++)
        {
            var c = id[i];
            if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_')) return false;
        }
        return true;
    }

    internal static bool TryEndpoint(string text, Dictionary<string, int> index, out int node, out string port)
    {
        node = -1; port = "";
        var dot = text.IndexOf('.');
        if (dot <= 0 || dot == text.Length - 1) return false;
        port = text.Substring(dot + 1);
        return index.TryGetValue(text.Substring(0, dot), out node);
    }

    internal static PortInfo? FindPort(IReadOnlyList<PortInfo> ports, string name)
    {
        for (var i = 0; i < ports.Count; i++) if (ports[i].Name == name) return ports[i];
        return null;
    }
}
