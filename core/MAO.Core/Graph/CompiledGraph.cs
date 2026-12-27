using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>Index structures over a graph that already passed <see cref="GraphValidator"/>.</summary>
internal sealed class CompiledGraph
{
    public GraphNode[] Nodes = Array.Empty<GraphNode>();
    public string[] Names = Array.Empty<string>();
    public int[] Versions = Array.Empty<int>();
    public Dictionary<string, int> Index = new(StringComparer.Ordinal);
    /// <summary>Source of an input port: the output (node, port) wired into it.</summary>
    public Dictionary<(int Node, string Port), (int Node, string Port)> Source = new();
    /// <summary>Targets of an output port, with the "node.port" text used in pending deliveries.</summary>
    public Dictionary<(int Node, string Port), List<(int Node, string To)>> Out = new();
    /// <summary>Topological order, ties broken by declaration index (DESIGN 7.3).</summary>
    public int[] Topo = Array.Empty<int>();
    public int Start;

    public static CompiledGraph Build(SpellGraph graph)
    {
        var c = new CompiledGraph();
        var n = graph.Nodes!.Count;
        c.Nodes = new GraphNode[n];
        c.Names = new string[n];
        c.Versions = new int[n];
        for (var i = 0; i < n; i++)
        {
            c.Nodes[i] = graph.Nodes[i]!;
            NodeRegistry.SplitKind(c.Nodes[i].Kind!, out c.Names[i], out c.Versions[i]);
            c.Index[c.Nodes[i].Id!] = i;
            if (c.Names[i] == "start") c.Start = i;
        }
        var indeg = new int[n];
        var succ = new List<int>[n];
        for (var i = 0; i < n; i++) succ[i] = new List<int>();
        foreach (var e in graph.Edges!)
        {
            var from = Split(e!.From!);
            var to = Split(e.To!);
            var f = (c.Index[from.Node], from.Port);
            var t = (c.Index[to.Node], to.Port);
            c.Source[t] = f;
            if (!c.Out.TryGetValue(f, out var list)) c.Out[f] = list = new List<(int, string)>();
            list.Add((t.Item1, e.To!));
            succ[f.Item1].Add(t.Item1);
            indeg[t.Item1]++;
        }
        var ready = new SortedSet<int>();
        for (var i = 0; i < n; i++) if (indeg[i] == 0) ready.Add(i);
        var order = new List<int>(n);
        while (ready.Count > 0)
        {
            var u = ready.Min;
            ready.Remove(u);
            order.Add(u);
            foreach (var v in succ[u]) if (--indeg[v] == 0) ready.Add(v);
        }
        c.Topo = order.ToArray();
        return c;
    }

    public static (string Node, string Port) Split(string endpoint)
    {
        var dot = endpoint.IndexOf('.');
        return (endpoint.Substring(0, dot), endpoint.Substring(dot + 1));
    }

    public IReadOnlyList<(int Node, string To)> Targets(int node, string port) =>
        Out.TryGetValue((node, port), out var l) ? l : (IReadOnlyList<(int, string)>)Array.Empty<(int, string)>();
}
