using Godot;
using MAO.Core;
using System;
using System.Collections.Generic;
using CoreGraphNode = MAO.Core.GraphNode;
using CoreGraphEdge = MAO.Core.GraphEdge;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>Candidate Godot cross-language adapter, not part of the simulation core.</summary>
public partial class MagicBridge : RefCounted
{
    private readonly MagicModel _model = new();

    public string BackendName() => "CSharp";
    public int MaxMana() => MagicModel.MaxMana;
    public int GetMana() => _model.Mana;
    public int GetCastCount() => _model.CastCount;
    public bool TrySpend(int amount) => _model.TrySpend(amount);

    public GDictionary GetTargets()
    {
        var dict = new GDictionary();
        foreach (var pair in _model.Snapshot().Targets)
        {
            var target = pair.Value;
            dict[pair.Key] = new GDictionary
            {
                ["temperature"] = target.Temperature,
                ["capacity"] = target.HeatCapacity,
                ["movable"] = target.Movable
            };
        }
        return dict;
    }

    public GArray Cast(GArray actions, string target, bool contact, bool reactionValid)
    {
        if (actions.Count < 1 || actions.Count > 2)
            return new GArray { new GDictionary { ["action"] = "recipe", ["status"] = "invalid recipe", ["cost"] = 0 } };

        var parsed = new SpellAction[actions.Count];
        for (var i = 0; i < actions.Count; i++)
        {
            parsed[i] = actions[i].VariantType == Variant.Type.String
                ? actions[i].AsString() switch { "heat" => SpellAction.Heat, "push" => SpellAction.Push, _ => SpellAction.Unknown }
                : SpellAction.Unknown;
        }

        var result = new GArray();
        var rows = _model.Cast(parsed, target, contact, reactionValid);
        for (var i = 0; i < rows.Count; i++)
        {
            var row = rows[i];
            // Echo the caller's own action value (as the GDScript model does), so an unknown
            // action is reported by name instead of the typed core's anonymous "Unknown".
            var item = new GDictionary
            {
                ["action"] = row.Status is CastStatus.InvalidRecipe or CastStatus.CounterLimit ? "recipe" : actions[i],
                ["status"] = StatusText(row.Status),
                ["cost"] = row.ManaCost
            };
            if (row.HeatEnergy > 0) item["energy"] = row.HeatEnergy;
            if (row.Impulse > 0) item["impulse"] = row.Impulse;
            result.Add(item);
        }
        return result;
    }

    private static string StatusText(CastStatus status) => status switch
    {
        CastStatus.Applied => "ok",
        CastStatus.InvalidRecipe => "invalid recipe",
        CastStatus.UnknownAction => "unknown action",
        CastStatus.NoTarget => "no target",
        CastStatus.OutOfContact => "out of contact",
        CastStatus.InvalidMovementOrReaction => "no valid movement/reaction",
        CastStatus.ThermalLimit => "thermal limit",
        CastStatus.InsufficientMana => "insufficient mana",
        CastStatus.CounterLimit => "cast counter limit",
        CastStatus.GraphInvalid => "graph invalid",
        CastStatus.TooManyInstances => "too many instances",
        CastStatus.MemoryConflict => "memory conflict",
        _ => "unknown result"
    };

    public GDictionary Snapshot() => new()
    {
        ["version"] = MagicModel.Version,
        ["mana"] = _model.Mana,
        ["cast_count"] = _model.CastCount,
        ["targets"] = GetTargets()
    };

    private static bool ReadInt(GDictionary dict, string key, out int value)
    {
        value = 0;
        if (!dict.ContainsKey(key) || dict[key].VariantType != Variant.Type.Int) return false;
        long raw = dict[key].AsInt64();
        if (raw < int.MinValue || raw > int.MaxValue) return false;
        value = (int)raw;
        return true;
    }

    public bool Restore(GDictionary data)
    {
        if (!ReadInt(data, "version", out int version) || !ReadInt(data, "mana", out int mana)
            || !ReadInt(data, "cast_count", out int casts) || !data.ContainsKey("targets")
            || data["targets"].VariantType != Variant.Type.Dictionary)
            return false;
        var input = data["targets"].AsGodotDictionary();
        var targets = new System.Collections.Generic.Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (input.Count != 3) return false;
        foreach (var id in new[] { "amber", "slate", "bench" })
        {
            if (!input.ContainsKey(id) || input[id].VariantType != Variant.Type.Dictionary) return false;
            var row = input[id].AsGodotDictionary();
            if (!ReadInt(row, "temperature", out int temp) || !ReadInt(row, "capacity", out int capacity)
                || !row.ContainsKey("movable") || row["movable"].VariantType != Variant.Type.Bool)
                return false;
            targets[id] = new TargetState(temp, capacity, row["movable"].AsBool());
        }
        return _model.TryRestore(new MagicSnapshot(version, mana, casts, targets));
    }

    // ---- Magic Graph v1 (docs/magic-graph). Additive: Cast above stays the legacy compatibility path. ----
    // The graph arrives as plain Godot data (Dictionary/Array/String/int), for example from Json.parse_string in
    // GDScript, so MAO.Core and this bridge need no JSON library. Numbers that arrive as integral floats are
    // read as integers; any other shape is handed to the core's validator, which names the reason.

    public int GetBeat() => _model.Beat;

    /// <summary>Instances that are still running (for the workbench: when to stop the beat clock). Read-only query of MagicModel.Instances.</summary>
    public int ActiveInstances()
    {
        var n = 0;
        foreach (var i in _model.Instances()) if (i.Status == InstanceStatus.Active) n++;
        return n;
    }

    /// <summary>Spawn a graph. Returns {accepted, reason, instance, rows, decisions, reads}.</summary>
    public GDictionary CastGraph(GDictionary graph, string target, bool contact, bool reactionValid)
    {
        var result = _model.Spawn(ToGraph(graph), target, new Env(contact, reactionValid));
        var d = TraceToDictionary(result.Trace);
        d["accepted"] = result.Accepted;
        d["instance"] = result.InstanceId;
        d["reason"] = result.Status == CastStatus.GraphInvalid ? result.Reason.ToString() : result.Accepted ? "" : result.Status.ToString();
        return d;
    }

    /// <summary>The world reaches this beat; the adapter supplies contact and anchor validity for it.</summary>
    public GDictionary Advance(int beat, bool contact, bool reactionValid) =>
        TraceToDictionary(_model.Advance(beat, new Env(contact, reactionValid)));

    private static GDictionary TraceToDictionary(GraphTrace trace)
    {
        var rows = new GArray();
        foreach (var r in trace.Rows)
        {
            var row = new GDictionary
            {
                ["node"] = r.Node ?? "",
                ["action"] = r.Action switch { SpellAction.Heat => "heat", SpellAction.Push => "push", SpellAction.Remember => "remember", _ => "" },
                ["status"] = StatusText(r.Status),
                ["cost"] = r.ManaCost,
                ["reason"] = r.Reason == GraphReason.None ? "" : r.Reason.ToString()
            };
            if (r.HeatEnergy > 0) row["energy"] = r.HeatEnergy;
            if (r.Impulse > 0) row["impulse"] = r.Impulse;
            rows.Add(row);
        }
        var decisions = new GArray();
        foreach (var x in trace.Decisions)
            decisions.Add(new GDictionary { ["node"] = x.Node, ["decision"] = x.Decision.ToString().ToLowerInvariant() });
        var reads = new GArray();
        foreach (var x in trace.Reads)
            reads.Add(new GDictionary { ["node"] = x.Node, ["target"] = x.Target ?? "", ["absent"] = x.Absent, ["band"] = x.Band, ["lo"] = x.Lo, ["hi"] = x.Hi });
        return new GDictionary { ["rows"] = rows, ["decisions"] = decisions, ["reads"] = reads };
    }

    private static string? AsString(Variant v) => v.VariantType == Variant.Type.String ? v.AsString() : null;

    internal static SpellGraph ToGraph(GDictionary d)
    {
        List<CoreGraphNode?>? nodes = null;
        if (d.ContainsKey("nodes") && d["nodes"].VariantType == Variant.Type.Array)
        {
            nodes = new List<CoreGraphNode?>();
            foreach (var item in d["nodes"].AsGodotArray())
            {
                if (item.VariantType != Variant.Type.Dictionary) { nodes.Add(null); continue; }
                var n = item.AsGodotDictionary();
                var ps = new Dictionary<string, object?>(StringComparer.Ordinal);
                if (n.ContainsKey("params") && n["params"].VariantType == Variant.Type.Dictionary)
                    foreach (var key in n["params"].AsGodotDictionary().Keys)
                        ps[key.AsString()] = ToParam(n["params"].AsGodotDictionary()[key]);
                nodes.Add(new CoreGraphNode(n.ContainsKey("id") ? AsString(n["id"]) : null, n.ContainsKey("kind") ? AsString(n["kind"]) : null, ps));
            }
        }
        List<CoreGraphEdge?>? edges = null;
        if (d.ContainsKey("edges") && d["edges"].VariantType == Variant.Type.Array)
        {
            edges = new List<CoreGraphEdge?>();
            foreach (var item in d["edges"].AsGodotArray())
            {
                if (item.VariantType != Variant.Type.Dictionary) { edges.Add(null); continue; }
                var e = item.AsGodotDictionary();
                edges.Add(new CoreGraphEdge(e.ContainsKey("from") ? AsString(e["from"]) : null, e.ContainsKey("to") ? AsString(e["to"]) : null));
            }
        }
        return new SpellGraph(d.ContainsKey("schema") ? AsString(d["schema"]) : null, nodes, edges);
    }

    private static object? ToParam(Variant v)
    {
        switch (v.VariantType)
        {
            case Variant.Type.String: return v.AsString();
            case Variant.Type.Bool: return v.AsBool();
            case Variant.Type.Int: return v.AsInt64();
            case Variant.Type.Float:
                var f = v.AsDouble();
                return f == Math.Floor(f) && Math.Abs(f) < 1e15 ? (object)(long)f : f;
            default: return new object();
        }
    }
}
