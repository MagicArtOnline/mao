// Runs scenarios.json against MAO.Core and writes the same normalized JSON as
// godot/runner.gd. Usage: dotnet run --project Parity.CSharp -- <scenarios.json> <out.json>
using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

if (args.Length != 2) { Console.Error.WriteLine("usage: Parity.CSharp <scenarios.json> <out.json>"); return 2; }
var doc = JsonNode.Parse(File.ReadAllText(args[0]))!;
var scenarios = new JsonObject();
foreach (var sc in doc["scenarios"]!.AsArray())
    scenarios[sc!["name"]!.GetValue<string>()] = Run(sc!);
var root = new JsonObject { ["backend"] = "MAO.Core", ["scenarios"] = scenarios };
File.WriteAllText(args[1], root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
return 0;

static string StatusText(CastStatus s) => s switch
{
    // Same strings as game/adapters/MagicBridge.cs and the GDScript model.
    CastStatus.Applied => "ok",
    CastStatus.InvalidRecipe => "invalid recipe",
    CastStatus.UnknownAction => "unknown action",
    CastStatus.NoTarget => "no target",
    CastStatus.OutOfContact => "out of contact",
    CastStatus.InvalidMovementOrReaction => "no valid movement/reaction",
    CastStatus.ThermalLimit => "thermal limit",
    CastStatus.InsufficientMana => "insufficient mana",
    CastStatus.CounterLimit => "cast counter limit",
    CastStatus.ZoneNotAccessible => "not accessible",
    _ => "unknown result"
};

static JsonNode State(MagicModel m)
{
    var snap = m.Snapshot();
    var targets = new JsonObject();
    foreach (var p in snap.Targets)
        targets[p.Key] = new JsonObject { ["temperature"] = p.Value.Temperature, ["capacity"] = p.Value.HeatCapacity, ["movable"] = p.Value.Movable };
    var state = new JsonObject { ["version"] = snap.Version, ["mana"] = snap.Mana, ["cast_count"] = snap.CastCount, ["targets"] = targets };
    if (snap.Zones.Count > 0)
    {
        var zones = new JsonObject();
        foreach (var p in snap.Zones.OrderBy(p => p.Key, StringComparer.Ordinal))
            zones[p.Key] = new JsonObject { ["temperature"] = p.Value.Temperature, ["capacity"] = p.Value.HeatCapacity, ["movable"] = p.Value.Movable };
        state["zones"] = zones;
    }
    return state;
}

static JsonArray Cast(MagicModel m, JsonNode step)
{
    var inputs = step["actions"]!.AsArray().Select(n => n).ToList();
    var actions = inputs.Select(n =>
        n is JsonValue v && v.TryGetValue<string>(out var s)
            ? (s == "heat" ? SpellAction.Heat : s == "push" ? SpellAction.Push : SpellAction.Unknown)
            : SpellAction.Unknown).ToList();
    var reaction = step["reaction_valid"]?.GetValue<bool>() ?? true;
    var rows = new JsonArray();
    var results = m.Cast(actions, step["target"]!.GetValue<string>(), step["contact"]!.GetValue<bool>(), reaction);
    for (var i = 0; i < results.Count; i++)
    {
        var r = results[i];
        // The model has no action names, so echo the scenario's own, as the GDScript rows do.
        JsonNode? name = r.Status is CastStatus.InvalidRecipe or CastStatus.CounterLimit ? JsonValue.Create("recipe")
            : inputs[i]?.DeepClone();
        var row = new JsonObject { ["action"] = name, ["status"] = StatusText(r.Status), ["cost"] = r.ManaCost };
        if (r.HeatEnergy > 0) row["energy"] = r.HeatEnergy;
        if (r.Impulse > 0) row["impulse"] = r.Impulse;
        rows.Add(row);
    }
    return rows;
}

// Strict decode, same rules as MagicBridge.Restore: real integers only, exact target set.
static bool TryInt(JsonNode? n, out int value)
{
    value = 0;
    if (n is not JsonValue v) return false;
    // Nodes parsed from text hold a JsonElement; nodes we built ourselves hold CLR values.
    if (v.TryGetValue<int>(out value) && v.GetValueKind() == JsonValueKind.Number) return true;
    if (v.TryGetValue<JsonElement>(out var e) && e.ValueKind == JsonValueKind.Number
        && e.TryGetInt64(out var l) && l >= int.MinValue && l <= int.MaxValue) { value = (int)l; return true; }
    value = 0;
    return false;
}

static bool Restore(MagicModel m, JsonNode data)
{
    if (data is not JsonObject o) return false;
    if (!TryInt(o["version"], out var version) || !TryInt(o["mana"], out var mana) || !TryInt(o["cast_count"], out var casts)
        || o["targets"] is not JsonObject input || input.Count != 3) return false;
    var targets = new Dictionary<string, TargetState>(StringComparer.Ordinal);
    foreach (var id in new[] { "amber", "slate", "bench" })
    {
        if (input[id] is not JsonObject row || !TryInt(row["temperature"], out var temp) || !TryInt(row["capacity"], out var cap)
            || row["movable"] is not JsonValue mv || !mv.TryGetValue<bool>(out var movable)) return false;
        targets[id] = new TargetState(temp, cap, movable);
    }
    return m.TryRestore(new MagicSnapshot(version, mana, casts, targets));
}

static JsonNode? DecodeScenarioValue(JsonNode? n)
{
    // {"$float": x} marks a real float; the strict decode above rejects it as a non-integer.
    if (n is JsonObject o && o.Count == 1 && o.ContainsKey("$float")) return JsonValue.Create(0.5);
    return n?.DeepClone();
}

static (JsonObject parent, string key) Walk(JsonObject root, string path, bool create)
{
    var parts = path.Split('.');
    var node = root;
    for (var i = 0; i < parts.Length - 1; i++) node = node[parts[i]]!.AsObject();
    return (node, parts[^1]);
}

static JsonArray Run(JsonNode sc)
{
    // The frozen GDScript reference model has same-boundary (legacy) semantics, so this side is pinned to the legacy profile
    // explicitly; the model's default is the approved boundary profile (tools/parity/README.md).
    var m = new MagicModel(SchedulerProfile.LegacySameBoundary);
    var log = new JsonArray();
    var slots = new Dictionary<string, JsonNode>();
    var idx = 0;
    foreach (var step in sc["steps"]!.AsArray())
    {
        var reps = step!["repeat"]?.GetValue<int>() ?? 1;
        for (var rep = 0; rep < reps; rep++)
        {
            var op = step["op"]!.GetValue<string>();
            var entry = new JsonObject { ["step"] = idx++, ["op"] = op };
            switch (op)
            {
                case "cast": entry["rows"] = Cast(m, step); break;
                case "spend": entry["ok"] = m.TrySpend(step["amount"]!.GetValue<int>()); break;
                case "snapshot":
                    slots[step["slot"]!.GetValue<string>()] = State(m);
                    entry["snapshot"] = slots[step["slot"]!.GetValue<string>()].DeepClone();
                    break;
                case "restore":
                {
                    var data = (step["from"] is JsonNode from ? slots[from.GetValue<string>()] : step["data"]!).DeepClone().AsObject();
                    if (step["remove"] is JsonArray rem)
                        foreach (var p in rem) { var (parent, key) = Walk(data, p!.GetValue<string>(), false); parent.Remove(key); }
                    if (step["set"] is JsonObject set)
                        foreach (var kv in set) { var (parent, key) = Walk(data, kv.Key, true); parent[key] = DecodeScenarioValue(kv.Value); }
                    entry["ok"] = Restore(m, data);
                    break;
                }
                case "state": break;
            }
            entry["state"] = State(m);
            log.Add(entry);
        }
    }
    return log;
}
