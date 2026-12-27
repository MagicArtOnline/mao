using System.Text.Json;
using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// JSON for graphs lives here, outside MAO.Core (DESIGN 9.5): MAO.Core has no JSON or NuGet dependency.
/// Parsing is tolerant: anything structurally wrong becomes a null/malformed part that the validator
/// reports as Malformed or BadParam, so the same rejection reasons apply to files and to code.
/// </summary>
static class GraphJson
{
    public static SpellGraph? Parse(JsonNode? node)
    {
        if (node is not JsonObject o) return null;
        var schema = o["schema"] is JsonValue sv && sv.TryGetValue<string>(out var s) ? s : null;
        List<GraphNode?>? nodes = null;
        if (o["nodes"] is JsonArray na)
        {
            nodes = new();
            foreach (var n in na) nodes.Add(ParseNode(n));
        }
        List<GraphEdge?>? edges = null;
        if (o["edges"] is JsonArray ea)
        {
            edges = new();
            foreach (var e in ea) edges.Add(ParseEdge(e));
        }
        return new SpellGraph(schema, nodes, edges);
    }

    static string? Str(JsonNode? n) => n is JsonValue v && v.TryGetValue<string>(out var s) ? s : null;

    static GraphNode? ParseNode(JsonNode? n)
    {
        if (n is not JsonObject o) return null;
        var ps = new Dictionary<string, object?>(StringComparer.Ordinal);
        if (o["params"] is JsonObject po)
            foreach (var kv in po) ps[kv.Key] = ParseParam(kv.Value);
        return new GraphNode(Str(o["id"]), Str(o["kind"]), ps);
    }

    static object? ParseParam(JsonNode? v)
    {
        if (v is not JsonValue jv) return v is null ? null : new object();
        var e = jv.GetValue<JsonElement>();
        return e.ValueKind switch
        {
            JsonValueKind.String => e.GetString(),
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            JsonValueKind.Number => e.TryGetInt64(out var l) ? (object)l : e.GetDouble(),
            _ => new object()
        };
    }

    static GraphEdge? ParseEdge(JsonNode? n) =>
        n is JsonObject o ? new GraphEdge(Str(o["from"]), Str(o["to"])) : null;

    /// <summary>Canonical text: nodes and edges in array order (never sorted), fixed key order.</summary>
    public static JsonObject ToJson(SpellGraph g)
    {
        var nodes = new JsonArray();
        foreach (var n in g.Nodes ?? Array.Empty<GraphNode?>())
        {
            var o = new JsonObject { ["id"] = n!.Id, ["kind"] = n.Kind };
            if (n.Params.Count > 0)
            {
                var p = new JsonObject();
                foreach (var kv in n.Params)
                    p[kv.Key] = kv.Value switch
                    {
                        string s => JsonValue.Create(s),
                        int i => JsonValue.Create(i),
                        long l => JsonValue.Create(l),
                        bool b => JsonValue.Create(b),
                        double d => JsonValue.Create(d),
                        _ => null
                    };
                o["params"] = p;
            }
            nodes.Add(o);
        }
        var edges = new JsonArray();
        foreach (var e in g.Edges ?? Array.Empty<GraphEdge?>())
            edges.Add(new JsonObject { ["from"] = e!.From, ["to"] = e.To });
        return new JsonObject { ["schema"] = g.Schema, ["nodes"] = nodes, ["edges"] = edges };
    }
}
