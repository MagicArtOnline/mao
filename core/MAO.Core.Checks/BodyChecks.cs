using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// The catalogue of lab bodies (DESIGN 3.7): the three original bodies keep their ids and numbers, every body answers heat, push and read by the
/// ordinary rules, and a snapshot changes its format only when a body beyond the first three has changed.
/// </summary>
static class BodyChecks
{
    static readonly Env On = new(true, true);
    static readonly SpellAction[] Heat = { SpellAction.Heat };
    static readonly SpellAction[] Push = { SpellAction.Push };

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static SpellGraph Graph(string json) => GraphJson.Parse(JsonNode.Parse(json))!;

    static SpellGraph Act(string kind, string id) => Graph($$$"""
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"{{{id}}}"}},{"id":"a","kind":"{{{kind}}}"}],
         "edges":[{"from":"start.out","to":"a.in"},{"from":"f.target","to":"a.target"}]}
        """);

    static SpellGraph Read(string id) => Graph($$$"""
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"{{{id}}}"}},
         {"id":"r","kind":"read@2","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},
         {"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"}],
         "edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},
                  {"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"}]}
        """);

    static MagicSnapshot With(MagicSnapshot s, int version, IReadOnlyDictionary<string, TargetState> bodies, SourceSnapshot? source = null) =>
        new(version, s.Mana, s.CastCount, s.Targets, s.Beat, s.NextInstanceId, s.Instances ?? Array.Empty<InstanceInfo>(), s.Zones, source, bodies);

    static Dictionary<string, TargetState> One(string id, int temperature, int capacity, bool movable) => new() { [id] = new(temperature, capacity, movable) };

    public static bool Run()
    {
        var h = new Harness("GRAPH-BODIES");
        var extra = LabBodies.All.Where(b => !b.InEverySnapshot).ToList();

        // ---- the table itself
        h.Check(string.Join(";", LabBodies.All.Where(b => b.InEverySnapshot).Select(b => $"{b.Id},{b.HeatCapacity},{b.Movable}")) ==
                "amber,2,True;slate,4,True;bench,10,False", "the three original bodies keep their ids and numbers");
        h.Check(LabBodies.All.Select(b => b.Id).Distinct().Count() == LabBodies.All.Count && LabBodies.All.All(b => !ThermalZones.IsZone(b.Id)) &&
                extra.Any(b => b.Movable) && extra.Any(b => !b.Movable), "ids are unique, none is a thermal zone, and there are movable and fixed new bodies");
        h.Check(LabBodies.All.All(b => b.HeatCapacity >= 1 && b.HeatCapacity <= Tunables.HeatEnergy), "every capacity lets one heat change the temperature by at least one degree");
        h.Check(LabBodies.TryGet("crate", out var first) && LabBodies.TryGet("crate_2", out var second) && !LabBodies.TryGet("crate_1", out _) && !LabBodies.TryGet("crate_6", out _) &&
                first.HeatCapacity == second.HeatCapacity && first.Movable == second.Movable, "things of a kind are numbered from the second on and share their numbers");
        var two = new MagicModel();
        two.Cast(Heat, "crate_2", true);
        h.Check(two.Snapshot().Bodies.Keys.Single() == "crate_2" && two.TryGetTarget("crate", out var still) && still.Temperature == Tunables.InitialTemperature,
            "each of a kind is a body of its own: only the heated one is warm and saved");
        h.Check(LabBodies.TryGet("crate", out var found) && found.Id == "crate" && !LabBodies.TryGet("ghost", out _) && !LabBodies.TryGet(null, out _), "lookup by id; an unknown id is no body");

        // ---- every body answers all three verbs, through a recipe and through a graph
        foreach (var b in LabBodies.All)
        {
            var cast = new MagicModel();
            var spawned = new MagicModel();
            var heated = cast.Cast(Heat, b.Id, true)[0];
            spawned.Spawn(Act("heat@1", b.Id), null, On);
            cast.TryGetTarget(b.Id, out var t);
            var heatOk = heated.Status == CastStatus.Applied && t.Temperature == Tunables.InitialTemperature + Tunables.HeatEnergy / b.HeatCapacity &&
                         LabBodies.All.All(o => o.Id == b.Id || (cast.TryGetTarget(o.Id, out var other) && other.Temperature == Tunables.InitialTemperature));
            var beforePush = cast.Mana;
            var pushed = cast.Cast(Push, b.Id, true)[0];
            spawned.Spawn(Act("push@1", b.Id), null, On);
            var pushOk = b.Movable
                ? pushed.Status == CastStatus.Applied && pushed.Impulse == Tunables.PushImpulse && cast.Mana < beforePush
                : pushed.Status == CastStatus.InvalidMovementOrReaction && pushed.Impulse == 0 && cast.Mana == beforePush;
            spawned.TryGetTarget(b.Id, out var viaGraph);
            var read = new MagicModel().Spawn(Read(b.Id), null, On).Trace.Reads[0];
            var readOk = !read.Absent && read.Band == "cold";
            h.Check(heatOk && pushOk && readOk && viaGraph.Temperature == t.Temperature && spawned.Mana == cast.Mana,
                $"{b.Id}: heat changes it alone by H/C, push {(b.Movable ? "moves it" : "is refused without cost")}, a read gives a band, recipe and graph agree");
        }
        var hot = new MagicModel();
        var crate = LabBodies.All.First(b => b.Id == "crate");
        hot.TryRestore(With(hot.Snapshot(), 5, One("crate", 199, crate.HeatCapacity, true)));
        var mana = hot.Mana;
        h.Check(hot.Cast(Heat, "crate", true)[0].Status == CastStatus.ThermalLimit && hot.Mana == mana, "the thermal cap holds for a new body, without cost");

        // ---- formats: only a changed new body makes a version 5
        var old = new MagicModel();
        old.Cast(Heat, "amber", true); old.Cast(Push, "crate", true);
        var o1 = old.Snapshot();
        h.Check(o1.Version == 1 && o1.Targets.Count == 3 && o1.Bodies.Count == 0 && !State(old).Contains("bodies"), "with the new bodies untouched (a push changes no state here) the format stays version 1 with three targets");
        old.Cast(Heat, "potside", true);
        h.Check(old.Snapshot().Version == 3, "zones alone stay version 3");
        old.Cast(Heat, "crate", true);
        var s5 = old.Snapshot();
        h.Check(s5.Version == 5 && s5.Targets.Count == 3 && s5.Bodies.Keys.Single() == "crate" && s5.Zones.Count == 1 && s5.Source is null, "a heated new body is version 5: three targets, the zone and the one changed body");
        var back = new MagicModel();
        h.Check(back.TryRestore(SnapshotJson.Parse(JsonNode.Parse(State(old)))) && State(back) == State(old), "version 5 round trip through text is exact");
        h.Check(back.TryRestore(o1) && back.TryGetTarget("crate", out var reset) && reset.Temperature == Tunables.InitialTemperature, "an older snapshot loads with the new bodies at their defaults, also over a model that had heated one");

        var running = new MagicModel();
        var ed = new GraphEditor();
        EditorExamples.Build(ed, "keep-warm");
        running.Spawn(ed.ToSpellGraph(), "barrel", On);
        for (var beat = 1; beat <= 4; beat++) running.Advance(beat, On);
        var copy = new MagicModel();
        var ran = copy.TryRestore(SnapshotJson.Parse(JsonNode.Parse(State(running))));
        for (var beat = 5; beat <= 12; beat++) { running.Advance(beat, On); copy.Advance(beat, On); }
        h.Check(ran && running.Snapshot().Version == 5 && State(copy) == State(running), "a running spell with memory on a new body is saved in version 5 and runs on identically");

        // ---- a ledger-backed model
        var ledger = new MagicModel(SchedulerProfile.Boundary1, SourceProfile.LedgerUnbound);
        ledger.Cast(Heat, "amber", true);
        var l4 = ledger.Snapshot();
        ledger.Cast(Heat, "crate", true);
        var l5 = ledger.Snapshot();
        var ledgerCopy = new MagicModel(SchedulerProfile.Boundary1, SourceProfile.LedgerUnbound);
        h.Check(l4.Version == 4 && l5.Version == 5 && l5.Source is not null && ledgerCopy.TryRestore(SnapshotJson.Parse(JsonNode.Parse(State(ledger)))) && State(ledgerCopy) == State(ledger),
            "a ledger model stays version 4 until a new body changes, then writes version 5 with its source block and restores it exactly");
        h.Check(!new MagicModel().TryRestore(l5) && ledgerCopy.TryRestore(s5) && ledgerCopy.Mana == s5.Mana, "a pool refuses a source block in version 5 too; a ledger maps a version 5 without one");

        // ---- refusals: whole, live model unchanged
        var live = new MagicModel();
        live.Cast(Heat, "log", true);
        var liveText = State(live);
        void Refused(string label, MagicSnapshot bad) => h.Check(!live.TryRestore(bad) && State(live) == liveText, "refused, nothing changed: " + label);
        var c = crate.HeatCapacity;
        var none = new Dictionary<string, TargetState>();
        foreach (var version in new[] { 1, 2, 3 }) Refused($"bodies in version {version}", With(s5, version, s5.Bodies));
        Refused("version 5 without bodies", With(s5, 5, none));
        Refused("version 6", With(s5, 6, s5.Bodies));
        Refused("an unknown body", With(s5, 5, One("ghost", 30, 2, true)));
        Refused("an original body in the bodies section", With(s5, 5, One("amber", 30, 2, true)));
        Refused("a zone in the bodies section", With(s5, 5, One("potside", 30, Tunables.PotSideHeatCapacity, false)));
        Refused("another capacity", With(s5, 5, One("crate", 30, c + 1, true)));
        Refused("another mobility", With(s5, 5, One("crate", 30, c, false)));
        Refused("below the initial temperature", With(s5, 5, One("crate", 19, c, true)));
        Refused("above the cap", With(s5, 5, One("crate", 201, c, true)));
        var four = s5.Targets.ToDictionary(p => p.Key, p => p.Value);
        four["crate"] = new TargetState(30, c, true);
        Refused("a new body among the targets", new MagicSnapshot(5, 90, 1, four, 0, 1, null, null, null, s5.Bodies));
        h.Check(!ledgerCopy.TryRestore(With(l5, 4, l5.Bodies, l5.Source)), "refused by a ledger: bodies in version 4");
        return h.Report();
    }
}
