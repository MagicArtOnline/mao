using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// RuntimeReplay (issue 26): the model is a pure function of its command stream. A recorded stream (Spawn / Advance / Spend, each
/// with the Env it was made with) replayed on a fresh model gives the same trace rows and the same canonical snapshot after every
/// command, under both scheduler profiles. The same section pins what an Advance jump does compared with stepping beat by beat
/// (audit finding C7 / ML06): in the legacy profile a jump is accepted and costs ticks (kept as the pinned compatibility
/// behaviour); in the boundary profile (the default) D147 refuses a jump and changes nothing, and the stepped numbers are derived
/// from D141 (a reaction decided at boundary n executes at n+1).
/// </summary>
static class ReplayChecks
{
    /// <summary>One recorded command as text, so a stream is data that can be written down and read back.</summary>
    record Cmd(string Kind, string Arg, int N, bool Contact, bool Reaction)
    {
        public string Line => $"{Kind} {N} {(Contact ? 1 : 0)}{(Reaction ? 1 : 0)} {Arg}";
        public static Cmd FromLine(string line)
        {
            var p = line.Split(' ', 4);
            return new Cmd(p[0], p[3], int.Parse(p[1]), p[2][0] == '1', p[2][1] == '1');
        }
    }

    static Cmd Spawn(string graph, string target, bool contact = true, bool reaction = true) => new("spawn", target + "|" + graph, 0, contact, reaction);
    static Cmd Advance(int beat, bool contact = true, bool reaction = true) => new("advance", "", beat, contact, reaction);
    static Cmd Spend(int n) => new("spend", "", n, true, true);

    static string ExampleJson(string name)
    {
        var ed = new GraphEditor();
        if (!EditorExamples.Build(ed, name).Ok) throw new InvalidOperationException(name);
        return GraphJson.ToJson(ed.ToSpellGraph()).ToJsonString();
    }

    static string Rows(GraphTrace t) =>
        string.Join(";", t.Rows.Select(r => $"{r.Node}:{r.Action}:{r.Status}:{r.Reason}:{r.ManaCost}:{r.HeatEnergy}:{r.Impulse}")) + "|" +
        string.Join(";", t.Decisions.Select(d => $"{d.Node}:{d.Decision}"));

    /// <summary>Applies a stream to a model; one line per command: what it answered and the canonical snapshot afterwards.</summary>
    static List<string> Apply(MagicModel m, IEnumerable<Cmd> cmds)
    {
        var log = new List<string>();
        foreach (var c in cmds)
        {
            var env = new Env(c.Contact, c.Reaction);
            string answer;
            switch (c.Kind)
            {
                case "spawn":
                    var bar = c.Arg.IndexOf('|');
                    var graph = GraphJson.Parse(JsonNode.Parse(c.Arg.Substring(bar + 1)));
                    var r = m.Spawn(graph, c.Arg.Substring(0, bar), env);
                    answer = $"{r.Accepted}:{r.Status}:{r.Reason}:{r.InstanceId}:" + Rows(r.Trace);
                    break;
                case "advance": answer = Rows(m.Advance(c.N, env)); break;
                default: answer = m.TrySpend(c.N).ToString(); break;
            }
            log.Add(answer + " => " + SnapshotJson.ToJson(m.Snapshot()).ToJsonString());
        }
        return log;
    }

    static string Final(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    /// <summary>All rows of the heat actions a stream produced, in order (beat of each is not needed: order and count are enough).</summary>
    static int Heats(IEnumerable<string> log) => log.Sum(l => l.Split("Heat:Applied").Length - 1);

    public static bool Run()
    {
        var h = new Harness("RUNTIME-REPLAY");
        var wait = ExampleJson("heat-after-wait");
        var keep = ExampleJson("keep-warm");
        var invalid = "{\"schema\":\"mao.spellgraph/1\",\"nodes\":[],\"edges\":[]}";

        var streams = new (string Name, List<Cmd> Cmds)[]
        {
            ("one wait graph, stepped 1..6", new[] { Spawn(wait, "amber") }.Concat(Enumerable.Range(1, 6).Select(b => Advance(b))).ToList()),
            ("keep-warm stepped 1..15", new[] { Spawn(keep, "amber") }.Concat(Enumerable.Range(1, 15).Select(b => Advance(b))).ToList()),
            ("keep-warm with jumps 3, 7, 15", new() { Spawn(keep, "amber"), Advance(3), Advance(7), Advance(15) }),
            ("two instances, spends and a refused spawn between", new()
                { Spawn(wait, "amber"), Spend(5), Advance(1), Spawn(keep, "slate"), Spend(200), Advance(2), Advance(2), Advance(4), Spawn(invalid, "amber"), Advance(9) }),
            ("the world changes: contact lost for two beats, reaction invalid", new()
                { Spawn(keep, "amber"), Advance(1), Advance(2, contact: false), Advance(3, contact: false), Advance(4, reaction: false), Advance(5), Advance(6) }),
            ("refusals only: backward and repeated beats, a bad spawn, an unknown target", new()
                { Advance(0), Advance(-3), Spawn(invalid, "amber"), Spawn(wait, "nobody"), Advance(1), Advance(1), Spend(0), Spend(-1) }),
            ("five spawns hit the instance bound, then run on", new()
                { Spawn(keep, "amber"), Spawn(keep, "amber"), Spawn(keep, "amber"), Spawn(keep, "amber"), Spawn(keep, "amber"), Advance(1), Advance(2), Advance(12) }),
        };

        foreach (var profile in new[] { SchedulerProfile.Boundary1, SchedulerProfile.LegacySameBoundary })
        {
            foreach (var (name, cmds) in streams)
            {
                var recorded = new MagicModel(profile);
                var log = Apply(recorded, cmds);
                // The stream is data: written as lines, read back, replayed on a fresh model.
                var lines = cmds.Select(c => c.Line).ToList();
                var replayed = new MagicModel(profile);
                var log2 = Apply(replayed, lines.Select(Cmd.FromLine));
                h.Check(log.SequenceEqual(log2) && Final(recorded) == Final(replayed),
                    $"replay equals the recording (rows and snapshot after each of {cmds.Count} commands, {profile}): {name}");
                // A third model driven twice in a row with one more identical run stays deterministic as well.
                h.Check(Apply(new MagicModel(profile), cmds).SequenceEqual(log), $"a second fresh model gives the same log ({profile}): {name}");
            }

            // Replay of the recorded stream is also what a restore must agree with: a snapshot taken midway and a fresh model fed the rest.
            var cmds1 = streams[1].Cmds;
            var half = new MagicModel(profile);
            Apply(half, cmds1.Take(8));
            var resumed = new MagicModel(profile);
            var ok = resumed.TryRestore(SnapshotJson.Parse(JsonNode.Parse(Final(half))));
            Apply(resumed, cmds1.Skip(8));
            var whole = new MagicModel(profile);
            Apply(whole, cmds1);
            h.Check(ok && Final(resumed) == Final(whole), $"snapshot midway + the remaining commands equals the whole stream ({profile})");
        }

        // Advance-sequence semantics. Legacy: pinned as they were (a jump is accepted). Boundary: D147, a jump is refused whole.
        var stepped = new MagicModel(SchedulerProfile.LegacySameBoundary);
        var steppedLog = Apply(stepped, new[] { Spawn(wait, "amber") }.Concat(Enumerable.Range(1, 4).Select(b => Advance(b))));
        var jumped = new MagicModel(SchedulerProfile.LegacySameBoundary);
        var jumpedLog = Apply(jumped, new[] { Spawn(wait, "amber"), Advance(4) });
        h.Check(Final(stepped) == Final(jumped) && Heats(steppedLog) == Heats(jumpedLog) && Heats(steppedLog) == 1,
            "legacy: wait@1 graph (heat after 2 beats): Advance(1) x4 and Advance(4) end in the same snapshot with one heat");
        var bStepped = new MagicModel(SchedulerProfile.Boundary1);
        var bSteppedLog = Apply(bStepped, new[] { Spawn(wait, "amber") }.Concat(Enumerable.Range(1, 4).Select(b => Advance(b))));
        var bJumped = new MagicModel(SchedulerProfile.Boundary1);
        var bJumpedLog = Apply(bJumped, new[] { Spawn(wait, "amber"), Advance(4) });
        var spawnOnly = new MagicModel(SchedulerProfile.Boundary1);
        Apply(spawnOnly, new[] { Spawn(wait, "amber") });
        h.Check(Heats(bSteppedLog) == 1 && bStepped.Beat == 4 && Heats(bJumpedLog) == 0 && bJumped.Beat == 0 && Final(bJumped) == Final(spawnOnly),
            "boundary (D147): the wait graph heats once when stepped 1..4; Advance(4) in one call is refused and leaves the spawn state untouched");

        // DESIGN 4.x (wait@2): "a jump in time is not replayed: one tick fires at the new beat and the next is scheduled from it" [D76].
        // In the legacy profile the outcome of a repeating wait therefore depends on the Advance sequence, not only on the final beat.
        (int Heats, int Temp, int Mana, string Inst) Keep(SchedulerProfile profile, int stride, int last)
        {
            var mm = new MagicModel(profile);
            var lg = Apply(mm, new[] { Spawn(keep, "amber") }.Concat(Enumerable.Range(1, last / stride).Select(b => Advance(b * stride))));
            var inst = mm.Instances().Select(x => $"{x.Id}:{x.Status}:{string.Join(",", x.Pending.Select(d => d.Due + "/" + d.Left))}");
            var temp = mm.TryGetTarget("amber", out var amber) ? amber.Temperature : -1;
            return (Heats(lg), temp, mm.Mana, string.Join(";", inst));
        }
        var legacyP = SchedulerProfile.LegacySameBoundary;
        var s1 = Keep(legacyP, 1, 60);
        h.Check(s1.Heats == 8 && s1.Temp == 100 && s1.Mana == 84 && s1.Inst == "1:Done:",
            "legacy: keep-warm stepped 1..60: twelve ticks, eight heats until the target reads warm, the loop ends (instance done)");
        foreach (var stride in new[] { 2, 3, 5 })
            h.Check(Keep(legacyP, stride, 60) == s1, $"legacy: keep-warm in strides of {stride} beats to beat 60 ends exactly as stepping (every tick still fires once)");
        var s15 = Keep(legacyP, 15, 60);
        h.Check(s15.Heats == 4 && s15.Temp == 60 && s15.Mana == 92 && s15.Inst == "1:Active:61/7",
            "legacy: keep-warm in jumps of 15: one tick per jump (4 heats), 8 ticks lost to the jump and the loop is still running at beat 60");
        var s60 = Keep(legacyP, 60, 60);
        h.Check(s60.Heats == 1 && s60.Temp == 30 && s60.Mana == 98 && s60.Inst == "1:Active:61/10",
            "legacy: keep-warm Advance(60) in one call: a single tick, the next scheduled from beat 60");
        h.Check(Keep(legacyP, 4, 4) != Keep(legacyP, 1, 4) && Keep(legacyP, 1, 4).Heats == 4 && Keep(legacyP, 4, 4).Heats == 1,
            "legacy: Advance(1) x4 differs from Advance(4) for a repeating wait: 4 ticks against 1 (the sequence matters; no catch-up)");
        h.Check(Keep(legacyP, 1, 60) != Keep(legacyP, 60, 60) && Keep(legacyP, 1, 60).Inst != Keep(legacyP, 60, 60).Inst,
            "legacy: so the same final beat gives different snapshots: stepped 1..60 is done, one jump of 60 is still active with ticks left");

        // Boundary profile, derived from D141 and D147 (not from output). Ticks at boundaries 1..12; the reading at boundary t sees
        // the heats executed up to t-1, and the reaction decided at t executes at t+1, so the first heat lands at boundary 2 and the
        // reading at tick t is 20 + 10*max(0, t-2) (amber, +10 per heat). A tick heats while that reading is below 100, i.e. ticks
        // 1..9: nine heats, 110, 18 mana. Tick 10 reads 100 (hot) and only remembers; tick 12 reads the latch as hot and does nothing.
        // The loop has no delivery left after boundary 12, so the instance is done.
        var bP = SchedulerProfile.Boundary1;
        var b1 = Keep(bP, 1, 60);
        h.Check(b1.Heats == 9 && b1.Temp == 110 && b1.Mana == 82 && b1.Inst == "1:Done:",
            "boundary: keep-warm stepped 1..60: nine heats (one beat of reaction lag over the legacy eight), 110, instance done");
        h.Check(Keep(bP, 1, 4).Heats == 3,
            "boundary: four beats of keep-warm hold three executed heats (the first reaction lands at boundary 2, D141)");
        var untouched = (Heats: 0, Temp: 20, Mana: 100, Inst: "1:Active:1/11");
        foreach (var stride in new[] { 2, 3, 5, 15, 60 })
            h.Check(Keep(bP, stride, 60) == untouched,
                $"boundary (D147): keep-warm advanced in strides of {stride}: every call is refused, the spawn state is untouched");
        h.Check(Keep(bP, 1, 60) != Keep(bP, 60, 60),
            "boundary: a final beat can only be reached by passing every boundary, so a jump never gives a different outcome, it gives none");
        return h.Report();
    }
}
