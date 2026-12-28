using Godot;
using MAO.Core;
using System.Collections.Generic;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>
/// Marshalling for the spell workbench: the document model is MAO.Core's GraphEditor (it holds every rule and is
/// tested headless in MAO.Core.Checks). This class only converts to and from Godot data; it decides nothing.
/// </summary>
public partial class EditorBridge : RefCounted
{
    private readonly GraphEditor _editor = new();

    private static GDictionary Result(GraphEditResult r)
    {
        var d = new GDictionary
        {
            ["ok"] = r.Ok,
            ["reason"] = r.Ok ? "" : r.Reason.ToString(),
            ["where"] = r.Where ?? "",
            ["text"] = r.Text,
        };
        if (r.Id != null) d["id"] = r.Id;
        return d;
    }

    private static Variant ParamOut(object? v) => v switch
    {
        string s => s,
        long l => l,
        bool b => b,
        _ => new Variant()
    };

    public GArray Kinds()
    {
        var kinds = new GArray();
        foreach (var k in EditorCatalog.Kinds())
        {
            var ps = new GArray();
            foreach (var p in k.Params)
            {
                var choices = new GArray();
                foreach (var c in p.Choices) choices.Add(c);
                ps.Add(new GDictionary
                {
                    ["key"] = p.Key,
                    ["type"] = p.Kind.ToString().ToLowerInvariant(),
                    ["choices"] = choices,
                    ["default"] = ParamOut(p.Default),
                });
            }
            kinds.Add(new GDictionary { ["kind"] = k.Kind, ["name"] = k.Name, ["version"] = k.Version, ["flow"] = k.IsFlow, ["params"] = ps });
        }
        return kinds;
    }

    public GArray ExampleNames()
    {
        var a = new GArray();
        foreach (var n in EditorExamples.Names) a.Add(n);
        return a;
    }

    public GDictionary State()
    {
        var nodes = new GArray();
        foreach (var n in _editor.Nodes)
        {
            var ps = new GDictionary();
            foreach (var p in n.Params) ps[p.Key] = ParamOut(p.Value);
            var inputs = new GArray();
            var outputs = new GArray();
            NodeRegistry.SplitKind(n.Kind, out var name, out _);
            if (NodeRegistry.TryGet(name, out var info))
                foreach (var port in info.PortsOf(n.ToCore()))
                {
                    var entry = new GDictionary { ["name"] = port.Name, ["type"] = port.Type.ToString(), ["required"] = port.Required };
                    if (port.IsInput) { entry["source"] = _editor.SourceOf(n.Id + "." + port.Name) ?? ""; inputs.Add(entry); }
                    else outputs.Add(entry);
                }
            var pos = _editor.PositionOf(n.Id);
            nodes.Add(new GDictionary { ["id"] = n.Id, ["kind"] = n.Kind, ["params"] = ps, ["x"] = pos.X, ["y"] = pos.Y, ["inputs"] = inputs, ["outputs"] = outputs,
                ["consumer"] = n.ConsumerId ?? "" });
        }
        var edges = new GArray();
        foreach (var e in _editor.Edges) edges.Add(new GDictionary { ["from"] = e.From, ["to"] = e.To });
        var v = _editor.Validate();
        return new GDictionary
        {
            ["nodes"] = nodes,
            ["edges"] = edges,
            ["order"] = Order(),
            ["fingerprint"] = _editor.SemanticFingerprint(),
            ["can_undo"] = _editor.CanUndo,
            ["can_redo"] = _editor.CanRedo,
            ["validation"] = new GDictionary
            {
                ["ok"] = v.Ok,
                ["reason"] = v.Ok ? "" : v.Reason.ToString(),
                ["where"] = v.Where ?? "",
                ["text"] = GraphEditor.Describe(v),
            },
        };
    }

    /// <summary>The graph in the plain form MagicBridge.CastGraph accepts (and the save file stores).</summary>
    public GDictionary ToGraph()
    {
        var nodes = new GArray();
        // The runtime reads the array order, so the graph is written in the configuration order, not the card order.
        foreach (var core in _editor.ToSpellGraph().Nodes!)
        {
            var n = core!;
            var d = new GDictionary { ["id"] = n.Id, ["kind"] = n.Kind };
            if (n.Params.Count > 0)
            {
                var ps = new GDictionary();
                foreach (var p in n.Params) ps[p.Key] = ParamOut(p.Value);
                d["params"] = ps;
            }
            nodes.Add(d);
        }
        var edges = new GArray();
        foreach (var e in _editor.Edges) edges.Add(new GDictionary { ["from"] = e.From, ["to"] = e.To });
        return new GDictionary { ["schema"] = SpellGraph.CurrentSchema, ["nodes"] = nodes, ["edges"] = edges };
    }

    /// <summary>The configuration order, first served first: [{consumer, node}].</summary>
    public GArray Order()
    {
        var a = new GArray();
        foreach (var (consumer, node) in _editor.ConfigOrder) a.Add(new GDictionary { ["consumer"] = consumer, ["node"] = node });
        return a;
    }

    /// <summary>Version of the saved order (GraphEditor.OrderVersion).</summary>
    public int OrderVersion() => GraphEditor.OrderVersion;

    public GDictionary MoveConsumer(string consumer, int index) => Result(_editor.MoveConsumer(consumer, index));

    /// <summary>id to [x, y].</summary>
    public GDictionary Layout()
    {
        var d = new GDictionary();
        foreach (var n in _editor.Nodes)
        {
            var p = _editor.PositionOf(n.Id);
            d[n.Id] = new GArray { p.X, p.Y };
        }
        return d;
    }

    public GDictionary Load(GDictionary graph, GDictionary layout) => LoadWithOrder(graph, layout, null);

    /// <summary>order null: a save from before the order was saved (migrated from the array order); else [{consumer, node}], malformed entries are a BadOrder.</summary>
    public GDictionary LoadWithOrder(GDictionary graph, GDictionary layout, GArray? order)
    {
        var map = new Dictionary<string, (int X, int Y)>();
        foreach (var key in layout.Keys)
        {
            var v = layout[key];
            if (v.VariantType != Variant.Type.Array) continue;
            var a = v.AsGodotArray();
            if (a.Count == 2 && (a[0].VariantType is Variant.Type.Int or Variant.Type.Float) && (a[1].VariantType is Variant.Type.Int or Variant.Type.Float))
                map[key.AsString()] = ((int)a[0].AsDouble(), (int)a[1].AsDouble());
        }
        List<(string ConsumerId, string NodeId)>? list = null;
        if (order != null)
        {
            list = new List<(string, string)>();
            foreach (var item in order)
            {
                if (item.VariantType != Variant.Type.Dictionary) return Result(new GraphEditResult(GraphReason.BadOrder));
                var d = item.AsGodotDictionary();
                if (!d.ContainsKey("consumer") || !d.ContainsKey("node") || d["consumer"].VariantType != Variant.Type.String || d["node"].VariantType != Variant.Type.String)
                    return Result(new GraphEditResult(GraphReason.BadOrder));
                list.Add((d["consumer"].AsString(), d["node"].AsString()));
            }
        }
        return Result(_editor.Load(MagicBridge.ToGraph(graph), map, list));
    }

    public GDictionary Add(string kind, int x, int y) => Result(_editor.AddNode(kind, x, y));
    public GDictionary Remove(string id) => Result(_editor.RemoveNode(id));
    public GDictionary Move(string id, int x, int y) => Result(_editor.MoveNode(id, x, y));
    public GDictionary Connect(string from, string to) => Result(_editor.Connect(from, to));
    public GDictionary Disconnect(string from, string to) => Result(_editor.Disconnect(from, to));
    public GDictionary SetInput(string input, string source) => Result(_editor.SetInput(input, source == "" ? null : source));

    public GDictionary SetParam(string id, string key, Variant value)
    {
        object? v = value.VariantType switch
        {
            Variant.Type.String => value.AsString(),
            Variant.Type.Bool => value.AsBool(),
            Variant.Type.Int => value.AsInt64(),
            Variant.Type.Float when value.AsDouble() == System.Math.Floor(value.AsDouble()) => (long)value.AsDouble(),
            Variant.Type.Nil => null,
            _ => new object()
        };
        return Result(_editor.SetParam(id, key, v));
    }

    public bool Undo() => _editor.Undo();
    public bool Redo() => _editor.Redo();
    public void New() => _editor.Reset();
    public GDictionary Example(string name) => Result(EditorExamples.Build(_editor, name));
}
