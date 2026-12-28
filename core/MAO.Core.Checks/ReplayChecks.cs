using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// RuntimeReplay (issue 26): the model is a pure function of its command stream. A recorded stream (Spawn / Advance / Spend, each
/// with the Env it was made with) replayed on a fresh model gives the same trace rows and the same canonical snapshot after every
/// command. The same section pins what an Advance jump does compared with stepping beat by beat (audit finding C7 / ML06): the
/// stepped and jumped outcomes are asserted exactly as they are today. That is the current behaviour, not a design decision.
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

        foreach (var (name, cmds) in streams)
        {
            var recorded = new MagicModel();
            var log = Apply(recorded, cmds);
            // The stream is data: written as lines, read back, replayed on a fresh model.
            var lines = cmds.Select(c => c.Line).ToList();
            var replayed = new MagicModel();
            var log2 = Apply(replayed, lines.Select(Cmd.FromLine));
            h.Check(log.SequenceEqual(log2) && Final(recorded) == Final(replayed),
                $"replay equals the recording (rows and snapshot after each of {cmds.Count} commands): {name}");
            // A third model driven twice in a row with one more identical run stays deterministic as well.
            h.Check(Apply(new MagicModel(), cmds).SequenceEqual(log), $"a second fresh model gives the same log: {name}");
        }

        // Replay of the recorded stream is also what a restore must agree with: a snapshot taken midway and a fresh model fed the rest.
        {
            var cmds = streams[1].Cmds;
            var half = new MagicModel();
            Apply(half, cmds.Take(8));
            var resumed = new MagicModel();
            var ok = resumed.TryRestore(SnapshotJson.Parse(JsonNode.Parse(Final(half))));
            Apply(resumed, cmds.Skip(8));
            var whole = new MagicModel();
            Apply(whole, cmds);
            h.Check(ok && Final(resumed) == Final(whole), "snapshot midway + the remaining commands equals the whole stream");
        }

        // Advance-sequence semantics, pinned as they are.
        var stepped = new MagicModel();
        var steppedLog = Apply(stepped, new[] { Spawn(wait, "amber") }.Concat(Enumerable.Range(1, 4).Select(b => Advance(b))));
        var jumped = new MagicModel();
        var jumpedLog = Apply(jumped, new[] { Spawn(wait, "amber"), Advance(4) });
        h.Check(Final(stepped) == Final(jumped) && Heats(steppedLog) == Heats(jumpedLog) && Heats(steppedLog) == 1,
            "wait@1 graph (heat after 2 beats): Advance(1) x4 and Advance(4) end in the same snapshot with one heat");

        // DESIGN 4.x (wait@2): "a jump in time is not replayed: one tick fires at the new beat and the next is scheduled from it" [D76].
        // The outcome of a repeating wait therefore depends on the Advance sequence, not only on the final beat.
        (int Heats, int Temp, int Mana, string Inst) Keep(int stride, int last)
        {
            var mm = new MagicModel();
            var lg = Apply(mm, new[] { Spawn(keep, "amber") }.Concat(Enumerable.Range(1, last / stride).Select(b => Advance(b * stride))));
            var inst = mm.Instances().Select(x => $"{x.Id}:{x.Status}:{string.Join(",", x.Pending.Select(d => d.Due + "/" + d.Left))}");
            var temp = mm.TryGetTarget("amber", out var amber) ? amber.Temperature : -1;
            return (Heats(lg), temp, mm.Mana, string.Join(";", inst));
        }
        var s1 = Keep(1, 60);
        h.Check(s1.Heats == 8 && s1.Temp == 100 && s1.Mana == 84 && s1.Inst == "1:Done:",
            "keep-warm stepped 1..60: twelve ticks, eight heats until the target reads warm, the loop ends (instance done)");
        foreach (var stride in new[] { 2, 3, 5 })
            h.Check(Keep(stride, 60) == s1, $"keep-warm in strides of {stride} beats to beat 60 ends exactly as stepping (every tick still fires once)");
        var s15 = Keep(15, 60);
        h.Check(s15.Heats == 4 && s15.Temp == 60 && s15.Mana == 92 && s15.Inst == "1:Active:61/7",
            "keep-warm in jumps of 15: one tick per jump (4 heats), 8 ticks lost to the jump and the loop is still running at beat 60");
        var s60 = Keep(60, 60);
        h.Check(s60.Heats == 1 && s60.Temp == 30 && s60.Mana == 98 && s60.Inst == "1:Active:61/10",
            "keep-warm Advance(60) in one call: a single tick, the next scheduled from beat 60");
        h.Check(Keep(4, 4) != Keep(1, 4) && Keep(1, 4).Heats == 4 && Keep(4, 4).Heats == 1,
            "Advance(1) x4 differs from Advance(4) for a repeating wait: 4 ticks against 1 (the sequence matters; no catch-up)");
        h.Check(Keep(1, 60) != Keep(60, 60) && Keep(1, 60).Inst != Keep(60, 60).Inst,
            "so the same final beat gives different snapshots: stepped 1..60 is done, one jump of 60 is still active with ticks left");
        return h.Report();
    }
}
