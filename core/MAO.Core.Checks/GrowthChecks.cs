using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Experience and level (DESIGN 3.10): first times count most, repeats fade to nothing, a level only makes the store larger, and snapshot
/// version 7 holds deeds and nothing that could contradict them.
/// </summary>
static class GrowthChecks
{
    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static MagicModel Seasoned()
    {
        var m = new MagicModel();
        foreach (var kind in DeedKinds.All)
            foreach (var subject in new[] { "stone", "wood", "metal" })
                for (var i = 0; i < 3; i++) m.Learn(kind.Id, subject, 1000 + i, "hills");
        return m;
    }

    static MagicSnapshot With(MagicSnapshot s, GrowthSnapshot? g, int? version = null, int? mana = null) =>
        new(version ?? s.Version, mana ?? s.Mana, s.CastCount, s.Targets, s.Beat, s.NextInstanceId, s.Instances ?? Array.Empty<InstanceInfo>(), s.Zones, s.Source, s.Bodies, s.Absorption, g);

    static GrowthSnapshot One(string key, int count = 1, long when = 0, string where = "") => new(new Dictionary<string, Deed> { [key] = new(count, when, where) });

    public static bool Run()
    {
        var h = new Harness("GROWTH");

        // ---- what gives experience
        var m = new MagicModel();
        h.Check(m.Level == 1 && m.Experience == 0 && m.Capacity == Tunables.MaxMana && m.Snapshot().Version == MagicModel.Version, "a new character is level 1, and one that learned nothing keeps snapshot version 1");
        var got = new List<int>();
        for (var i = 0; i < 8; i++) got.Add(m.Learn("heat", "stone").Experience);
        h.Check(got[0] == Tunables.HeatDeed && got[1] == got[0] / 2 && got[2] == got[1] / 2 && got[^1] == 0, "the same act gives half as much each time and then nothing: " + string.Join(", ", got));
        h.Check(m.Learn("heat", "wood").Experience == Tunables.HeatDeed && m.Learn("push", "stone").First, "another material and another act are first times again");
        h.Check(m.Learn("land", "ridge").Experience == Tunables.LandDeed && m.Learn("land", "ridge") is { Experience: 0, First: false }, "a land is found once");
        var before = State(m);
        h.Check(m.Learn("dance", "stone").Experience == 0 && m.Learn("heat", "").Experience == 0 && m.Learn("heat", null).Experience == 0 && m.Learn("heat", "Not An Id").Experience == 0
            && m.Learn("heat", "clay", -1).Experience == 0 && m.Learn("heat", "clay", 0, "Far Away").Experience == 0 && State(m) == before, "what the core does not know, or cannot save, teaches nothing and leaves no trace");

        // ---- the level
        var climber = new MagicModel();
        climber.TrySpend(40);
        var (levels, store, steady, whole) = (1, Tunables.MaxMana, true, true);
        for (var i = 0; i < 400; i++)
        {
            var step = climber.Learn("land", "l" + i);
            levels += step.Levels; store += step.Store;
            if (step.Levels < 0 || step.Store < 0 || (step.Levels > 0) != (step.Store > 0) || climber.Level != levels || climber.Capacity != store) steady = false;
            if (climber.Mana != Tunables.MaxMana - 40) whole = false;
        }
        h.Check(steady && levels > 30, $"experience only ever raises, every level enlarges the store, and nothing stops at a highest level (reached {levels})");
        h.Check(whole, "a level makes the store larger, never fuller");
        var ladder = true;
        for (var level = 1; level < 300; level++)
            if (Growth.TotalFor(level + 1) - Growth.TotalFor(level) != Growth.CostOf(level) || Growth.CostOf(level + 1) <= Growth.CostOf(level)
                || Growth.LevelAt(Growth.TotalFor(level)) != level || Growth.LevelAt(Growth.TotalFor(level + 1) - 1) != level || Growth.StoreAt(level + 1) < Growth.StoreAt(level)) ladder = false;
        h.Check(ladder && Growth.StoreAt(int.MaxValue) == Tunables.LargestStore - Tunables.MaxMana, "each level costs more than the last, begins exactly at its sum, and the store stays a sane number at any level");

        // ---- beside training
        var trained = new MagicModel();
        for (var i = 0; i < 60_000; i++) trained.Absorb("open", 0, Posture.Focused);
        h.Check(trained.TrainingGain == Tunables.MaxCapacityGain && trained.Capacity == Tunables.MaxMana + trained.TrainingGain, "training reaches its own cap without any level");
        trained.Learn("land", "a"); trained.Learn("land", "b"); trained.Learn("place", "roots");
        h.Check(trained.TrainingGain == Tunables.MaxCapacityGain && trained.LevelGain > 0 && trained.Capacity == Tunables.MaxMana + trained.TrainingGain + trained.LevelGain, "levels add beside training and neither uses up the other");
        for (var i = 0; i < 60_000; i++) trained.Absorb("frost", 100, Posture.Resting);
        h.Check(trained.Mana == trained.Capacity, "the larger store can be filled to the top");

        // ---- snapshot version 7
        var copy = new MagicModel();
        h.Check(trained.Snapshot() is { Version: MagicModel.SnapshotVersion7, Absorption: not null } && copy.TryRestore(SnapshotJson.Parse(JsonNode.Parse(State(trained)))) && State(copy) == State(trained)
            && copy.Level == trained.Level && copy.Capacity == trained.Capacity, "level, store and training come back exactly");
        var a = Seasoned();
        var b = new MagicModel();
        h.Check(b.TryRestore(SnapshotJson.Parse(JsonNode.Parse(State(a)))) && b.Experience == a.Experience && b.Deeds["heat:stone"] is { Count: 3, When: 1000, Where: "hills" }, "every deed keeps its count, its first moment and its land");
        h.Check(a.Learn("heat", "stone").Experience == b.Learn("heat", "stone").Experience && State(a) == State(b), "a loaded character goes on learning exactly like the one that was saved");
        var six = new MagicModel();
        six.TrySpend(5);
        six.Absorb("open", 0, Posture.Focused);
        var old = six.Snapshot();
        h.Check(old.Version == MagicModel.SnapshotVersion6 && b.TryRestore(old) && b.Level == 1 && b.Deeds.Count == 0 && b.Capacity == Tunables.MaxMana && State(b) == State(six), "an older save opens at level 1 and is written unchanged");
        var plain = new MagicModel().Snapshot();
        h.Check(b.TryRestore(plain) && b.Level == 1 && State(b) == State(new MagicModel()), "and so does the oldest");

        // ---- damaged saves
        var good = Seasoned();
        var s = good.Snapshot();
        var live = State(good);
        void Refused(string label, MagicSnapshot bad) => h.Check(!good.TryRestore(bad) && State(good) == live, "refused, nothing changed: " + label);
        Refused("version 7 without its block", With(s, null));
        Refused("version 7 with an empty block", With(s, new GrowthSnapshot(new Dictionary<string, Deed>())));
        Refused("the block in version 6", With(s, s.Growth, 6));
        Refused("the block in version 3", With(s, s.Growth, 3));
        Refused("version 8", With(s, s.Growth, 8));
        Refused("more mana than these deeds give room for", With(s, s.Growth, null, good.Capacity + 1));
        Refused("a store of a level that was not earned", With(s, One("heat:stone"), null, Tunables.MaxMana + 1));
        Refused("an unknown deed", With(s, One("dance:stone")));
        Refused("a deed without a subject", With(s, One("heat:")));
        Refused("a deed without a kind", With(s, One("stone")));
        Refused("a subject that is no id", With(s, One("heat:Big Stone")));
        Refused("a deed done no times", With(s, One("heat:stone", 0)));
        Refused("a deed done impossibly often", With(s, One("heat:stone", int.MaxValue)));
        Refused("a moment before all time", With(s, One("heat:stone", 1, -1)));
        Refused("a moment after all time", With(s, One("heat:stone", 1, long.MaxValue)));
        Refused("a land that is no id", With(s, One("heat:stone", 1, 0, "Over There")));
        Refused("more deeds than fit", With(s, new GrowthSnapshot(Enumerable.Range(0, Tunables.MaxDeeds + 1).ToDictionary(i => "land:l" + i, _ => new Deed(1, 0, "")))));
        return h.Report();
    }
}
