using System.Text.Json;
using System.Text.Json.Nodes;

/// <summary>
/// Runs contracts/spell-graph/SCENARIOS.json (format mao.graph-scenarios/2) against the core through
/// <see cref="ScenarioHost"/>. Comparison is deep equality, key order irrelevant, array order significant.
/// The host builds the "actual" JSON in the same shape as the file's expectations; a key that the file
/// leaves out must be absent (or empty) in the actual value too.
/// </summary>
static class ScenarioRunner
{
    public static (int Passed, int Total) Run(string path, TextWriter log)
    {
        var doc = JsonNode.Parse(File.ReadAllText(path))!;
        var scenarios = doc["scenarios"]!.AsArray();
        var passed = 0;
        foreach (var sc in scenarios)
        {
            var id = sc!["id"]!.GetValue<string>();
            var errors = new List<string>();
            try { RunOne(sc, errors); }
            catch (NotImplementedException e) { errors.Add("not implemented: " + e.Message); }
            catch (Exception e) { errors.Add($"exception {e.GetType().Name}: {e.Message}"); }
            if (errors.Count == 0) passed++;
            log.WriteLine($"{(errors.Count == 0 ? "PASS" : "FAIL")} {id} {sc["title"]!.GetValue<string>()}");
            foreach (var e in errors.Take(6)) log.WriteLine("     " + e);
        }
        return (passed, scenarios.Count);
    }

    internal static void RunOne(JsonNode sc, List<string> errors)
    {
        var host = new ScenarioHost();
        host.Reset(sc["initial"], sc["scheduler"]?.GetValue<string>());
        var env = (contact: true, reaction: true);
        var stepNo = 0;
        foreach (var step in sc["steps"]!.AsArray())
        {
            stepNo++;
            var beat = step!["beat"]!.GetValue<int>();
            if (step["env"] is JsonObject e)
                env = (e["contact"]?.GetValue<bool>() ?? true, e["reaction_valid"]?.GetValue<bool>() ?? true);
            host.BeginStep();
            var opNo = 0;
            foreach (var op in step["ops"]!.AsArray())
            {
                opNo++;
                var actual = ExecuteOp(host, op!, beat, env);
                if (op!["expect"] is JsonNode want)
                    Compare(want, actual, $"step {stepNo} op {opNo} ({op["op"]})", errors);
            }
            Compare(step["expect"]!, host.StepState(), $"step {stepNo} state", errors);
        }
    }

    static JsonNode ExecuteOp(ScenarioHost host, JsonNode op, int beat, (bool contact, bool reaction) env)
    {
        switch (op["op"]!.GetValue<string>())
        {
            case "cast":
                return host.Cast(op["graph"]!, op["context"]?["target"]?.GetValue<string>(), env.contact, env.reaction);
            case "advance": return host.Advance(beat, env.contact, env.reaction);
            case "snapshot": return host.TakeSnapshot(op["name"]!.GetValue<string>());
            case "new_model": return host.NewModel();
            case "world": return host.World(op);
            case "restore_named": return host.RestoreNamed(op["name"]!.GetValue<string>());
            case "restore": return host.Restore(op["snapshot"]!);
            default: throw new InvalidOperationException("unknown op " + op["op"]);
        }
    }

    static void Compare(JsonNode expected, JsonNode? actual, string where, List<string> errors)
    {
        var sub = new List<string>();
        Diff(expected, actual, "", sub);
        foreach (var s in sub) errors.Add($"{where}{s}");
    }

    static void Diff(JsonNode? want, JsonNode? got, string path, List<string> errors)
    {
        switch (want)
        {
            case null:
                if (got is not null) errors.Add($" {path}: want null, got {got.ToJsonString()}");
                return;
            case JsonObject wo:
                if (got is not JsonObject go) { errors.Add($" {path}: want object, got {got?.ToJsonString() ?? "null"}"); return; }
                foreach (var kv in wo) Diff(kv.Value, go[kv.Key], path + "." + kv.Key, errors);
                foreach (var kv in go)
                    if (!wo.ContainsKey(kv.Key)) errors.Add($" {path}.{kv.Key}: unexpected {kv.Value?.ToJsonString() ?? "null"}");
                return;
            case JsonArray wa:
                if (got is not JsonArray ga) { errors.Add($" {path}: want array, got {got?.ToJsonString() ?? "null"}"); return; }
                if (wa.Count != ga.Count) { errors.Add($" {path}: want {wa.ToJsonString()} got {ga.ToJsonString()}"); return; }
                for (var i = 0; i < wa.Count; i++) Diff(wa[i], ga[i], $"{path}[{i}]", errors);
                return;
            default:
                if (got is not JsonValue) { errors.Add($" {path}: want {want.ToJsonString()}, got {got?.ToJsonString() ?? "null"}"); return; }
                var wk = want.GetValueKind();
                if (wk == JsonValueKind.Number)
                {
                    if (got.GetValueKind() != JsonValueKind.Number || Num(want) != Num(got))
                        errors.Add($" {path}: want {want.ToJsonString()}, got {got.ToJsonString()}");
                }
                else if (want.ToJsonString() != got.ToJsonString())
                    errors.Add($" {path}: want {want.ToJsonString()}, got {got.ToJsonString()}");
                return;
        }
    }

    static double Num(JsonNode n)
    {
        var v = n.AsValue();
        if (v.TryGetValue<double>(out var d)) return d;
        if (v.TryGetValue<int>(out var i)) return i;
        return v.GetValue<long>();
    }
}
