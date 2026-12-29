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
    public int CostOf(string action) => action == "heat" ? MagicModel.HeatCost : MagicModel.PushCost;
    public int GetMana() => _model.Mana;
    public int GetCastCount() => _model.CastCount;
    public bool TrySpend(int amount) => _model.TrySpend(amount);

    /// <summary>Every body of the core's catalogue (DESIGN 3.7), untouched ones included: {id: {temperature, capacity, movable}}.</summary>
    public GDictionary GetTargets()
    {
        var dict = new GDictionary();
        foreach (var body in LabBodies.All)
            if (_model.TryGetTarget(body.Id, out var state)) dict[body.Id] = TargetRow(state);
        return dict;
    }

    /// <summary>One body or thermal zone, in the row shape of GetTargets; an untouched zone too. Empty for an id the core does not know.</summary>
    public GDictionary GetTarget(string id) => _model.TryGetTarget(id, out var state) ? TargetRow(state) : new GDictionary();

    /// <summary>Thermal zones a heat has changed (DESIGN 3.6), same row shape as GetTargets. Empty until one is heated; a body is never in it.</summary>
    public GDictionary GetZones() => TargetRows(_model.Snapshot().Zones);

    private static GDictionary TargetRows(IEnumerable<KeyValuePair<string, TargetState>> states)
    {
        var dict = new GDictionary();
        foreach (var pair in states) dict[pair.Key] = TargetRow(pair.Value);
        return dict;
    }

    private static GDictionary TargetRow(TargetState target) => new()
    {
        ["temperature"] = target.Temperature, ["capacity"] = target.HeatCapacity, ["movable"] = target.Movable
    };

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
                ["code"] = row.Status.ToString(),
                ["cost"] = row.ManaCost
            };
            if (row.HeatEnergy > 0) item["energy"] = row.HeatEnergy;
            if (row.Impulse > 0) item["impulse"] = row.Impulse;
            result.Add(item);
        }
        return result;
    }

    // "status" is the long-standing readable word the parity contract compares, so it does not change. "code" is the stable
    // machine code the game table (scripts/workbench_text.gd) turns into player text: the CastStatus name, never reworded.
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
        CastStatus.ZoneNotAccessible => "not accessible",
        _ => "unknown result"
    };

    /// <summary>
    /// The model's committed state as plain data. With no running spell this is the old version 1 shape, unchanged; otherwise it is
    /// the core snapshot (DESIGN 10.1 version 2, 3, 5, 6 or 7) with the instance list, so a save carries pending ticks, cells and the beat.
    /// </summary>
    public GDictionary Snapshot()
    {
        var s = _model.Snapshot();
        var d = new GDictionary
        {
            ["version"] = s.Version,
            ["mana"] = _model.Mana,
            ["cast_count"] = _model.CastCount,
            ["targets"] = TargetRows(s.Targets)
        };
        if (s.Zones.Count > 0) d["zones"] = TargetRows(s.Zones);
        if (s.Bodies.Count > 0) d["bodies"] = TargetRows(s.Bodies);
        if (s.Version < MagicModel.SnapshotVersion) return d;
        d["beat"] = s.Beat;
        d["next_instance_id"] = s.NextInstanceId;
        var instances = new GArray();
        foreach (var i in s.Instances ?? Array.Empty<InstanceInfo>())
            instances.Add(InstanceToData(i));
        d["instances"] = instances;
        if (s.Absorption is { } absorbed) d["absorption"] = AbsorptionToData(absorbed);
        if (s.Growth is { } grown) d["growth"] = GrowthToData(grown);
        return d;
    }

    private static GDictionary InstanceToData(InstanceInfo i)
    {
        var pending = new GArray();
        foreach (var p in i.Pending)
        {
            var row = new GDictionary { ["to"] = p.To, ["due"] = p.Due };
            if (p.Left >= 0) row["left"] = p.Left;
            pending.Add(row);
        }
        var cells = new GDictionary();
        foreach (var c in i.Cells)
        {
            var cell = new GDictionary { ["band"] = c.Value.Band, ["lo"] = c.Value.Lo, ["hi"] = c.Value.Hi, ["beat"] = c.Value.Beat };
            if (c.Value.Meta is { } m)
            {
                if (m.Region is not null) cell["region"] = m.Region;
                cell["method"] = m.Method;
                cell["valid_for"] = m.ValidFor;
                if (m.Reason != ObservationReason.None) cell["reason"] = m.Reason.ToString();
            }
            cells[c.Key] = cell;
        }
        var d = new GDictionary
        {
            ["id"] = i.Id,
            ["status"] = i.Status.ToString().ToLowerInvariant(),
            ["reason"] = i.Status == InstanceStatus.Dormant ? i.DormantReason.ToString() : "",
            ["context"] = new GDictionary { ["target"] = i.TargetId ?? "" },
            ["graph"] = GraphToData(i.Graph),
            ["pending"] = pending
        };
        if (cells.Count > 0) d["cells"] = cells;
        return d;
    }

    private static GDictionary GraphToData(SpellGraph g)
    {
        var nodes = new GArray();
        foreach (var n in g.Nodes ?? Array.Empty<CoreGraphNode?>())
        {
            var ps = new GDictionary();
            foreach (var kv in n!.Params)
                ps[kv.Key] = kv.Value switch
                {
                    string t => t,
                    bool b => b,
                    int x => (long)x,
                    long x => x,
                    double f => f,
                    _ => default(Variant)
                };
            var node = new GDictionary { ["id"] = n.Id ?? "", ["kind"] = n.Kind ?? "" };
            if (ps.Count > 0) node["params"] = ps;
            nodes.Add(node);
        }
        var edges = new GArray();
        foreach (var e in g.Edges ?? Array.Empty<CoreGraphEdge?>())
            edges.Add(new GDictionary { ["from"] = e!.From ?? "", ["to"] = e.To ?? "" });
        return new GDictionary { ["schema"] = g.Schema ?? "", ["nodes"] = nodes, ["edges"] = edges };
    }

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
            || !ReadInt(data, "cast_count", out int casts) || !data.ContainsKey("targets"))
            return false;
        // The core judges which ids, versions and values each section may hold; zones (DESIGN 3.6) and bodies (3.7) are optional.
        if (!ReadStates(data, "targets", out var targets) || !ReadStates(data, "zones", out var zones) || !ReadStates(data, "bodies", out var bodies)
            || !ReadAbsorption(data, out var absorption) || !ReadGrowth(data, out var growth))
            return false;
        if (version < MagicModel.SnapshotVersion && !data.ContainsKey("beat") && !data.ContainsKey("instances"))
            return _model.TryRestore(new MagicSnapshot(version, mana, casts, targets, 0, 1, null, zones, null, bodies, absorption, growth));
        // Any runtime part is parsed strictly; a version 1 that carries one is handed on so the core refuses it by name.
        if (!ReadInt(data, "beat", out int beat) || !ReadInt(data, "next_instance_id", out int next)
            || !data.ContainsKey("instances") || data["instances"].VariantType != Variant.Type.Array)
            return false;
        var instances = new List<InstanceInfo>();
        // Bound before converting anything: the core refuses more than this too, but only after the whole structure is built.
        var saved = data["instances"].AsGodotArray();
        if (saved.Count > GraphLimits.MaxActiveInstances + GraphLimits.MaxRetainedDone) return false;
        foreach (var item in saved)
        {
            var inst = item.VariantType == Variant.Type.Dictionary ? InstanceFromData(item.AsGodotDictionary()) : null;
            if (inst is null) return false;
            instances.Add(inst);
        }
        return _model.TryRestore(new MagicSnapshot(version, mana, casts, targets, beat, next, instances, zones, null, bodies, absorption, growth));
    }

    /// <summary>A section of saved states, {id: {temperature, capacity, movable}}; a missing one is empty. Bounded before anything is copied.</summary>
    private static bool ReadStates(GDictionary data, string section, out System.Collections.Generic.Dictionary<string, TargetState> states)
    {
        states = new System.Collections.Generic.Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (!data.ContainsKey(section)) return true;
        if (!ReadDict(data, section, out var rows) || rows.Count > LabBodies.All.Count) return false;
        foreach (var key in rows.Keys)
        {
            if (key.VariantType != Variant.Type.String || key.AsString().Length > GraphLimits.MaxTextLength ||
                rows[key].VariantType != Variant.Type.Dictionary) return false;
            var row = rows[key].AsGodotDictionary();
            if (!ReadInt(row, "temperature", out int temperature) || !ReadInt(row, "capacity", out int capacity) ||
                !row.ContainsKey("movable") || row["movable"].VariantType != Variant.Type.Bool) return false;
            states[key.AsString()] = new TargetState(temperature, capacity, row["movable"].AsBool());
        }
        return true;
    }

    /// <summary>A string no longer than the core's text bound (GraphLimits.MaxTextLength); longer text is refused before it is copied into a model.</summary>
    private static bool ReadText(GDictionary dict, string key, out string value)
    {
        if (!ReadString(dict, key, out value)) return false;
        return value.Length <= GraphLimits.MaxTextLength;
    }

    private static bool ReadString(GDictionary dict, string key, out string value)
    {
        value = "";
        if (!dict.ContainsKey(key) || dict[key].VariantType != Variant.Type.String) return false;
        value = dict[key].AsString();
        return true;
    }

    private static bool ReadDict(GDictionary dict, string key, out GDictionary value)
    {
        value = new GDictionary();
        if (!dict.ContainsKey(key) || dict[key].VariantType != Variant.Type.Dictionary) return false;
        value = dict[key].AsGodotDictionary();
        return true;
    }

    private static bool ReadArray(GDictionary dict, string key, out GArray value)
    {
        value = new GArray();
        if (!dict.ContainsKey(key) || dict[key].VariantType != Variant.Type.Array) return false;
        value = dict[key].AsGodotArray();
        return true;
    }

    /// <summary>Strict shape check of one saved instance. Null for anything that is not exactly what Snapshot writes; the core then judges the content.</summary>
    private static InstanceInfo? InstanceFromData(GDictionary d)
    {
        if (!ReadInt(d, "id", out int id) || !ReadText(d, "status", out var statusText) || !ReadText(d, "reason", out var reasonText)
            || !ReadDict(d, "context", out var context) || !ReadText(context, "target", out var target)
            || !ReadDict(d, "graph", out var graphData) || !ReadArray(d, "pending", out var pendingData))
            return null;
        InstanceStatus status;
        switch (statusText)
        {
            case "active": status = InstanceStatus.Active; break;
            case "dormant": status = InstanceStatus.Dormant; break;
            case "done": status = InstanceStatus.Done; break;
            default: return null;
        }
        var reason = GraphReason.None;
        if (reasonText != "" && (!Enum.TryParse(reasonText, out reason) || !Enum.IsDefined(typeof(GraphReason), reason))) return null;
        var graph = GraphFromDataStrict(graphData);
        if (graph is null) return null;
        var pending = new List<Delivery>();
        if (pendingData.Count > GraphLimits.MaxPendingPerInstance) return null;
        foreach (var item in pendingData)
        {
            if (item.VariantType != Variant.Type.Dictionary) return null;
            var p = item.AsGodotDictionary();
            if (!ReadText(p, "to", out var to) || !ReadInt(p, "due", out int due)) return null;
            var left = -1;
            if (p.ContainsKey("left") && !ReadInt(p, "left", out left)) return null;
            pending.Add(new Delivery(to, due, left));
        }
        var cells = new List<KeyValuePair<string, CellValue>>();
        if (d.ContainsKey("cells"))
        {
            if (!ReadDict(d, "cells", out var cellData) || cellData.Count > GraphLimits.MaxCells) return null;
            foreach (var key in cellData.Keys)
            {
                if (key.VariantType != Variant.Type.String || key.AsString().Length > GraphLimits.MaxTextLength || cellData[key].VariantType != Variant.Type.Dictionary) return null;
                var c = cellData[key].AsGodotDictionary();
                if (!ReadText(c, "band", out var band) || !ReadInt(c, "lo", out int lo) || !ReadInt(c, "hi", out int hi) || !ReadInt(c, "beat", out int at))
                    return null;
                // Typed observation details (DESIGN 3.6): all-or-nothing flat keys; the core judges their content.
                ObservationMeta? meta = null;
                if (c.ContainsKey("method") || c.ContainsKey("valid_for") || c.ContainsKey("reason") || c.ContainsKey("region"))
                {
                    var rsn = ObservationReason.None;
                    string? region = null;
                    if (!ReadText(c, "method", out var method) || !ReadInt(c, "valid_for", out int validFor)) return null;
                    if (c.ContainsKey("region") && (!ReadText(c, "region", out var rg))) return null; else if (c.ContainsKey("region")) { ReadText(c, "region", out region); }
                    if (c.ContainsKey("reason") && (!ReadText(c, "reason", out var rs) || !Enum.TryParse(rs, out rsn) || !Enum.IsDefined(typeof(ObservationReason), rsn))) return null;
                    meta = new ObservationMeta(region, method, validFor, rsn);
                }
                cells.Add(new(key.AsString(), new CellValue(band == "absent", band, lo, hi, at, meta)));
            }
        }
        return new InstanceInfo(id, status, reason, target, graph, pending, cells);
    }

    /// <summary>Like ToGraph, but a graph that is not exactly the saved shape (a non-dictionary node, a non-scalar param) is refused instead of passed on.</summary>
    private static SpellGraph? GraphFromDataStrict(GDictionary d)
    {
        if (!ReadText(d, "schema", out _) || !ReadArray(d, "nodes", out var nodes) || !ReadArray(d, "edges", out var edges)) return null;
        // The core's size bounds, applied to the raw arrays first so a hostile document is never materialised as a graph.
        if (nodes.Count > GraphLimits.MaxNodes || edges.Count > GraphLimits.MaxEdges) return null;
        foreach (var item in nodes)
        {
            if (item.VariantType != Variant.Type.Dictionary) return null;
            var n = item.AsGodotDictionary();
            if (!ReadText(n, "id", out _) || !ReadText(n, "kind", out _)) return null;
            if (n.ContainsKey("params"))
            {
                if (!ReadDict(n, "params", out var ps) || ps.Count > GraphLimits.MaxParamsPerNode) return null;
                foreach (var key in ps.Keys)
                    if (key.VariantType != Variant.Type.String || key.AsString().Length > GraphLimits.MaxTextLength ||
                        ps[key].VariantType is not (Variant.Type.String or Variant.Type.Bool or Variant.Type.Int or Variant.Type.Float) ||
                        (ps[key].VariantType == Variant.Type.String && ps[key].AsString().Length > GraphLimits.MaxTextLength))
                        return null;
            }
        }
        foreach (var item in edges)
        {
            if (item.VariantType != Variant.Type.Dictionary) return null;
            var e = item.AsGodotDictionary();
            if (!ReadText(e, "from", out _) || !ReadText(e, "to", out _)) return null;
        }
        return ToGraph(d);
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

    /// <summary>Saved-state view of every instance that is not done, for the workbench after a load: {id, status, target, reason, pending}. Read-only.</summary>
    public GArray Instances()
    {
        var list = new GArray();
        foreach (var i in _model.Instances())
        {
            if (i.Status == InstanceStatus.Done) continue;
            list.Add(new GDictionary
            {
                ["id"] = i.Id,
                ["status"] = i.Status.ToString().ToLowerInvariant(),
                ["target"] = i.TargetId ?? "",
                ["reason"] = i.Status == InstanceStatus.Dormant ? i.DormantReason.ToString() : "",
                ["pending"] = i.Pending.Count
            });
        }
        return list;
    }

    /// <summary>
    /// What the active instances are waiting for, for display: {instance, target, beats_left, repeats_left} per pending delivery.
    /// beats_left counts from the current beat; repeats_left is the wait@2 firings still to come after this one, or -1 for a step that
    /// happens once. A read-only projection of MagicModel.Instances: nothing is scheduled, reserved or changed.
    /// </summary>
    public GArray Waits()
    {
        var list = new GArray();
        foreach (var i in _model.Instances())
        {
            if (i.Status != InstanceStatus.Active) continue;
            foreach (var p in i.Pending)
                list.Add(new GDictionary { ["instance"] = i.Id, ["target"] = i.TargetId ?? "", ["beats_left"] = p.Due - _model.Beat, ["repeats_left"] = p.Left });
        }
        return list;
    }

    /// <summary>
    /// For display: which target each read, heat and push of an instance's own graph names ({node: target}), because a result row
    /// names only its node. Read-only; empty for an instance the model no longer holds.
    /// </summary>
    public GDictionary NodeTargets(int instance)
    {
        var d = new GDictionary();
        foreach (var i in _model.Instances())
        {
            if (i.Id != instance) continue;
            var finds = new Dictionary<string, string>(StringComparer.Ordinal);
            var acts = new HashSet<string>(StringComparer.Ordinal);
            foreach (var n in i.Graph.Nodes ?? Array.Empty<CoreGraphNode?>())
            {
                if (n?.Id is null) continue;
                var name = (n.Kind ?? "").Split('@')[0];
                if (name == "find") finds[n.Id] = n.Params.TryGetValue("id", out var id) && id is string named ? named : i.TargetId ?? "";
                else if (name is "read" or "heat" or "push") acts.Add(n.Id);
            }
            foreach (var e in i.Graph.Edges ?? Array.Empty<CoreGraphEdge?>())
            {
                var to = (e?.To ?? "").Split('.');
                if (to.Length == 2 && to[1] == "target" && acts.Contains(to[0]) && finds.TryGetValue((e!.From ?? "").Split('.')[0], out var target)) d[to[0]] = target;
            }
        }
        return d;
    }

    /// <summary>Spawn a graph. Returns {accepted, reason, instance, rows, decisions, reads}.</summary>
    public GDictionary CastGraph(GDictionary graph, string target, bool contact, bool reactionValid)
    {
        var result = _model.Spawn(ToGraph(graph), target, new Env(contact, reactionValid));
        var d = TraceToDictionary(result.Trace);
        var graphInfo = result.Accepted ? ProjectionContext(result.InstanceId) : null;
        d["entries"] = Entries(result.Trace, result.InstanceId, graphInfo, _model.Beat);
        d["accepted"] = result.Accepted;
        d["instance"] = result.InstanceId;
        d["reason"] = result.Status == CastStatus.GraphInvalid ? result.Reason.ToString() : result.Accepted ? "" : result.Status.ToString();
        return d;
    }

    /// <summary>The world reaches this beat; the adapter supplies contact and anchor validity for it. Boundaries are passed one at a time: a jump is refused and changes nothing.</summary>
    public GDictionary Advance(int beat, bool contact, bool reactionValid)
    {
        // Rows carry no instance yet, so the safe projection is attributed to the one running instance, or to none when
        // several run (an unattributed entry says so with instance 0 rather than guessing).
        var only = 0;
        foreach (var i in _model.Instances())
            if (i.Status == InstanceStatus.Active) { only = only == 0 ? i.Id : -1; }
        var recipe = only > 0 ? ProjectionContext(only) : null;
        var trace = _model.Advance(beat, new Env(contact, reactionValid));
        var d = TraceToDictionary(trace);
        // The core's verdict on the call (D147): Advanced, NotForward, NotConsecutive or BeyondLimit. Anything but Advanced changed nothing.
        d["advance"] = trace.Status.ToString();
        d["entries"] = Entries(trace, only > 0 ? only : 0, recipe, beat);
        return d;
    }

    private string? ProjectionContext(int instance)
    {
        foreach (var i in _model.Instances()) if (i.Id == instance) return GraphIdentity.Fingerprint(i.Graph);
        return null;
    }

    /// <summary>The safe trace projection (core TraceProjection): per entry instance, recipe version, beat, sequence, node, kind, state and only the fields the viewer may see.</summary>
    private static GArray Entries(GraphTrace trace, int instance, string? recipe, int beat)
    {
        var list = new GArray();
        foreach (var e in TraceProjection.Project(trace, new TraceContext(instance, recipe ?? "", beat, TraceDisclosure.Full)))
        {
            var fields = new GDictionary();
            foreach (var kv in e.Fields) fields[kv.Key] = kv.Value;
            list.Add(new GDictionary
            {
                ["instance"] = e.Instance, ["recipe"] = e.RecipeVersion, ["beat"] = e.Boundary, ["sequence"] = e.Sequence,
                ["node"] = e.Node, ["kind"] = e.Kind.ToString().ToLowerInvariant(), ["state"] = e.State, ["fields"] = fields
            });
        }
        return list;
    }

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
                ["code"] = r.Status.ToString(),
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
        {
            var read = new GDictionary { ["node"] = x.Node, ["target"] = x.Target ?? "", ["absent"] = x.Absent, ["band"] = x.Band, ["lo"] = x.Lo, ["hi"] = x.Hi };
            // A typed observation (read@2, recall@2) also says where, how, when, for how long, and why it is unknown (D145). A legacy read keeps its old keys.
            if (x.Typed is { } t)
            {
                read["region"] = t.Region ?? "";
                read["method"] = t.Method;
                read["sampled_at"] = x.SampledAt;
                read["valid_for"] = t.ValidFor;
                read["reason"] = t.Reason == ObservationReason.None ? "" : t.Reason.ToString();
                read["because"] = t.Reason == ObservationReason.None ? "" : TraceProjection.UnknownBecause(t.Reason);
            }
            reads.Add(read);
        }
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
