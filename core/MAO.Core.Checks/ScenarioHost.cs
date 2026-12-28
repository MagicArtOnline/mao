using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>Adapter between the scenario runner (JSON) and MAO.Core.</summary>
sealed class ScenarioHost
{
    static readonly string[] Bodies = { "amber", "slate", "bench" };
    MagicModel _model = new();
    SchedulerProfile _profile = SchedulerProfile.LegacySameBoundary;
    SourceProfile _source = SourceProfile.Pool;
    bool _hideSource;
    readonly Dictionary<string, MagicSnapshot> _named = new();
    readonly JsonArray _results = new();
    readonly JsonArray _decisions = new();

    /// <summary>Starting state: mana, cast_count, beat and body temperatures, installed through the public restore path.</summary>
    public void Reset(JsonNode? initial, string? scheduler = null, string? source = null, bool hideSource = false)
    {
        _source = source switch
        {
            null or "pool" => SourceProfile.Pool,
            "ledger/unbound" => SourceProfile.LedgerUnbound,
            "ledger/paced" => SourceProfile.LedgerPaced,
            "ledger/narrow" => SourceProfile.LedgerNarrow,
            _ => throw new InvalidOperationException("unknown source profile " + source)
        };
        _hideSource = hideSource;
        _profile = scheduler switch
        {
            null or "legacy/0" => SchedulerProfile.LegacySameBoundary,
            "boundary/1" => SchedulerProfile.Boundary1,
            _ => throw new InvalidOperationException("unknown scheduler profile " + scheduler)
        };
        _model = new MagicModel(_profile, _source);
        if (initial is not JsonObject o || o.Count == 0) return;
        var snap = _model.Snapshot();
        var targets = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var kv in snap.Targets)
        {
            var temp = o["targets"]?[kv.Key]?["temperature"]?.GetValue<int>() ?? kv.Value.Temperature;
            targets[kv.Key] = new TargetState(temp, kv.Value.HeatCapacity, kv.Value.Movable);
        }
        var mana = o["mana"]?.GetValue<int>() ?? snap.Mana;
        var count = o["cast_count"]?.GetValue<int>() ?? snap.CastCount;
        var beat = o["beat"]?.GetValue<int>() ?? 0;
        var zones = ZonesOf(o["zones"], snap.Zones);
        var start = zones.Count > 0
            ? new MagicSnapshot(MagicModel.SnapshotVersion3, mana, count, targets, beat, 1, Array.Empty<InstanceInfo>(), zones)
            : beat == 0
            ? new MagicSnapshot(1, mana, count, targets)
            : new MagicSnapshot(MagicModel.SnapshotVersion, mana, count, targets, beat, 1, Array.Empty<InstanceInfo>());
        if (!_model.TryRestore(start))
            throw new InvalidOperationException("scenario initial state refused by TryRestore");
    }

    /// <summary>Zone temperatures a scenario sets (`zones.&lt;id&gt;.temperature`), on top of those already changed. A zone keeps its lab capacity.</summary>
    static Dictionary<string, TargetState> ZonesOf(JsonNode? set, IReadOnlyDictionary<string, TargetState> current)
    {
        var zones = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var kv in current) zones[kv.Key] = kv.Value;
        if (set is JsonObject so)
            foreach (var kv in so)
            {
                var cap = zones.TryGetValue(kv.Key, out var old) ? old.HeatCapacity : kv.Key switch
                {
                    "potside" => Tunables.PotSideHeatCapacity, "potbase" => Tunables.PotBaseHeatCapacity, _ => Tunables.WaterHeatCapacity
                };
                zones[kv.Key] = new TargetState(kv.Value!["temperature"]!.GetValue<int>(), cap, false);
            }
        return zones;
    }

    public void BeginStep() { _results.Clear(); _decisions.Clear(); _reads.Clear(); }

    readonly JsonArray _reads = new();

    void Record(GraphTrace trace)
    {
        foreach (var r in trace.Reads)
        {
            if (r.Typed is not { } t) continue; // legacy reads are not part of the scenario expectations
            var o = new JsonObject { ["node"] = r.Node };
            if (r.Target is not null) o["target"] = r.Target;
            o["known"] = !r.Absent;
            if (!r.Absent) { o["band"] = r.Band; o["lo"] = r.Lo; o["hi"] = r.Hi; }
            if (t.Region is not null) o["region"] = t.Region;
            o["method"] = t.Method; o["sampled_at"] = r.SampledAt; o["valid_for"] = t.ValidFor;
            if (t.Reason != ObservationReason.None) o["reason"] = t.Reason.ToString();
            _reads.Add(o);
        }
        foreach (var d in trace.Decisions)
            _decisions.Add(new JsonObject { ["node"] = d.Node, ["decision"] = d.Decision.ToString().ToLowerInvariant() });
        foreach (var r in trace.Rows)
        {
            var row = new JsonObject { ["node"] = r.Node, ["status"] = r.Status.ToString() };
            if (r.Status == CastStatus.GraphInvalid) row["reason"] = r.Reason.ToString();
            if (r.Node is not null) row["cost"] = r.ManaCost;
            if (r.Status == CastStatus.Applied && r.Action == SpellAction.Heat) row["heat_energy"] = r.HeatEnergy;
            if (r.Status == CastStatus.Applied && r.Action == SpellAction.Push) row["impulse"] = (double)r.Impulse;
            _results.Add(row);
        }
    }

    public JsonNode StepState()
    {
        var targets = new JsonObject();
        foreach (var id in Bodies) { _model.TryGetTarget(id, out var t); targets[id] = t.Temperature; }
        var instances = new JsonArray();
        foreach (var i in _model.Instances())
        {
            var o = new JsonObject { ["id"] = i.Id, ["status"] = i.Status.ToString().ToLowerInvariant() };
            if (i.Status == InstanceStatus.Dormant) o["reason"] = i.DormantReason.ToString();
            if (i.Status == InstanceStatus.Active)
            {
                var pending = new JsonArray();
                foreach (var p in i.Pending)
                {
                    var po = new JsonObject { ["to"] = p.To, ["due"] = p.Due };
                    if (p.Left >= 0) po["left"] = p.Left;
                    pending.Add(po);
                }
                o["pending"] = pending;
                if (i.Cells.Count > 0)
                {
                    var cells = new JsonObject();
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
                        cells[c.Key] = cell;
                    }
                    o["cells"] = cells;
                }
            }
            instances.Add(o);
        }
        var state = new JsonObject
        {
            ["results"] = _results.DeepClone(),
            ["mana"] = _model.Mana,
            ["cast_count"] = _model.CastCount,
            ["beat"] = _model.Beat,
            ["targets"] = targets,
            ["instances"] = instances
        };
        // A step without `when` decisions leaves the key out of the expectation; an empty list must match that.
        if (_decisions.Count > 0) state["decisions"] = _decisions.DeepClone();
        if (_source != SourceProfile.Pool && !_hideSource)
        {
            var src = _model.Snapshot().Source!;
            var connections = new JsonArray();
            foreach (var c in src.Connections) connections.Add(c);
            state["source"] = new JsonObject
            {
                ["connections"] = connections,
                ["next"] = src.Connections[src.Cursor],
                ["window"] = src.LastWindow < 0 ? null : new JsonArray((int)(src.LastWindow / Tunables.SourceWindowsPerBeat), (int)(src.LastWindow % Tunables.SourceWindowsPerBeat)),
                ["released"] = src.Released,
                ["alive"] = src.Alive
            };
        }
        // Typed reads and changed thermal zones are in the expectation only when there are any (DESIGN 3.6); older scenarios omit both.
        if (_reads.Count > 0) state["reads"] = _reads.DeepClone();
        var zs = _model.Snapshot().Zones;
        if (zs.Count > 0)
        {
            var zones = new JsonObject();
            foreach (var kv in zs.OrderBy(k => k.Key, StringComparer.Ordinal)) zones[kv.Key] = kv.Value.Temperature;
            state["zones"] = zones;
        }
        return state;
    }

    public JsonNode Cast(JsonNode graph, string? target, bool contact, bool reaction, SourceLoss loss = SourceLoss.None)
    {
        var result = _model.Spawn(GraphJson.Parse(graph), target, new Env(contact, reaction, loss));
        Record(result.Trace);
        var o = new JsonObject { ["accepted"] = result.Accepted };
        if (result.Accepted) o["instance"] = result.InstanceId;
        else o["reason"] = result.Status == CastStatus.GraphInvalid ? result.Reason.ToString() : result.Status.ToString();
        if (result.RejectedBranches.Count > 0)
        {
            var rejected = new JsonArray();
            foreach (var id in result.RejectedBranches) rejected.Add(id);
            o["rejected_branches"] = rejected;
        }
        return o;
    }

    public JsonNode Advance(int beat, bool contact, bool reaction, SourceLoss loss = SourceLoss.None)
    {
        var trace = _model.Advance(beat, new Env(contact, reaction, loss));
        Record(trace);
        return new JsonObject { ["advance"] = trace.Status.ToString() };
    }

    public JsonNode TakeSnapshot(string name)
    {
        _named[name] = _model.Snapshot();
        return new JsonObject();
    }

    /// <summary>
    /// Stands in for the world outside the core (heat loss, mana refill): rewrites body temperatures and mana of
    /// the live model through the public snapshot/restore path, leaving beat, counters and instances as they are.
    /// </summary>
    public JsonNode World(JsonNode op)
    {
        var snap = _model.Snapshot();
        var targets = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        foreach (var kv in snap.Targets)
        {
            var temp = op["targets"]?[kv.Key]?["temperature"]?.GetValue<int>() ?? kv.Value.Temperature;
            targets[kv.Key] = new TargetState(temp, kv.Value.HeatCapacity, kv.Value.Movable);
        }
        var mana = op["mana"]?.GetValue<int>() ?? snap.Mana;
        var zones = ZonesOf(op["zones"], snap.Zones);
        var next = new MagicSnapshot(zones.Count > 0 ? MagicModel.SnapshotVersion3 : snap.Version, mana, snap.CastCount, targets, snap.Beat,
            snap.NextInstanceId, snap.Instances, zones, snap.Source);
        if (!_model.TryRestore(next)) throw new InvalidOperationException("world op refused by TryRestore");
        return new JsonObject();
    }

    public JsonNode NewModel() { _model = new MagicModel(_profile, _source); return new JsonObject(); }

    public JsonNode RestoreNamed(string name) => new JsonObject { ["restored"] = _model.TryRestore(_named[name]) };

    public JsonNode Restore(JsonNode snapshot)
    {
        var parsed = SnapshotJson.Parse(snapshot);
        return new JsonObject { ["restored"] = parsed is not null && _model.TryRestore(parsed) };
    }
}
