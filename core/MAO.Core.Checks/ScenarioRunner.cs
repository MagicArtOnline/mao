using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Runs contracts/spell-graph/SCENARIOS.json (format mao.graph-scenarios/4) against the core through
/// <see cref="ScenarioHost"/>. Comparison is deep equality, key order irrelevant, array order significant.
/// The host builds the "actual" JSON in the same shape as the file's expectations; a key that the file
/// leaves out must be absent (or empty) in the actual value too.
/// </summary>
static class ScenarioRunner
{
    /// <summary>
    /// What a scenario without a <c>scheduler</c> field means: the compatibility profile in files of format 3 and older (they were
    /// written before the approved clock), the model's default (boundary/1) from format 4 on. Every scenario of the repository
    /// names its scheduler, so this only matters for files written by hand.
    /// </summary>
    internal static string DefaultSchedulerOf(JsonNode doc)
    {
        var format = doc["format"]?.GetValue<string>() ?? "";
        var slash = format.LastIndexOf('/');
        return slash >= 0 && int.TryParse(format.Substring(slash + 1), out var v) && v >= 4 ? "boundary/1" : "legacy/0";
    }

    /// <param name="schedulerOverride">Runs every scenario on this profile instead of its own (used to show which legacy scenarios the approved clock contradicts).</param>
    public static (int Passed, int Total) Run(string path, TextWriter log, string? sourceOverride = null, Func<string, bool>? only = null, string? schedulerOverride = null)
    {
        var doc = JsonNode.Parse(File.ReadAllText(path))!;
        var defaultScheduler = DefaultSchedulerOf(doc);
        var scenarios = doc["scenarios"]!.AsArray();
        var passed = 0;
        var counted = 0;
        foreach (var sc in scenarios)
        {
            var id = sc!["id"]!.GetValue<string>();
            if (only is not null && !only(id)) continue;
            counted++;
            var errors = new List<string>();
            try { RunOne(sc, errors, sourceOverride, schedulerOverride ?? defaultScheduler, schedulerOverride is not null); }
            catch (NotImplementedException e) { errors.Add("not implemented: " + e.Message); }
            catch (Exception e) { errors.Add($"exception {e.GetType().Name}: {e.Message}"); }
            if (errors.Count == 0) passed++;
            log.WriteLine($"{(errors.Count == 0 ? "PASS" : "FAIL")} {id} {sc["title"]!.GetValue<string>()}");
            foreach (var e in errors.Take(6)) log.WriteLine("     " + e);
        }
        return (passed, only is null ? scenarios.Count : counted);
    }

    /// <summary>
    /// <paramref name="sourceOverride"/> runs a scenario on another source than its own and leaves the source block out of the comparison:
    /// used to show that a ledger that never limits gives the results of the pool (docs/magic-graph/SOURCE-SEAM.md).
    /// </summary>
    internal static void RunOne(JsonNode sc, List<string> errors, string? sourceOverride = null, string defaultScheduler = "boundary/1", bool forceScheduler = false)
    {
        var host = new ScenarioHost();
        host.Reset(sc["initial"], forceScheduler ? defaultScheduler : sc["scheduler"]?.GetValue<string>() ?? defaultScheduler, sourceOverride ?? sc["source"]?.GetValue<string>(), sourceOverride is not null);
        var env = (contact: true, reaction: true);
        var stepNo = 0;
        foreach (var step in sc["steps"]!.AsArray())
        {
            stepNo++;
            var beat = step!["beat"]!.GetValue<int>();
            if (step["env"] is JsonObject e)
                env = (e["contact"]?.GetValue<bool>() ?? true, e["reaction_valid"]?.GetValue<bool>() ?? true);
            // A loss of the source is a fact of this step only; it is not carried into later steps like contact is.
            var loss = (step["env"]?["source_loss"]?.GetValue<string>()) switch
            {
                null => SourceLoss.None,
                "before_apply" => SourceLoss.BeforeApply,
                "in_batch" => SourceLoss.InBatch,
                var other => throw new InvalidOperationException("unknown source_loss " + other)
            };
            host.BeginStep();
            var opNo = 0;
            foreach (var op in step["ops"]!.AsArray())
            {
                opNo++;
                var actual = ExecuteOp(host, op!, beat, env, loss);
                if (op!["expect"] is JsonNode want)
                    Compare(want, actual, $"step {stepNo} op {opNo} ({op["op"]})", errors);
            }
            Compare(step["expect"]!, host.StepState(), $"step {stepNo} state", errors);
        }
    }

    static JsonNode ExecuteOp(ScenarioHost host, JsonNode op, int beat, (bool contact, bool reaction) env, SourceLoss loss)
    {
        switch (op["op"]!.GetValue<string>())
        {
            case "cast":
                return host.Cast(op["graph"]!, op["context"]?["target"]?.GetValue<string>(), env.contact, env.reaction, loss);
            case "advance": return host.Advance(beat, env.contact, env.reaction, loss);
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
