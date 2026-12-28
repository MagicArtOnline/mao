using System;
using System.Collections.Generic;
using System.Text;

namespace MAO.Core;

/// <summary>
/// The semantic identity of a graph (D148): what the graph does, apart from how it is drawn. Layout, zoom, node position,
/// the way a node was drawn, and the order of the edge array are not in it; the node array order is, because it is the saved
/// configuration order that decides who is served first (DESIGN 8.3). Two different texts that do the same thing are not
/// claimed equal: this is a fingerprint of one document, not an equivalence test between graphs.
/// </summary>
public static class GraphIdentity
{
    public const string Prefix = "g1-";

    /// <summary>Canonical text: schema, nodes in array order with sorted parameters, edges sorted. Null for a malformed graph.</summary>
    public static string? Canonical(SpellGraph graph)
    {
        if (graph.Nodes is null || graph.Edges is null) return null;
        var sb = new StringBuilder();
        Field(sb, graph.Schema);
        foreach (var n in graph.Nodes)
        {
            if (n is null) return null;
            sb.Append("\nN");
            Field(sb, n.Id); Field(sb, n.Kind);
            var keys = new List<string>(n.Params.Keys);
            keys.Sort(StringComparer.Ordinal);
            foreach (var k in keys)
            {
                Field(sb, k);
                switch (n.Params[k])
                {
                    case string s: sb.Append('s'); Field(sb, s); break;
                    case int i: sb.Append('i').Append(i).Append(';'); break;
                    case long l: sb.Append('i').Append(l).Append(';'); break;
                    case bool b: sb.Append('b').Append(b ? '1' : '0').Append(';'); break;
                    case null: sb.Append("z;"); break;
                    default: sb.Append("x;"); break;
                }
            }
        }
        var edges = new List<string>();
        foreach (var e in graph.Edges)
        {
            if (e is null) return null;
            var t = new StringBuilder();
            Field(t, e.From); Field(t, e.To);
            edges.Add(t.ToString());
        }
        edges.Sort(StringComparer.Ordinal);
        foreach (var e in edges) sb.Append("\nE").Append(e);
        return sb.ToString();
    }

    /// <summary>"g1-" and 16 hex digits (64-bit FNV-1a of the canonical text), or "malformed". Versioned by the prefix.</summary>
    public static string Fingerprint(SpellGraph graph)
    {
        var text = Canonical(graph);
        if (text is null) return "malformed";
        ulong h = 14695981039346656037UL;
        foreach (var b in Encoding.UTF8.GetBytes(text)) { h ^= b; h *= 1099511628211UL; }
        return Prefix + h.ToString("x16", System.Globalization.CultureInfo.InvariantCulture);
    }

    // Length-prefixed so no text can imitate a separator.
    private static void Field(StringBuilder sb, string? s)
    {
        if (s is null) { sb.Append("~;"); return; }
        sb.Append(s.Length).Append(':').Append(s).Append(';');
    }
}
