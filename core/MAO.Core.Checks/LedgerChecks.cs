using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Ledger-backed source (#36, #47; docs/magic-graph/SOURCE-SEAM.md): what the scenarios GS40-GS51 cannot say. The scenarios carry the
/// expected allocation, rotation and refusals; these checks cover equivalence with the pool, conservation, save and load at every
/// point, the refusals of a version 4 snapshot (live state unchanged), the migration of older versions and the engineering bounds.
/// </summary>
static class LedgerChecks
{
    static readonly Env On = new(true, true);

    static SpellGraph Graph(string json) => GraphJson.Parse(JsonNode.Parse(json))!;
    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    const string HeatOnly = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"h","kind":"heat@1"}],
         "edges":[{"from":"start.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}
        """;
    const string HeatPush = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"h","kind":"heat@1"},{"id":"p","kind":"push@1"}],
         "edges":[{"from":"start.out","to":"h.in"},{"from":"start.out","to":"p.in"},{"from":"f.target","to":"h.target"},{"from":"f.target","to":"p.target"}]}
        """;
    const string Ticks = """
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":3}},
         {"id":"h1","kind":"heat@1"},{"id":"h2","kind":"heat@1"},{"id":"p","kind":"push@1"}],
         "edges":[{"from":"start.out","to":"w.in"},{"from":"w.out","to":"h1.in"},{"from":"w.out","to":"h2.in"},{"from":"w.out","to":"p.in"},
                  {"from":"f.target","to":"h1.target"},{"from":"f.target","to":"h2.target"},{"from":"f.target","to":"p.target"}]}
        """;
    static readonly string[] Graphs = { HeatOnly, HeatPush, Ticks };
    static readonly string[] Bodies = { "amber", "slate", "bench" };

    static string MetaText(ObservationMeta m) => $"{m.Region}|{m.Method}|{m.ValidFor}|{m.Reason}";
    static string Rows(GraphTrace t) => string.Join(";", t.Rows.Select(r => $"{r.Node}:{r.Status}:{r.ManaCost}:{r.HeatEnergy}:{r.Impulse}"));

    /// <summary>The number of a scenario id: "GS03R" is 3, a successor of GS03.</summary>
    static int ScenarioNumber(string id) => int.Parse(id.Substring(2).TrimEnd('R'));

    public static bool Run(string scenarioPath)
    {
        var h = new Harness("LEDGER");
        var b = SchedulerProfile.Boundary1;

        // ---- the default stays the pool; the ledger is explicit opt-in ----
        var pool = new MagicModel(b);
        h.Check(pool.Source == SourceProfile.Pool && pool.Snapshot().Source is null && pool.Snapshot().Version == MagicModel.Version,
            "LG-01 the default model keeps the pool and the version 1 snapshot shape");
        var led = new MagicModel(b, SourceProfile.LedgerUnbound);
        var s0 = led.Snapshot();
        h.Check(led.Source == SourceProfile.LedgerUnbound && s0.Version == MagicModel.SnapshotVersion4 && s0.Source is { Alive: true, Cursor: 0, LastWindow: -1 } &&
                s0.Source.Connections.SequenceEqual(new[] { "world" }) && led.Mana == 100, "LG-02 a ledger model starts with the world connection and writes version 4");
        h.Check(!pool.TryRestore(s0) && pool.Snapshot().Version == MagicModel.Version, "LG-03 a pool model refuses a version 4 snapshot and stays as it was");

        // ---- an unbound ledger gives the results of the pool wherever no request fails after it has reserved energy ----
        var (passed, total) = ScenarioRunner.Run(scenarioPath, TextWriter.Null, "ledger/unbound", id => ScenarioNumber(id) <= 39);
        var all = new List<string>();
        var sw = new StringWriter();
        ScenarioRunner.Run(scenarioPath, sw, "ledger/unbound", id => ScenarioNumber(id) <= 39);
        foreach (var line in sw.ToString().Split('\n'))
            if (line.StartsWith("FAIL ")) all.Add(line.Split(' ')[1]);
        Console.WriteLine($"  GS01-GS39 and their R successors on an unbound ledger: {passed}/{total} equal to the pool expectations; different: {string.Join(",", all)}");
        h.Check(total == 47 && passed == 47 && all.Count == 0, "LG-04 GS01-GS39 and the eight R successors run on an unbound ledger meet the pool expectations (results, mana, temperatures, instances): " + passed + "/" + total);

        // ---- the degenerate pool through Reserve/Commit equals the stand-alone debit when every claim is valid ----
        var rng = new Lcg(7);
        var eq = true;
        for (var round = 0; round < 200 && eq; round++)
        {
            var start = rng.Next(0, 12);
            var a = new ManaPool(start); var c = new ManaPool(start);
            var claims = new List<SourceClaim>();
            for (var i = rng.Next(1, 6); i > 0; i--) claims.Add(new SourceClaim("c" + claims.Count, rng.Next(1, 5)));
            var okA = claims.Select(x => a.TryDebit(x.Amount, 0)).ToList();
            var batch = c.Reserve(0, claims);
            c.Commit(batch, batch.Grants.Where(g => g.Status == GrantStatus.Granted).Select(g => g.Consumer).ToList(), SourceLoss.None);
            eq = a.Available == c.Available && okA.SequenceEqual(batch.Grants.Select(g => g.Status == GrantStatus.Granted));
        }
        h.Check(eq, "LG-05 the pool through Reserve/Commit equals its stand-alone debit for claims that are all valid (200 random rounds)");

        // ---- the intended divergence: a failed allocation does not feed the next request (D143 3) ----
        var ml = new MagicModel(b, SourceProfile.LedgerUnbound);
        var snap = ml.Snapshot();
        var warm = Bodies.ToDictionary(k => k, k => snap.Targets[k]);
        warm["amber"] = new TargetState(190, 2, true);
        ml.TryRestore(new MagicSnapshot(1, 4, 0, warm));
        var mp = new MagicModel(b);
        mp.TryRestore(new MagicSnapshot(1, 4, 0, warm));
        const string H2P = """
            {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1"},{"id":"h1","kind":"heat@1"},{"id":"h2","kind":"heat@1"},{"id":"p","kind":"push@1"}],
             "edges":[{"from":"start.out","to":"h1.in"},{"from":"start.out","to":"h2.in"},{"from":"start.out","to":"p.in"},{"from":"f.target","to":"h1.target"},{"from":"f.target","to":"h2.target"},{"from":"f.target","to":"p.target"}]}
            """;
        var rl = ml.Spawn(Graph(H2P), "amber", On); var rp = mp.Spawn(Graph(H2P), "amber", On);
        h.Check(Rows(rl.Trace).Contains("p:InsufficientMana") && Rows(rp.Trace).Contains("p:Applied") && ml.Mana == 2 && mp.Mana == 1,
            "LG-06 intended divergence from the pool: a heat refused at the target's cap still holds its reservation, so the push is not funded (the pool funds it)");

        // ---- conservation, the rate bound and save/load at every point, over random runs ----
        var conserved = true; var rateOk = true; var replayOk = true; var detail = "";
        foreach (var profile in new[] { SourceProfile.LedgerUnbound, SourceProfile.LedgerPaced, SourceProfile.LedgerNarrow })
            for (var seed = 1; seed <= 12; seed++)
            {
                var (ok1, ok2, ok3, why) = RandomRun(profile, seed);
                conserved &= ok1; rateOk &= ok2; replayOk &= ok3;
                if (why.Length > 0 && detail.Length == 0) detail = $"{profile}/{seed}: {why}";
            }
        h.Check(conserved, "LG-07 energy is conserved: balance before = balance after + applied costs + released to the world, in every operation " + detail);
        h.Check(rateOk, "LG-08 what one boundary spends never exceeds the lab rate, however many applications it has");
        h.Check(replayOk, "LG-09 save and load (through the JSON form) between any two operations gives the same results and the same final state as an uninterrupted run");

        // ---- variable frame rate: several boundaries in one frame are single steps; a jump is refused and changes nothing ----
        var frame = new MagicModel(b, SourceProfile.LedgerPaced);
        frame.Spawn(Graph(Ticks), "amber", On);
        var before = State(frame);
        var jump = frame.Advance(3, On);
        h.Check(jump.Status == AdvanceStatus.NotConsecutive && State(frame) == before, "LG-10 a frame that wants three boundaries at once is refused and changes nothing, source included");
        var once = new MagicModel(b, SourceProfile.LedgerPaced); once.Spawn(Graph(Ticks), "amber", On);
        for (var beat = 1; beat <= 3; beat++) { once.Advance(beat, On); frame.Advance(beat, On); }
        h.Check(State(once) == State(frame), "LG-11 stepping the boundaries in one frame or in three gives the same state");

        // ---- refusals of version 4: live state unchanged ----
        var live = new MagicModel(b, SourceProfile.LedgerPaced);
        live.Spawn(Graph(Ticks), "amber", On); live.Advance(1, On);
        var good = SnapshotJson.ToJson(live.Snapshot());
        var goodText = good.ToJsonString();
        var copy = new MagicModel(b, SourceProfile.LedgerPaced);
        h.Check(copy.TryRestore(SnapshotJson.Parse(JsonNode.Parse(goodText))) && State(copy) == goodText, "LG-12 an own version 4 snapshot restores exactly (cursor included)");
        var mutations = new (string Name, Action<JsonObject> Edit)[]
        {
            ("cursor past the end", o => o["source"]!["cursor"] = 99),
            ("negative cursor", o => o["source"]!["cursor"] = -1),
            ("first connection is not the world", o => o["source"]!["connections"]!.AsArray()[0] = "x"),
            ("duplicate connection", o => o["source"]!["connections"]!.AsArray()[2] = "i1:h1"),
            ("consumer of a saved instance missing", o => o["source"]!["connections"]!.AsArray().RemoveAt(3)),
            ("consumers of a saved instance out of order", o => { var c = o["source"]!["connections"]!.AsArray(); var x = c[1]!.GetValue<string>(); c[1] = c[2]!.GetValue<string>(); c[2] = x; }),
            ("connection of an instance that never existed", o => o["source"]!["connections"]!.AsArray().Add("i9:h")),
            ("malformed connection", o => o["source"]!["connections"]!.AsArray().Add("zz")),
            ("window beyond the beat", o => o["source"]!["last_window"] = 3L * Tunables.SourceWindowsPerBeat),
            ("window below -1", o => o["source"]!["last_window"] = -2),
            ("released energy on a living source", o => o["source"]!["released"] = 5),
            ("negative released", o => { o["source"]!["released"] = -1; o["source"]!["alive"] = false; o["mana"] = 0; }),
            ("dead source with a balance", o => o["source"]!["alive"] = false),
            ("rate used above the rate", o => { o["source"]!["used_beat"] = 1; o["source"]!["used_rate"] = 99; }),
            ("rate used with no beat", o => o["source"]!["used_rate"] = 1),
            ("used beat in the future", o => { o["source"]!["used_beat"] = 7; o["source"]!["used_rate"] = 1; }),
            ("source block removed from version 4", o => o.Remove("source")),
            ("source block on version 3", o => o["version"] = 3),
            ("balance above the pool", o => o["mana"] = 101),
        };
        var refused = 0; var intact = 0;
        foreach (var (name, edit) in mutations)
        {
            var o = (JsonObject)JsonNode.Parse(goodText)!;
            edit(o);
            var parsed = SnapshotJson.Parse(o);
            var target = new MagicModel(b, SourceProfile.LedgerPaced);
            target.Spawn(Graph(HeatOnly), "slate", On); target.Advance(1, On);
            var beforeState = State(target);
            var ok = parsed is null || !target.TryRestore(parsed);
            if (ok) refused++; else Console.WriteLine("  NOT REFUSED: " + name);
            if (State(target) == beforeState) intact++;
        }
        h.Check(refused == mutations.Length && intact == mutations.Length, $"LG-13 {mutations.Length} corrupt version 4 snapshots refused, the live model unchanged each time ({refused} refused, {intact} unchanged)");

        // ---- migration: versions 1 to 3 map onto a fresh ledger ----
        var oldPool = new MagicModel(b);
        oldPool.Spawn(Graph(Ticks), "amber", On); oldPool.Advance(1, On);
        var v3 = oldPool.Snapshot();
        var migrated = new MagicModel(b, SourceProfile.LedgerUnbound);
        var okMig = migrated.TryRestore(v3);
        var ms = migrated.Snapshot();
        h.Check(v3.Version == 3 && okMig && ms.Version == 4 && ms.Mana == v3.Mana && ms.Source!.Cursor == 0 && ms.Source.LastWindow == -1 &&
                ms.Source.Connections.SequenceEqual(new[] { "world", "i1:h1", "i1:h2", "i1:p" }), "LG-14 a version 3 save maps onto a fresh ledger: its balance, the consumers of its instances, cursor at the start");
        var oldRun = new MagicModel(b); oldRun.TryRestore(v3);
        oldRun.Advance(2, On); migrated.Advance(2, On);
        h.Check(oldRun.Mana == migrated.Mana && oldRun.Instances().Count == migrated.Instances().Count, "LG-15 the migrated model continues like the pool model from the same save (unbound rate)");
        var v1 = new MagicModel(b); v1.TrySpend(10);
        var m1 = new MagicModel(b, SourceProfile.LedgerUnbound);
        h.Check(m1.TryRestore(v1.Snapshot()) && m1.Mana == 90 && m1.Snapshot().Version == 4, "LG-16 a version 1 save maps onto the ledger");

        // ---- source destroyed ----
        var dead = new MagicModel(b, SourceProfile.LedgerUnbound);
        dead.Spawn(Graph(HeatPush), "amber", new Env(true, true, SourceLoss.InBatch));
        h.Check(dead.Mana == 0 && dead.SourceReleased == 97 && !dead.Snapshot().Source!.Alive && !dead.TrySpend(1),
            "LG-17 a source destroyed by its own batch: effects paid, remainder released, no further debit");
        var d2 = new MagicModel(b, SourceProfile.LedgerUnbound);
        var back = SnapshotJson.Parse(SnapshotJson.ToJson(dead.Snapshot()));
        h.Check(d2.TryRestore(back) && State(d2) == State(dead), "LG-18 a destroyed source survives save and load");
        var pl = new MagicModel(b); pl.Spawn(Graph(HeatPush), "amber", new Env(true, true, SourceLoss.InBatch));
        h.Check(pl.Mana == 97 && pl.SourceReleased == 0, "LG-19 the pool ignores a loss verdict (it is never destroyed)");

        // ---- bounds: refused whole, nothing changes ----
        var bound = new MagicModel(b, SourceProfile.LedgerUnbound);
        var n = 0;
        while (n < Tunables.MaxSourceConnections && bound.Spawn(Graph(HeatOnly), "slate", On).Accepted) { n++; bound.Advance(bound.Beat + 1, On); }
        var full = State(bound);
        var refusedCast = bound.Spawn(Graph(HeatOnly), "slate", On);
        h.Check(n == Tunables.MaxSourceConnections - 1 && !refusedCast.Accepted && refusedCast.Status == CastStatus.SourceLimit && State(bound) == full,
            $"LG-20 the connection bound refuses the next cast whole after {n} casts, nothing changed");
        var win = SnapshotJson.ToJson(new MagicModel(b, SourceProfile.LedgerUnbound).Snapshot());
        win["source"]!["last_window"] = (long)Tunables.SourceWindowsPerBeat - 1;
        var edge = new MagicModel(b, SourceProfile.LedgerUnbound);
        var restored = edge.TryRestore(SnapshotJson.Parse(win));
        var edgeState = State(edge);
        var edgeCast = edge.Spawn(Graph(HeatOnly), "slate", On);
        h.Check(restored && !edgeCast.Accepted && edgeCast.Status == CastStatus.SourceLimit && State(edge) == edgeState && edge.Advance(1, On).Status == AdvanceStatus.Advanced,
            "LG-21 the last window of a beat is used up: a cast is refused whole, the next boundary opens a fresh window");

        // ---- stand-alone debit through the ledger shares the boundary's rate ----
        var sp = new MagicModel(b, SourceProfile.LedgerPaced);
        h.Check(sp.TrySpend(2) && !sp.TrySpend(2) && sp.TrySpend(1) && !sp.TrySpend(1) && sp.Mana == 97 && sp.Advance(1, On).Status == AdvanceStatus.Advanced && sp.TrySpend(3) && sp.Mana == 94,
            "LG-22 a world debit is an application of its own: it shares the boundary's rate and a fresh boundary has a fresh rate");

        // ---- composition with thermal zones and typed observations (INTEGRATION) ----
        const string ZoneHeats = """
            {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"fw","kind":"find@1","params":{"id":"water"}},{"id":"fb","kind":"find@1","params":{"id":"potbase"}},
             {"id":"hw","kind":"heat@1"},{"id":"w","kind":"wait@2","params":{"beats":1,"repeat":3}},{"id":"hb","kind":"heat@1"}],
             "edges":[{"from":"start.out","to":"hw.in"},{"from":"start.out","to":"w.in"},{"from":"w.out","to":"hb.in"},{"from":"fw.target","to":"hw.target"},{"from":"fb.target","to":"hb.target"}]}
            """;
        var zl = new MagicModel(b, SourceProfile.LedgerPaced);
        var zr = zl.Spawn(Graph(ZoneHeats), "amber", On);
        var zs = zl.Snapshot();
        h.Check(Rows(zr.Trace) == "hw:ZoneNotAccessible:0:0:0" && zl.Mana == 100 && zs.Source!.LastWindow == -1 && zs.Source.Cursor == 0 && zs.Zones.Count == 0,
            "LG-23 a heat on an unreachable zone through the ledger path: refused before it claims, no debit, no window, no cursor move");
        var straight = new MagicModel(b, SourceProfile.LedgerPaced); straight.Spawn(Graph(ZoneHeats), "amber", On);
        var cutm = new MagicModel(b, SourceProfile.LedgerPaced); cutm.Spawn(Graph(ZoneHeats), "amber", On);
        var zok = true;
        for (var beat = 1; beat <= 3; beat++)
        {
            straight.Advance(beat, On);
            var wire = SnapshotJson.ToJson(cutm.Snapshot()).ToJsonString();
            var fresh = new MagicModel(b, SourceProfile.LedgerPaced);
            zok &= fresh.TryRestore(SnapshotJson.Parse(JsonNode.Parse(wire))) && State(fresh) == wire;
            cutm = fresh;
            cutm.Advance(beat, On);
        }
        var ss = straight.Snapshot();
        h.Check(zok && State(straight) == State(cutm) && ss.Version == 4 && ss.Zones.ContainsKey("potbase") && ss.Zones["potbase"].Temperature == 29 && straight.Mana == 94,
            "LG-24 a ledger model heating potbase three times with a save and load before every boundary equals the straight run (zones and source together, version 4)");
        var zoneSnap = SnapshotJson.ToJson(straight.Snapshot());
        var poolZone = new MagicModel(b);
        h.Check(!poolZone.TryRestore(SnapshotJson.Parse(zoneSnap)) && poolZone.Snapshot().Zones.Count == 0, "LG-25 a pool model refuses a version 4 snapshot that carries zones, unchanged");
        var zoneOld = new MagicModel(b); zoneOld.Spawn(Graph(ZoneHeats), "amber", On); zoneOld.Advance(1, On);
        var zoneMig = new MagicModel(b, SourceProfile.LedgerUnbound);
        h.Check(zoneOld.Snapshot().Version == 3 && zoneOld.Snapshot().Zones.Count == 1 && zoneMig.TryRestore(zoneOld.Snapshot()) && zoneMig.Snapshot().Zones["potbase"].Temperature == 23 && zoneMig.Snapshot().Version == 4,
            "LG-26 a version 3 save with a changed zone maps into a ledger model and keeps the zone");
        var badZone = (JsonObject)JsonNode.Parse(SnapshotJson.ToJson(straight.Snapshot()).ToJsonString())!;
        badZone["zones"]!["water"] = new JsonObject { ["temperature"] = 30, ["heat_capacity"] = 8, ["movable"] = false };
        var before4 = State(straight);
        h.Check(!straight.TryRestore(SnapshotJson.Parse(badZone)) && State(straight) == before4, "LG-27 a version 4 snapshot with a changed interior zone is refused, live state unchanged");

        const string Typed = """
            {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"potside"}},{"id":"r","kind":"read@2","params":{"property":"temperature"}},
             {"id":"rm","kind":"remember@2","params":{"cell":"m"}},{"id":"w","kind":"wait@1","params":{"beats":3}},{"id":"fb","kind":"find@1","params":{"id":"potbase"}},{"id":"h","kind":"heat@1"}],
             "edges":[{"from":"f.target","to":"r.target"},{"from":"start.out","to":"rm.in"},{"from":"r.obs","to":"rm.value"},{"from":"rm.done","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"fb.target","to":"h.target"}]}
            """;
        var tm = new MagicModel(b, SourceProfile.LedgerPaced);
        tm.Spawn(Graph(Typed), "amber", On);
        var cell = tm.Instances()[0].Cells.FirstOrDefault().Value;
        var tw = SnapshotJson.ToJson(tm.Snapshot()).ToJsonString();
        var tb = new MagicModel(b, SourceProfile.LedgerPaced);
        var backOk = tb.TryRestore(SnapshotJson.Parse(JsonNode.Parse(tw)));
        var cell2 = backOk ? tb.Instances()[0].Cells.FirstOrDefault().Value : null;
        h.Check(cell is { Meta: not null } && cell2 is { Meta: not null } && MetaText(cell2.Meta!) == MetaText(cell.Meta!) && cell2.Band == cell.Band && cell2.Lo == cell.Lo && cell2.Hi == cell.Hi && State(tb) == tw,
            "LG-28 a typed observation in a remembered cell survives a version 4 round trip with its metadata");
        return h.Report();
    }

    sealed class Lcg
    {
        ulong _s;
        public Lcg(int seed) { _s = (ulong)seed * 6364136223846793005UL + 1442695040888963407UL; }
        public int Next(int lo, int hi) { _s = _s * 6364136223846793005UL + 1442695040888963407UL; return lo + (int)((_s >> 33) % (ulong)(hi - lo)); }
    }

    /// <summary>One random run on a ledger model; returns (conserved, rate respected, save/load equivalent, why not).</summary>
    static (bool, bool, bool, string) RandomRun(SourceProfile profile, int seed)
    {
        var rate = profile switch { SourceProfile.LedgerPaced => Tunables.LedgerRatePaced, SourceProfile.LedgerNarrow => Tunables.LedgerRateNarrow, _ => Tunables.LedgerRateUnbound };
        var script = new List<(int Kind, int A, int B, int C)>();
        var rng = new Lcg(seed * 31 + (int)profile);
        for (var i = 0; i < 60; i++)
            script.Add((rng.Next(0, 10), rng.Next(0, Graphs.Length), rng.Next(0, 3), rng.Next(0, 40)));
        var straight = Play(profile, script, false, rate, out var okC, out var okR, out var why);
        var cut = Play(profile, script, true, rate, out _, out _, out _);
        return (okC, okR, straight.SequenceEqual(cut), why);
    }

    static List<string> Play(SourceProfile profile, List<(int Kind, int A, int B, int C)> script, bool saveLoad, int rate, out bool conserved, out bool rateOk, out string why)
    {
        var log = new List<string>();
        var m = new MagicModel(SchedulerProfile.Boundary1, profile);
        conserved = true; rateOk = true; why = "";
        var spentInBeat = 0;
        foreach (var (kind, g, t, c) in script)
        {
            if (saveLoad)
            {
                var wire = SnapshotJson.ToJson(m.Snapshot()).ToJsonString();
                var next = new MagicModel(SchedulerProfile.Boundary1, profile);
                if (!next.TryRestore(SnapshotJson.Parse(JsonNode.Parse(wire)))) { log.Add("RESTORE-REFUSED"); return log; }
                m = next;
            }
            var before = m.Mana; var relBefore = m.SourceReleased;
            var loss = c == 0 ? SourceLoss.BeforeApply : c == 1 ? SourceLoss.InBatch : SourceLoss.None;
            var env = new Env(c % 7 != 2, true, loss);
            var spent = 0; string entry;
            if (kind <= 3)
            {
                var r = m.Spawn(Graph(Graphs[g]), Bodies[t], env);
                spent = r.Trace.Rows.Where(x => x.Status == CastStatus.Applied).Sum(x => x.ManaCost);
                entry = $"cast {r.Accepted}/{r.Status}|{Rows(r.Trace)}";
            }
            else if (kind <= 6)
            {
                var tr = m.Advance(m.Beat + 1, env);
                spent = tr.Rows.Where(x => x.Status == CastStatus.Applied).Sum(x => x.ManaCost);
                spentInBeat = 0;
                entry = $"adv {tr.Status}|{Rows(tr)}";
            }
            else
            {
                var amount = 1 + c % 4;
                var ok = m.TrySpend(amount);
                spent = ok ? amount : 0;
                entry = $"spend {amount} {ok}";
            }
            spentInBeat += spent;
            var released = m.SourceReleased - relBefore;
            if (before != m.Mana + spent + released || m.Mana < 0) { conserved = false; why = $"op {log.Count}: before {before} after {m.Mana} spent {spent} released {released}"; }
            if (spentInBeat > rate) { rateOk = false; if (why.Length == 0) why = $"rate: beat {m.Beat} spent {spentInBeat}"; }
            log.Add(entry + $"|mana {m.Mana}|beat {m.Beat}");
        }
        log.Add(State(m));
        return log;
    }
}
