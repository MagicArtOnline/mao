using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>Validator table (IMPLEMENTATION-PLAN "Tests to add first" #2): one graph per reason, plus first-failure order.</summary>
static class ValidatorChecks
{
    const string S = "\"schema\":\"mao.spellgraph/1\"";

    static SpellGraph G(string nodes, string edges = "", string schema = S) =>
        GraphJson.Parse(JsonNode.Parse("{" + schema + ",\"nodes\":[" + nodes + "],\"edges\":[" + edges + "]}"))!;

    static string N(string id, string kind, string? parms = null) =>
        $"{{\"id\":\"{id}\",\"kind\":\"{kind}\"" + (parms is null ? "" : $",\"params\":{parms}") + "}";

    static string E(string from, string to) => $"{{\"from\":\"{from}\",\"to\":\"{to}\"}}";

    static string J(params string[] parts) => string.Join(",", parts);

    public static bool Run()
    {
        var h = new Harness("GRAPH-VALIDATOR");
        void Expect(GraphReason reason, SpellGraph? g, string label)
        {
            var v = GraphValidator.Validate(g);
            h.Check(v.Reason == reason && v.Ok == (reason == GraphReason.None), $"{label}: expect {reason}, got {v.Reason}");
        }

        var start = N("start", "start@1");
        var find = N("f", "find@1");
        var okHeat = G(J(start, find, N("h", "heat@1")), J(E("f.target", "h.target"), E("start.out", "h.in")));
        Expect(GraphReason.None, okHeat, "valid heat graph");
        Expect(GraphReason.None, G(J(start, N("c", "channel@1", "{\"source\":\"personal\"}"), N("a", "anchor@1"), find, N("p", "push@1")),
            J(E("start.out", "p.in"), E("f.target", "p.target"), E("c.route", "p.route"), E("a.anchor", "p.anchor"))), "valid push with channel and anchor");

        Expect(GraphReason.Malformed, null, "null graph");
        Expect(GraphReason.Malformed, new SpellGraph(SpellGraph.CurrentSchema, null, null), "no node list");
        Expect(GraphReason.Malformed, GraphJson.Parse(JsonNode.Parse("{" + S + ",\"nodes\":[1],\"edges\":[]}")), "node is not an object");
        Expect(GraphReason.Malformed, GraphJson.Parse(JsonNode.Parse("{" + S + ",\"nodes\":[{\"kind\":\"start@1\"}],\"edges\":[]}")), "node without id");
        Expect(GraphReason.UnknownSchema, G(start, "", "\"schema\":\"mao.spellgraph/9\""), "unknown schema");
        Expect(GraphReason.TooManyNodes, G(start + string.Concat(Enumerable.Range(0, 24).Select(i => "," + N("a" + i, "anchor@1")))), "25 nodes");
        Expect(GraphReason.TooManyEdges, G(J(start, N("w", "wait@1", "{\"beats\":1}")),
            string.Join(",", Enumerable.Repeat(E("start.out", "w.in"), 49))), "49 edges");
        Expect(GraphReason.BadNodeId, G(J(start, N("Bad", "anchor@1"))), "uppercase id");
        Expect(GraphReason.BadNodeId, G(J(start, N("a2345678901234567", "anchor@1"))), "17-char id");
        Expect(GraphReason.BadNodeId, G(J(start, N("1a", "anchor@1"))), "id starting with a digit");
        Expect(GraphReason.DuplicateNodeId, G(J(start, N("a", "anchor@1"), N("a", "anchor@1"))), "duplicate id");
        Expect(GraphReason.UnknownNodeKind, G(J(start, N("x", "frobnicate@1"))), "unknown kind");
        Expect(GraphReason.UnknownNodeVersion, G(J(start, N("x", "heat"))), "kind without @version has no supported version");
        Expect(GraphReason.UnknownNodeVersion, G(J(start, N("x", "heat@0"))), "unknown version 0");
        Expect(GraphReason.UnknownNodeVersion, G(J(start, N("x", "heat@2"))), "unknown version 2");
        Expect(GraphReason.ReservedNodeKind, G(J(start, N("m", "remember@1"))), "reserved remember");
        Expect(GraphReason.BadParam, G(J(start, N("w", "wait@1", "{\"beats\":0}"), N("x", "wait@1", "{\"beats\":1}")), E("start.out", "w.in")), "wait 0");
        Expect(GraphReason.BadParam, G(J(start, N("w", "wait@1", "{\"beats\":11}"))), "wait 11");
        Expect(GraphReason.BadParam, G(J(start, N("w", "wait@1"))), "wait without beats");
        Expect(GraphReason.BadParam, G(J(start, N("w", "wait@1", "{\"beats\":1.5}"))), "wait fractional");
        Expect(GraphReason.BadParam, G(J(start, N("k", "const@1", "{\"type\":\"energy\",\"value\":1}"))), "const of an unknown type");
        Expect(GraphReason.BadParam, G(J(start, N("c", "compare@1", "{\"op\":\"eq\"}"))), "compare op not in set");
        Expect(GraphReason.BadParam, G(J(start, N("r", "read@1", "{\"property\":\"mass\"}"))), "read of another property");
        Expect(GraphReason.BadParam, G(J(start, N("c", "channel@1", "{\"source\":\"sun\"}"))), "channel from another source");
        Expect(GraphReason.BadParam, G(J(start, N("f", "find@1", "{\"id\":3}"))), "find id not a string");
        Expect(GraphReason.StartCount, G(find), "no start");
        Expect(GraphReason.StartCount, G(J(start, N("s2", "start@1"))), "two starts");
        Expect(GraphReason.DanglingEdge, G(J(start, find), E("start.out", "nope.in")), "edge to a missing node");
        Expect(GraphReason.DanglingEdge, G(J(start, find), E("start", "f.target")), "endpoint without a port");
        Expect(GraphReason.UnknownPort, G(J(start, find, N("h", "heat@1")), E("f.nothing", "h.target")), "missing output port");
        Expect(GraphReason.UnknownPort, G(J(start, find, N("h", "heat@1")), E("h.in", "start.out")), "edge from an input to an output");
        Expect(GraphReason.MultipleInputs, G(J(start, N("w", "wait@1", "{\"beats\":1}"), N("v", "wait@1", "{\"beats\":1}")),
            J(E("start.out", "w.in"), E("v.out", "w.in"))), "two edges into one input");
        Expect(GraphReason.TypeMismatch, G(J(start, N("k", "const@1", "{\"type\":\"duration\",\"value\":3}"), N("r", "read@1", "{\"property\":\"temperature\"}"),
            N("c", "compare@1", "{\"op\":\"lt\"}"), find), J(E("f.target", "r.target"), E("r.obs", "c.lhs"), E("k.value", "c.rhs"))), "duration into a temperature input");
        Expect(GraphReason.TypeMismatch, G(J(start, find, N("h", "heat@1")), J(E("f.target", "h.in"), E("start.out", "h.target"))), "flow into target");
        Expect(GraphReason.MissingInput, G(J(start, N("h", "heat@1")), E("start.out", "h.in")), "heat without target");
        Expect(GraphReason.MissingInput, G(J(start, find, N("h", "heat@1")), E("f.target", "h.target")), "heat without flow in");
        Expect(GraphReason.Cycle, G(J(start, N("w1", "wait@1", "{\"beats\":1}"), N("w2", "wait@1", "{\"beats\":1}")), J(E("w1.out", "w2.in"), E("w2.out", "w1.in"))), "isolated ring");
        var chain = Enumerable.Range(0, 12).Select(i => N("w" + i, "wait@1", "{\"beats\":1}")).ToList();
        var chainEdges = new List<string> { E("start.out", "w0.in") };
        for (var i = 1; i < 12; i++) chainEdges.Add(E($"w{i - 1}.out", $"w{i}.in"));
        Expect(GraphReason.TooDeep, G(J(start, string.Join(",", chain)), string.Join(",", chainEdges)), "chain of 13 nodes");
        Expect(GraphReason.None, G(J(start, string.Join(",", chain.Take(11))), string.Join(",", chainEdges.Take(11))), "chain of 12 nodes is the limit");

        // First failing check wins, in the fixed order of DESIGN section 6.
        Expect(GraphReason.UnknownSchema, GraphJson.Parse(JsonNode.Parse("{\"schema\":\"x\",\"nodes\":[1],\"edges\":[]}")), "order: schema before malformed");
        Expect(GraphReason.Malformed, GraphJson.Parse(JsonNode.Parse("{" + S + ",\"nodes\":[1,1,1],\"edges\":null}")), "order: malformed before size");
        Expect(GraphReason.TooManyNodes, G(start + string.Concat(Enumerable.Range(0, 24).Select(i => "," + N("a" + i, "anchor@1"))),
            string.Join(",", Enumerable.Repeat(E("start.out", "a0.x"), 49))), "order: nodes before edges");
        Expect(GraphReason.BadNodeId, G(J(start, N("Bad", "frobnicate@1"))), "order: id before kind");
        Expect(GraphReason.UnknownNodeKind, G(J(start, N("m", "remember@1"), N("x", "frobnicate@1"))), "order: kind pass before reserved pass");
        Expect(GraphReason.UnknownNodeVersion, G(J(start, N("m", "remember@1"), N("x", "heat@0"))), "order: version before reserved");
        Expect(GraphReason.ReservedNodeKind, G(J(N("m", "remember@1"), N("w", "wait@1", "{\"beats\":0}"))), "order: reserved before params");
        Expect(GraphReason.BadParam, G(J(N("w", "wait@1", "{\"beats\":0}"))), "order: params before start count");
        Expect(GraphReason.StartCount, G(J(start, N("s2", "start@1")), E("start.out", "nope.in")), "order: start count before edges");
        Expect(GraphReason.DanglingEdge, G(J(start, find, N("h", "heat@1")), J(E("start.out", "h.in"), E("start.out", "h.in"), E("x.out", "h.in"))), "order: endpoints before multiple inputs");
        Expect(GraphReason.MultipleInputs, G(J(start, find, N("h", "heat@1")), J(E("start.out", "h.in"), E("start.out", "h.in"), E("f.target", "h.in"))), "order: multiple inputs before type");
        Expect(GraphReason.TypeMismatch, G(J(start, N("h", "heat@1")), E("start.out", "h.target")), "order: type before missing input");
        Expect(GraphReason.MissingInput, G(J(start, N("h", "heat@1"), N("w1", "wait@1", "{\"beats\":1}"), N("w2", "wait@1", "{\"beats\":1}")),
            J(E("w1.out", "w2.in"), E("w2.out", "w1.in"))), "order: missing input before cycle");
        Expect(GraphReason.Cycle, G(J(start, string.Join(",", chain), N("r1", "wait@1", "{\"beats\":1}"), N("r2", "wait@1", "{\"beats\":1}")),
            string.Join(",", chainEdges.Append(E("r1.out", "r2.in")).Append(E("r2.out", "r1.in")))), "order: cycle before depth");
        // Content bounds (issue 21, temporary prototype choices in DESIGN 6): each bound passes at the limit and fails one above, with its named reason.
        string Params(int n) => "{" + string.Join(",", Enumerable.Range(0, n).Select(i => $"\"k{i}\":1")) + "}";
        Expect(GraphReason.None, G(J(start, N("f", "find@1", Params(GraphLimits.MaxParamsPerNode)))), "8 params on a node is the limit");
        Expect(GraphReason.TooManyParams, G(J(start, N("f", "find@1", Params(GraphLimits.MaxParamsPerNode + 1)))), "9 params on a node");
        Expect(GraphReason.TooManyParams, G(J(start, N("f", "find@1", Params(200_000)))), "200000 stray params (audit probe)");
        string Long(int n) => new string('a', n);
        Expect(GraphReason.None, G(J(start, N("f", "find@1", "{\"id\":\"" + Long(64) + "\"}"))), "a 64-char string value is the limit");
        Expect(GraphReason.TextTooLong, G(J(start, N("f", "find@1", "{\"id\":\"" + Long(65) + "\"}"))), "a 65-char string value");
        Expect(GraphReason.TextTooLong, G(J(start, N("f", "find@1", "{\"id\":\"" + Long(10_000_000) + "\"}"))), "a 10-million-char find id (audit probe)");
        Expect(GraphReason.None, G(J(start, N("f", "find@1", "{\"" + Long(64) + "\":1}"))), "a 64-char param key is the limit");
        Expect(GraphReason.TextTooLong, G(J(start, N("f", "find@1", "{\"" + Long(65) + "\":1}"))), "a 65-char param key");
        Expect(GraphReason.TextTooLong, G(J(start, N("x", Long(65) + "@1"))), "a 65-char kind (kind text is retained for unknown kinds)");
        Expect(GraphReason.TextTooLong, G(J(start, find), E(Long(65) + ".x", "f.target")), "a 65-char edge endpoint");
        Expect(GraphReason.BadParam, G(J(start, N("k", "const@1", "{\"type\":\"temperature\",\"value\":1,\"stray\":{\"a\":1}}"))), "const with a stray object param (audit probe)");
        Expect(GraphReason.BadParam, G(J(start, N("k", "const@1", "{\"type\":\"temperature\",\"value\":1,\"stray\":[1]}"))), "const with a stray array param");
        Expect(GraphReason.BadParam, G(J(start, N("f", "find@1", "{\"x\":1.5}"))), "a fractional param is not a scalar of this format");
        Expect(GraphReason.BadParam, G(J(start, N("x", "frobnicate@1", "{\"x\":[1]}"))), "content bounds apply before the kind check (a dormant-bound graph is bounded too)");
        var objParam = new SpellGraph(SpellGraph.CurrentSchema, new[] { new GraphNode("start", "start@1"),
            new GraphNode("f", "find@1", new Dictionary<string, object?> { ["x"] = new object() }) }, Array.Empty<GraphEdge>());
        Expect(GraphReason.BadParam, objParam, "an object built in code as a param value");
        var lone = new SpellGraph(SpellGraph.CurrentSchema, new[] { new GraphNode("start", "start@1"),
            new GraphNode("f", "find@1", new Dictionary<string, object?> { ["id"] = "a\ud800b" }) }, Array.Empty<GraphEdge>());
        Expect(GraphReason.BadParam, lone, "a lone surrogate (cannot round trip through JSON)");
        var far = GraphValidator.Validate(G(J(start, find), E(Long(61) + ".x", Long(61) + ".y")));
        h.Check(far.Reason == GraphReason.DanglingEdge && far.Where is not null && far.Where.Length == GraphLimits.MaxWhereLength,
            "Where is cut to the fixed length (attacker text is not echoed unbounded)");

        // Round trip: every graph the validator accepts survives ToJson -> Parse -> Validate with the same verdict and the same text.
        var accepted = new List<(string, SpellGraph)> { ("ok heat graph", okHeat),
            ("8 params", G(J(start, N("f", "find@1", Params(8))))),
            ("64-char text", G(J(start, N("f", "find@1", "{\"" + Long(64) + "\":\"" + Long(64) + "\"}")))),
            ("escapes and unicode", G(J(start, N("f", "find@1", "{\"id\":\"q\\\"\\n\\u0001\\u00e9\\ud83d\\ude00\"}")))) };
        var scen = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json")))!;
        void Walk(JsonNode? n)
        {
            if (n is JsonObject o)
            {
                foreach (var kv in o)
                {
                    if (kv.Key == "graph" && GraphJson.Parse(kv.Value) is { } g) accepted.Add(("scenario graph", g));
                    Walk(kv.Value);
                }
            }
            else if (n is JsonArray a) foreach (var x in a) Walk(x);
        }
        Walk(scen);
        var checkedCount = 0;
        var mismatch = new List<string>();
        foreach (var (label, g) in accepted)
        {
            if (!GraphValidator.Validate(g).Ok) continue;
            checkedCount++;
            var text = GraphJson.ToJson(g).ToJsonString();
            var back = GraphJson.Parse(JsonNode.Parse(text));
            if (back is null || !GraphValidator.Validate(back).Ok || GraphJson.ToJson(back).ToJsonString() != text) mismatch.Add(label);
        }
        h.Check(checkedCount >= 20 && mismatch.Count == 0, $"round trip: {checkedCount} accepted graphs keep verdict and text through JSON ({string.Join(",", mismatch)})");

        // Validation is pure and repeatable.
        h.Check(GraphValidator.Validate(okHeat).Ok && GraphValidator.Validate(okHeat).Ok, "validate twice gives the same answer");
        var w = GraphValidator.Validate(G(J(start, N("h", "heat@1")), E("start.out", "h.in")));
        h.Check(w.Where == "h.target", "reason carries the failing place");
        return h.Report();
    }
}
