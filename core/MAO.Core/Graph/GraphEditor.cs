using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>Outcome of one editing operation. Reasons are the validator's own <see cref="GraphReason"/> names.</summary>
public readonly struct GraphEditResult
{
    public bool Ok => Reason == GraphReason.None;
    public GraphReason Reason { get; }
    public string? Where { get; }
    /// <summary>Id of a node the operation created, when it did.</summary>
    public string? Id { get; }
    public GraphEditResult(GraphReason reason, string? where = null, string? id = null) { Reason = reason; Where = where; Id = id; }
    /// <summary>The reason and the place, verbatim: "TypeMismatch at r.obs>h.target". "ok" when nothing failed.</summary>
    public string Text => Format(Reason, Where);
    public static string Format(GraphReason reason, string? where) =>
        reason == GraphReason.None ? "ok" : where is null ? reason.ToString() : reason + " at " + where;
}

public sealed class EditorNode
{
    public string Id { get; }
    public string Kind { get; }
    /// <summary>Insertion-ordered; values are string, long or bool.</summary>
    public IReadOnlyDictionary<string, object?> Params => _params;
    private readonly Dictionary<string, object?> _params;
    internal EditorNode(string id, string kind, Dictionary<string, object?> ps) { Id = id; Kind = kind; _params = ps; }
    internal EditorNode Copy() => new(Id, Kind, new Dictionary<string, object?>(_params, StringComparer.Ordinal));
    internal void Set(string key, object? v) { if (v is null) _params.Remove(key); else _params[key] = v; }
    public GraphNode ToCore() => new(Id, Kind, _params);
}

/// <summary>
/// The spell workbench's document (engine-free, no I/O): nodes, edges, parameters and a layout, edited by operations
/// that each keep the local rules (known kind, real ports, matching types, one source per input) and are undoable.
/// Global rules (start count, missing inputs, cycles, bad parameter values, bounds) are left to
/// <see cref="GraphValidator"/>, whose reason is surfaced verbatim by <see cref="Validate"/>. The document never
/// touches a world; running it is the adapter's job through <c>MagicModel.Spawn</c>.
/// </summary>
public sealed class GraphEditor
{
    public const int MaxHistory = 200;
    public const int ColumnWidth = 220;
    public const int RowHeight = 120;

    private sealed class Snap
    {
        public readonly List<EditorNode> Nodes;
        public readonly List<(string From, string To)> Edges;
        public Snap(List<EditorNode> n, List<(string, string)> e) { Nodes = n; Edges = e; }
    }

    private List<EditorNode> _nodes = new();
    private List<(string From, string To)> _edges = new();
    private readonly Dictionary<string, (int X, int Y)> _layout = new(StringComparer.Ordinal);
    private readonly List<Snap> _undo = new();
    private readonly List<Snap> _redo = new();

    /// <summary>A new document holds the one start node every graph needs.</summary>
    public GraphEditor() { Reset(); }

    public IReadOnlyList<EditorNode> Nodes => _nodes;
    public IReadOnlyList<(string From, string To)> Edges => _edges;
    public bool CanUndo => _undo.Count > 0;
    public bool CanRedo => _redo.Count > 0;

    public bool TryNode(string id, out EditorNode node)
    {
        foreach (var n in _nodes) if (n.Id == id) { node = n; return true; }
        node = null!;
        return false;
    }

    public (int X, int Y) PositionOf(string id) => _layout.TryGetValue(id, out var p) ? p : (0, 0);

    // ---------------------------------------------------------------- history

    private Snap Take() => new(_nodes.ConvertAll(n => n.Copy()), new List<(string, string)>(_edges));

    private void Restore(Snap s) { _nodes = s.Nodes.ConvertAll(n => n.Copy()); _edges = new List<(string, string)>(s.Edges); }

    private void Push()
    {
        _undo.Add(Take());
        if (_undo.Count > MaxHistory) _undo.RemoveAt(0);
        _redo.Clear();
    }

    public bool Undo()
    {
        if (_undo.Count == 0) return false;
        _redo.Add(Take());
        Restore(_undo[_undo.Count - 1]);
        _undo.RemoveAt(_undo.Count - 1);
        return true;
    }

    public bool Redo()
    {
        if (_redo.Count == 0) return false;
        _undo.Add(Take());
        Restore(_redo[_redo.Count - 1]);
        _redo.RemoveAt(_redo.Count - 1);
        return true;
    }

    /// <summary>Back to a fresh document with only a start node; history is cleared.</summary>
    public void Reset()
    {
        _nodes = new List<EditorNode>();
        _edges = new List<(string, string)>();
        _layout.Clear();
        _undo.Clear();
        _redo.Clear();
        _nodes.Add(new EditorNode("start", "start@1", new Dictionary<string, object?>(StringComparer.Ordinal)));
        _layout["start"] = (0, 0);
    }

    // ---------------------------------------------------------------- nodes

    private string FreeId(string name)
    {
        if (!TryNode(name, out _)) return name;
        for (var i = 2; ; i++)
            if (!TryNode(name + i, out _)) return name + i;
    }

    /// <summary>Adds a node of a palette kind with default parameters. <paramref name="id"/> null picks a free id from the kind name.</summary>
    public GraphEditResult AddNode(string kind, int x = 0, int y = 0, string? id = null)
    {
        if (!EditorCatalog.TryGet(kind, out var entry))
        {
            NodeRegistry.SplitKind(kind, out var nm, out var ver);
            if (NodeRegistry.TryGet(nm, out var info))
                return new(info.IsReserved(ver) ? GraphReason.ReservedNodeKind : GraphReason.UnknownNodeVersion, kind);
            return new(GraphReason.UnknownNodeKind, kind);
        }
        if (_nodes.Count >= GraphLimits.MaxNodes) return new(GraphReason.TooManyNodes);
        id ??= FreeId(entry.Name);
        if (!GraphValidator.IsValidId(id)) return new(GraphReason.BadNodeId, id);
        if (TryNode(id, out _)) return new(GraphReason.DuplicateNodeId, id);
        var ps = new Dictionary<string, object?>(StringComparer.Ordinal);
        foreach (var p in entry.Params) if (p.Default is not null) ps[p.Key] = p.Default;
        Push();
        _nodes.Add(new EditorNode(id, kind, ps));
        _layout[id] = (x, y);
        return new(GraphReason.None, null, id);
    }

    public GraphEditResult RemoveNode(string id)
    {
        if (!TryNode(id, out var n)) return new(GraphReason.DanglingEdge, id);
        Push();
        _nodes.Remove(n);
        _edges.RemoveAll(e => Owner(e.From) == id || Owner(e.To) == id);
        return new(GraphReason.None);
    }

    /// <summary>Layout only: not a structural edit, so it is not an undo step. Positions are kept for removed nodes (undo restores them).</summary>
    public GraphEditResult MoveNode(string id, int x, int y)
    {
        if (!TryNode(id, out _)) return new(GraphReason.DanglingEdge, id);
        _layout[id] = (x, y);
        return new(GraphReason.None);
    }

    /// <summary>Sets one parameter; a null value removes it (find's optional id). Values: string, int, long or bool.</summary>
    public GraphEditResult SetParam(string id, string key, object? value)
    {
        if (!TryNode(id, out var n)) return new(GraphReason.DanglingEdge, id);
        if (!EditorCatalog.TryGet(n.Kind, out var entry) || !entry.Params.Any(key))
            return new(GraphReason.BadParam, id + "." + key);
        if (value is int i) value = (long)i;
        if (value is not null && value is not string && value is not long && value is not bool)
            return new(GraphReason.BadParam, id + "." + key);
        Push();
        n.Set(key, value);
        return new(GraphReason.None);
    }

    // ---------------------------------------------------------------- edges

    private static string Owner(string endpoint) { var d = endpoint.IndexOf('.'); return d < 0 ? endpoint : endpoint.Substring(0, d); }

    private bool TryPort(string endpoint, bool wantInput, out PortInfo port)
    {
        port = null!;
        var d = endpoint.IndexOf('.');
        if (d <= 0 || d == endpoint.Length - 1) return false;
        if (!TryNode(endpoint.Substring(0, d), out var n)) return false;
        NodeRegistry.SplitKind(n.Kind, out var name, out _);
        if (!NodeRegistry.TryGet(name, out var info)) return false;
        var p = GraphValidator.FindPort(info.PortsOf(n.ToCore()), endpoint.Substring(d + 1));
        if (p is null || p.IsInput != wantInput) return false;
        port = p;
        return true;
    }

    /// <summary>The local rules for one edge; <paramref name="ignoreInto"/> is an input whose current edge is being replaced.</summary>
    private GraphReason CheckEdge(string from, string to, string? ignoreInto)
    {
        if (!IsEndpointNode(from) || !IsEndpointNode(to)) return GraphReason.DanglingEdge;
        if (!TryPort(from, false, out var fp) || !TryPort(to, true, out var tp)) return GraphReason.UnknownPort;
        if (fp.Type != tp.Type) return GraphReason.TypeMismatch;
        foreach (var e in _edges) if (e.To == to && to != ignoreInto) return GraphReason.MultipleInputs;
        if (_edges.Count >= GraphLimits.MaxEdges && ignoreInto is null) return GraphReason.TooManyEdges;
        return GraphReason.None;
    }

    private bool IsEndpointNode(string endpoint)
    {
        var d = endpoint.IndexOf('.');
        return d > 0 && d < endpoint.Length - 1 && TryNode(endpoint.Substring(0, d), out _);
    }

    private static string WhereOf(GraphReason r, string from, string to) => r == GraphReason.MultipleInputs ? to : from + ">" + to;

    public GraphEditResult Connect(string from, string to)
    {
        var r = CheckEdge(from, to, null);
        if (r != GraphReason.None) return new(r, WhereOf(r, from, to));
        Push();
        _edges.Add((from, to));
        return new(GraphReason.None);
    }

    public GraphEditResult Disconnect(string from, string to)
    {
        var i = _edges.IndexOf((from, to));
        if (i < 0) return new(GraphReason.DanglingEdge, from + ">" + to);
        Push();
        _edges.RemoveAt(i);
        return new(GraphReason.None);
    }

    /// <summary>The source feeding an input ("node.port"), or null.</summary>
    public string? SourceOf(string input)
    {
        foreach (var e in _edges) if (e.To == input) return e.From;
        return null;
    }

    /// <summary>
    /// Makes <paramref name="source"/> the one source of an input, replacing any current one, as a single undo step.
    /// A null source clears the input. A refused change leaves the document untouched.
    /// </summary>
    public GraphEditResult SetInput(string input, string? source)
    {
        var current = SourceOf(input);
        if (source is null)
        {
            if (current is null) return new(GraphReason.None);
            return Disconnect(current, input);
        }
        if (current == source) return new(GraphReason.None);
        var r = CheckEdge(source, input, input);
        if (r != GraphReason.None) return new(r, WhereOf(r, source, input));
        Push();
        _edges.RemoveAll(e => e.To == input);
        _edges.Add((source, input));
        return new(GraphReason.None);
    }

    // ---------------------------------------------------------------- the graph

    public SpellGraph ToSpellGraph()
    {
        var nodes = new List<GraphNode?>();
        foreach (var n in _nodes) nodes.Add(n.ToCore());
        var edges = new List<GraphEdge?>();
        foreach (var e in _edges) edges.Add(new GraphEdge(e.From, e.To));
        return new SpellGraph(SpellGraph.CurrentSchema, nodes, edges);
    }

    /// <summary>The core validator's verdict on the document as it stands (first failing check, reason and place).</summary>
    public GraphValidation Validate() => GraphValidator.Validate(ToSpellGraph());

    public static string Describe(GraphValidation v) => GraphEditResult.Format(v.Reason, v.Where);

    /// <summary>
    /// Replaces the document with a graph (atomic, undoable). Refuses, naming the reason, anything the editor cannot
    /// show: wrong schema, unknown or reserved kinds, parameter keys outside the palette, edges that break a local
    /// rule. A graph that merely fails a global rule (a draft) loads fine. Missing layout entries are laid out.
    /// </summary>
    public GraphEditResult Load(SpellGraph? graph, IReadOnlyDictionary<string, (int X, int Y)>? layout = null)
    {
        if (graph is null) return new(GraphReason.Malformed);
        if (graph.Schema != SpellGraph.CurrentSchema) return new(GraphReason.UnknownSchema);
        if (graph.Nodes is null || graph.Edges is null) return new(GraphReason.Malformed);
        if (graph.Nodes.Count > GraphLimits.MaxNodes) return new(GraphReason.TooManyNodes);
        if (graph.Edges.Count > GraphLimits.MaxEdges) return new(GraphReason.TooManyEdges);
        var candidate = new GraphEditor();
        candidate._nodes.Clear();
        foreach (var n in graph.Nodes)
        {
            if (n is null || n.Id is null || n.Kind is null) return new(GraphReason.Malformed);
            if (!GraphValidator.IsValidId(n.Id)) return new(GraphReason.BadNodeId, n.Id);
            if (candidate.TryNode(n.Id, out _)) return new(GraphReason.DuplicateNodeId, n.Id);
            NodeRegistry.SplitKind(n.Kind, out var name, out var version);
            if (!NodeRegistry.TryGet(name, out var info)) return new(GraphReason.UnknownNodeKind, n.Id);
            if (!new List<int>(info.Versions).Contains(version)) return new(GraphReason.UnknownNodeVersion, n.Id);
            if (info.IsReserved(version)) return new(GraphReason.ReservedNodeKind, n.Id);
            EditorCatalog.TryGet(n.Kind, out var entry);
            var ps = new Dictionary<string, object?>(StringComparer.Ordinal);
            foreach (var p in n.Params)
            {
                var v = p.Value is int i ? (long)i : p.Value;
                if (!entry.Params.Any(p.Key) || (v is not string && v is not long && v is not bool))
                    return new(GraphReason.BadParam, n.Id + "." + p.Key);
                ps[p.Key] = v;
            }
            candidate._nodes.Add(new EditorNode(n.Id, n.Kind, ps));
        }
        foreach (var e in graph.Edges)
        {
            if (e is null || e.From is null || e.To is null) return new(GraphReason.Malformed);
            var r = candidate.CheckEdge(e.From, e.To, null);
            if (r != GraphReason.None) return new(r, WhereOf(r, e.From, e.To));
            candidate._edges.Add((e.From, e.To));
        }
        Push();
        _nodes = candidate._nodes;
        _edges = candidate._edges;
        var missing = false;
        foreach (var n in _nodes)
        {
            if (layout != null && layout.TryGetValue(n.Id, out var pos)) _layout[n.Id] = pos;
            else missing = true;
        }
        if (missing) AutoLayout();
        return new(GraphReason.None);
    }

    /// <summary>Columns by longest path from the sources, rows by document order within a column. Layout only.</summary>
    public void AutoLayout()
    {
        var depth = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var n in _nodes) depth[n.Id] = 0;
        for (var pass = 0; pass < _nodes.Count; pass++)
        {
            var changed = false;
            foreach (var e in _edges)
            {
                var a = Owner(e.From); var b = Owner(e.To);
                if (depth[b] < depth[a] + 1 && depth[a] + 1 <= _nodes.Count) { depth[b] = depth[a] + 1; changed = true; }
            }
            if (!changed) break;
        }
        var rows = new Dictionary<int, int>();
        foreach (var n in _nodes)
        {
            var d = depth[n.Id];
            rows.TryGetValue(d, out var row);
            rows[d] = row + 1;
            _layout[n.Id] = (d * ColumnWidth, row * RowHeight);
        }
    }
}

internal static class SpecExtensions
{
    internal static bool Any(this IReadOnlyList<ParamSpec> specs, string key)
    {
        foreach (var s in specs) if (s.Key == key) return true;
        return false;
    }
}
