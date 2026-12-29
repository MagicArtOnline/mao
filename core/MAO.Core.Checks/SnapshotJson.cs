using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>Snapshot JSON of DESIGN 10.1 (version 1 and 2). Lives with the checks: MAO.Core has no JSON.</summary>
static class SnapshotJson
{
    static bool TryInt(JsonNode? n, out int value)
    {
        value = 0;
        if (n is not JsonValue v || v.GetValueKind() != JsonValueKind.Number) return false;
        if (v.TryGetValue<int>(out value)) return true;
        value = 0;
        return false;
    }

    /// <summary>Typed observation details of a cell: flat optional keys region, method, valid_for and reason (DESIGN 3.6). Null when none is present; a partial set is malformed.</summary>
    static bool TryMeta(JsonObject c, out ObservationMeta? meta)
    {
        meta = null;
        if (c["method"] is null && c["valid_for"] is null && c["reason"] is null && c["region"] is null) return true;
        if (Str(c["method"]) is not { } method || !TryInt(c["valid_for"], out var valid)) return false;
        var reason = ObservationReason.None;
        if (c["reason"] is not null && (Str(c["reason"]) is not { } rs || !Enum.TryParse(rs, out reason))) return false;
        if (c["region"] is not null && Str(c["region"]) is null) return false;
        meta = new ObservationMeta(Str(c["region"]), method, valid, reason);
        return true;
    }

    static string? Str(JsonNode? n) => n is JsonValue v && v.GetValueKind() == JsonValueKind.String ? v.GetValue<string>() : null;

    /// <summary>Null when the shape is wrong (the caller reports "not restored").</summary>
    public static MagicSnapshot? Parse(JsonNode? node)
    {
        if (node is not JsonObject o) return null;
        if (!TryInt(o["version"], out var version) || !TryInt(o["mana"], out var mana) ||
            !TryInt(o["cast_count"], out var casts) || o["targets"] is not JsonObject to) return null;
        var targets = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var kv in to)
        {
            if (kv.Value is not JsonObject t || !TryInt(t["temperature"], out var temp) ||
                !TryInt(t["heat_capacity"], out var cap) ||
                t["movable"] is not JsonValue mv || mv.GetValueKind() is not (JsonValueKind.True or JsonValueKind.False)) return null;
            targets[kv.Key] = new TargetState(temp, cap, mv.GetValue<bool>());
        }
        if (!TryStates(o["zones"], out var zones) || !TryStates(o["bodies"], out var bodies)) return null;
        if (version is < 2 or > 7) return new MagicSnapshot(version, mana, casts, targets, 0, 1, null, zones, null, bodies);
        if (!TryInt(o["beat"], out var beat) || !TryInt(o["next_instance_id"], out var next)) return null;
        var instances = new List<InstanceInfo>();
        if (o["instances"] is JsonArray ia)
            foreach (var n in ia)
            {
                var inst = ParseInstance(n);
                if (inst is null) return null;
                instances.Add(inst);
            }
        else if (o["instances"] is not null) return null;
        SourceSnapshot? source = null;
        if (o["source"] is not null)
        {
            source = ParseSource(o["source"]);
            if (source is null) return null;
        }
        AbsorptionSnapshot? absorption = null;
        if (o["absorption"] is not null)
        {
            absorption = ParseAbsorption(o["absorption"]);
            if (absorption is null) return null;
        }
        GrowthSnapshot? growth = null;
        if (o["growth"] is not null)
        {
            growth = ParseGrowth(o["growth"]);
            if (growth is null) return null;
        }
        return new MagicSnapshot(version, mana, casts, targets, beat, next, instances, zones, source, bodies, absorption, growth);
    }

    static GrowthSnapshot? ParseGrowth(JsonNode? n)
    {
        if (n is not JsonObject o || o["deeds"] is not JsonObject rows) return null;
        var deeds = new Dictionary<string, Deed>(StringComparer.Ordinal);
        foreach (var kv in rows)
        {
            if (kv.Value is not JsonObject d || !TryInt(d["count"], out var count) || !TryLong(d["when"], out var when) || Str(d["where"]) is not { } where) return null;
            deeds[kv.Key] = new Deed(count, when, where);
        }
        return new GrowthSnapshot(deeds);
    }

    /// <summary>An optional section of changed states (zones, bodies); a missing one is empty, a malformed one is no snapshot.</summary>
    static bool TryStates(JsonNode? section, out Dictionary<string, TargetState> states)
    {
        states = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (section is null) return true;
        if (section is not JsonObject rows) return false;
        foreach (var kv in rows)
        {
            if (kv.Value is not JsonObject t || !TryInt(t["temperature"], out var temp) || !TryInt(t["heat_capacity"], out var cap) ||
                t["movable"] is not JsonValue mv || mv.GetValueKind() is not (JsonValueKind.True or JsonValueKind.False)) return false;
            states[kv.Key] = new TargetState(temp, cap, mv.GetValue<bool>());
        }
        return true;
    }

    static void PutStates(JsonObject into, string section, IReadOnlyDictionary<string, TargetState> states)
    {
        if (states.Count == 0) return;
        var rows = new JsonObject();
        foreach (var kv in states)
            rows[kv.Key] = new JsonObject { ["temperature"] = kv.Value.Temperature, ["heat_capacity"] = kv.Value.HeatCapacity, ["movable"] = kv.Value.Movable };
        into[section] = rows;
    }

    static AbsorptionSnapshot? ParseAbsorption(JsonNode? n)
    {
        if (n is not JsonObject o || o["taken"] is not JsonObject rows || !TryInt(o["remainder"], out var remainder) || !TryInt(o["capacity_gain"], out var gain) ||
            !TryInt(o["progress"], out var progress) || !TryInt(o["calm"], out var calm)) return null;
        var taken = new Dictionary<string, long>(StringComparer.Ordinal);
        foreach (var kv in rows)
        {
            if (!TryLong(kv.Value, out var grains)) return null;
            taken[kv.Key] = grains;
        }
        return new AbsorptionSnapshot(remainder, gain, progress, calm, taken);
    }

    static SourceSnapshot? ParseSource(JsonNode? n)
    {
        if (n is not JsonObject o || o["connections"] is not JsonArray ca || !TryInt(o["cursor"], out var cursor) ||
            !TryLong(o["last_window"], out var window) || !TryLong(o["released"], out var released) ||
            !TryInt(o["used_beat"], out var usedBeat) || !TryLong(o["used_rate"], out var usedRate) ||
            o["alive"] is not JsonValue av || av.GetValueKind() is not (JsonValueKind.True or JsonValueKind.False)) return null;
        var connections = new List<string>();
        foreach (var c in ca)
        {
            if (Str(c) is not { } text) return null;
            connections.Add(text);
        }
        return new SourceSnapshot(connections, cursor, window, av.GetValue<bool>(), released, usedBeat, usedRate);
    }

    static bool TryLong(JsonNode? n, out long value)
    {
        value = 0;
        if (n is not JsonValue v || v.GetValueKind() != JsonValueKind.Number) return false;
        return v.TryGetValue<long>(out value);
    }

    static InstanceInfo? ParseInstance(JsonNode? n)
    {
        if (n is not JsonObject o || !TryInt(o["id"], out var id)) return null;
        InstanceStatus status;
        switch (Str(o["status"]))
        {
            case "active": status = InstanceStatus.Active; break;
            case "dormant": status = InstanceStatus.Dormant; break;
            case "done": status = InstanceStatus.Done; break;
            default: return null;
        }
        var reason = GraphReason.None;
        if (o["reason"] is not null && !Enum.TryParse(Str(o["reason"]), out reason)) return null;
        var graph = GraphJson.Parse(o["graph"]);
        if (graph is null) return null;
        var pending = new List<Delivery>();
        if (o["pending"] is JsonArray pa)
            foreach (var p in pa)
            {
                if (p is not JsonObject po || Str(po["to"]) is not { } to || !TryInt(po["due"], out var due)) return null;
                var left = -1;
                if (po["left"] is not null && !TryInt(po["left"], out left)) return null;
                pending.Add(new Delivery(to, due, left));
            }
        else if (o["pending"] is not null) return null;
        var cells = new List<KeyValuePair<string, CellValue>>();
        if (o["cells"] is JsonObject co)
            foreach (var kv in co)
            {
                if (kv.Value is not JsonObject c || Str(c["band"]) is not { } band || !TryInt(c["lo"], out var lo) ||
                    !TryInt(c["hi"], out var hi) || !TryInt(c["beat"], out var at)) return null;
                if (!TryMeta(c, out var meta)) return null;
                cells.Add(new(kv.Key, new CellValue(band == "absent", band, lo, hi, at, meta)));
            }
        else if (o["cells"] is not null) return null;
        return new InstanceInfo(id, status, reason, Str((o["context"] as JsonObject)?["target"]), graph, pending, cells);
    }

    public static JsonObject ToJson(MagicSnapshot s)
    {
        var targets = new JsonObject();
        foreach (var kv in s.Targets)
            targets[kv.Key] = new JsonObject
            {
                ["temperature"] = kv.Value.Temperature, ["heat_capacity"] = kv.Value.HeatCapacity, ["movable"] = kv.Value.Movable
            };
        var o = new JsonObject { ["version"] = s.Version, ["mana"] = s.Mana, ["cast_count"] = s.CastCount };
        if (s.Source is { } src)
        {
            var conns = new JsonArray();
            foreach (var c in src.Connections) conns.Add(c);
            o["source"] = new JsonObject
            {
                ["connections"] = conns, ["cursor"] = src.Cursor, ["last_window"] = src.LastWindow, ["alive"] = src.Alive,
                ["released"] = src.Released, ["used_beat"] = src.UsedBeat, ["used_rate"] = src.UsedRate
            };
        }
        if (s.Version >= 2)
        {
            o["beat"] = s.Beat;
            o["next_instance_id"] = s.NextInstanceId;
        }
        o["targets"] = targets;
        PutStates(o, "zones", s.Zones);
        PutStates(o, "bodies", s.Bodies);
        if (s.Absorption is { } a)
        {
            var taken = new JsonObject();
            foreach (var kv in a.Taken) taken[kv.Key] = kv.Value;
            o["absorption"] = new JsonObject { ["remainder"] = a.Remainder, ["capacity_gain"] = a.CapacityGain, ["progress"] = a.Progress, ["calm"] = a.Calm, ["taken"] = taken };
        }
        if (s.Growth is { } g)
        {
            var deeds = new JsonObject();
            foreach (var kv in g.Deeds) deeds[kv.Key] = new JsonObject { ["count"] = kv.Value.Count, ["when"] = kv.Value.When, ["where"] = kv.Value.Where };
            o["growth"] = new JsonObject { ["deeds"] = deeds };
        }
        if (s.Version >= 2)
        {
            var ia = new JsonArray();
            foreach (var i in s.Instances ?? Array.Empty<InstanceInfo>())
            {
                var io = new JsonObject { ["id"] = i.Id, ["status"] = i.Status.ToString().ToLowerInvariant() };
                if (i.Status == InstanceStatus.Dormant) io["reason"] = i.DormantReason.ToString();
                io["context"] = new JsonObject { ["target"] = i.TargetId };
                io["graph"] = GraphJson.ToJson(i.Graph);
                var pa = new JsonArray();
                foreach (var d in i.Pending)
                {
                    var dj = new JsonObject { ["to"] = d.To, ["due"] = d.Due };
                    if (d.Left >= 0) dj["left"] = d.Left;
                    pa.Add(dj);
                }
                io["pending"] = pa;
                if (i.Cells.Count > 0)
                {
                    var cj = new JsonObject();
                    foreach (var c in i.Cells)
                    {
                        var cell = new JsonObject { ["band"] = c.Value.Band, ["lo"] = c.Value.Lo, ["hi"] = c.Value.Hi, ["beat"] = c.Value.Beat };
                        if (c.Value.Meta is { } m)
                        {
                            if (m.Region is not null) cell["region"] = m.Region;
                            cell["method"] = m.Method;
                            cell["valid_for"] = m.ValidFor;
                            if (m.Reason != ObservationReason.None) cell["reason"] = m.Reason.ToString();
                        }
                        cj[c.Key] = cell;
                    }
                    io["cells"] = cj;
                }
                ia.Add(io);
            }
            o["instances"] = ia;
        }
        return o;
    }
}
