using System.Text.Json.Nodes;
using MAO.Core;

/// <summary>
/// Thermal zones and typed observations (D145, DESIGN 3.6): what the scenario file cannot express, namely that nothing changes for a model
/// that never uses the feature, that a restore refuses every malformed zone or typed cell whole, that a range never hides an exact number,
/// and that the safe trace says exactly what the runtime produced. GS60-GS67 carry the expected timings and values.
/// </summary>
static class ThermalChecks
{
    static readonly Env On = new(true, true);
    static readonly Env Off = new(false, true);
    static SpellGraph Graph(string json) => GraphJson.Parse(JsonNode.Parse(json))!;
    /// <summary>Mana and every temperature: what a refused action must not change (the cast counter does count a refused cast).</summary>
    static string Phys(MagicModel m)
    {
        var sn = m.Snapshot();
        return m.Mana + ";" + string.Join(",", sn.Targets.OrderBy(k => k.Key).Select(k => k.Key + k.Value.Temperature)) + ";" +
               string.Join(",", sn.Zones.OrderBy(k => k.Key).Select(k => k.Key + k.Value.Temperature));
    }

    static string State(MagicModel m) => SnapshotJson.ToJson(m.Snapshot()).ToJsonString();

    static string ReadGraph(string kind, string target) => $$$"""
        {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"{{{target}}}"}},
         {"id":"r","kind":"{{{kind}}}","params":{"property":"temperature"}},{"id":"k","kind":"const@1","params":{"type":"temperature","value":50}},
         {"id":"c","kind":"compare@1","params":{"op":"lt"}},{"id":"g","kind":"when@1"}],
         "edges":[{"from":"f.target","to":"r.target"},{"from":"r.obs","to":"c.lhs"},{"from":"k.value","to":"c.rhs"},
                  {"from":"c.result","to":"g.cond"},{"from":"start.out","to":"g.in"}]}
        """;

    static MagicSnapshot With(MagicSnapshot s, int version, IReadOnlyDictionary<string, TargetState> zones) =>
        new(version, s.Mana, s.CastCount, s.Targets, s.Beat, s.NextInstanceId, s.Instances ?? Array.Empty<InstanceInfo>(), zones);

    public static bool Run()
    {
        var h = new Harness("THERMAL");
        var b = SchedulerProfile.Boundary1;
        var heat = new[] { SpellAction.Heat };

        // ---- nothing changes without the feature
        var plain = new MagicModel(b);
        plain.Cast(heat, "amber", true);
        h.Check(plain.Snapshot().Version == MagicModel.Version && plain.Snapshot().Zones.Count == 0 && !State(plain).Contains("zones"),
            "a model that never touches a zone writes the same snapshot as before: version 1, no zones key");
        var legacyRead = new MagicModel(b);
        var lt = legacyRead.Spawn(Graph(ReadGraph("read@1", "amber")), "amber", On).Trace;
        h.Check(lt.Reads.Count == 1 && lt.Reads[0].Typed is null && !State(legacyRead).Contains("method"),
            "read@1 stays a legacy observation: no typed details in the trace, none in a snapshot");
        var legacyProjection = TraceProjection.Project(lt, new TraceContext(1, "r", 0, TraceDisclosure.Full));
        h.Check(legacyProjection.Count > 0 && legacyProjection.All(e => e.Fields.Keys.All(k => !k.StartsWith("observed.region") && !k.StartsWith("observed.method") &&
                !k.StartsWith("observed.sampled") && !k.StartsWith("observed.valid") && !k.StartsWith("observed.unknown"))),
            "a legacy read projects exactly the fields it did before");

        // ---- one dose, different capacity; the legacy Cast path reaches zones too
        var m = new MagicModel();
        var rows = m.Cast(heat, "potside", true);
        h.Check(rows[0].Status == CastStatus.Applied && m.TryGetTarget("potside", out var side) && side.Temperature == 20 + 20 / Tunables.PotSideHeatCapacity &&
                m.TryGetTarget("potbase", out var baseZ) && baseZ.Temperature == 20 && m.Mana == 98,
            "a heat on potside changes potside by H/C and leaves potbase at its own state");
        var s = m.Snapshot();
        h.Check(s.Version == MagicModel.SnapshotVersion3 && s.Zones.Count == 1 && s.Zones.ContainsKey("potside") && s.Targets.Count == 3,
            "a changed zone is saved as version 3 in its own section; the three bodies are untouched");
        var back = new MagicModel();
        h.Check(back.TryRestore(s) && State(back) == State(m), "a snapshot with a zone restores to the same bytes");
        var before = Phys(m);
        var water = m.Cast(heat, "water", true);
        h.Check(water[0].Status == CastStatus.ZoneNotAccessible && Phys(m) == before, "a heat on the interior zone is refused and changes nothing, not even the mana");
        h.Check(m.Cast(new[] { SpellAction.Push }, "potside", true)[0].Status == CastStatus.InvalidMovementOrReaction && Phys(m) == before,
            "a zone is not movable: a push is refused with no debit");
        h.Check(m.Cast(heat, "potside", false)[0].Status == CastStatus.OutOfContact && Phys(m) == before, "no contact, no heat, no debit");

        // ---- restore refuses a malformed zone section whole
        var good = new Dictionary<string, TargetState> { ["potside"] = new(26, Tunables.PotSideHeatCapacity, false) };
        var snap = new MagicModel().Snapshot();
        var restoreBase = new MagicModel(); restoreBase.Cast(heat, "amber", true);
        var baseline = State(restoreBase);
        void Refuses(string label, MagicSnapshot bad) =>
            h.Check(!restoreBase.TryRestore(bad) && State(restoreBase) == baseline, "restore refuses " + label + " and keeps the live state");
        Refuses("a zone in a version 1 snapshot", With(snap, 1, good));
        Refuses("a zone in a version 2 snapshot", With(snap, MagicModel.SnapshotVersion, good));
        Refuses("an unknown zone id", With(snap, 3, new Dictionary<string, TargetState> { ["pot"] = new(26, 3, false) }));
        Refuses("a body id in the zone section", With(snap, 3, new Dictionary<string, TargetState> { ["amber"] = new(26, 2, true) }));
        Refuses("a zone with another capacity", With(snap, 3, new Dictionary<string, TargetState> { ["potside"] = new(26, 999, false) }));
        Refuses("a movable zone", With(snap, 3, new Dictionary<string, TargetState> { ["potside"] = new(26, 3, true) }));
        Refuses("a zone below the initial temperature", With(snap, 3, new Dictionary<string, TargetState> { ["potside"] = new(19, 3, false) }));
        Refuses("a zone above the thermal limit", With(snap, 3, new Dictionary<string, TargetState> { ["potside"] = new(201, 3, false) }));
        Refuses("a heated interior zone", With(snap, 3, new Dictionary<string, TargetState> { ["water"] = new(30, Tunables.WaterHeatCapacity, false) }));

        // ---- the observation is a range, never a number; the same table for every zone
        var exact = true;
        for (var t = Tunables.InitialTemperature; t <= Tunables.MaxTemperature; t++)
        {
            var mm = new MagicModel(b);
            var z = new Dictionary<string, TargetState> { ["potside"] = new(t, Tunables.PotSideHeatCapacity, false) };
            if (!mm.TryRestore(With(mm.Snapshot(), 3, z))) { exact = false; break; }
            var rd = mm.Spawn(Graph(ReadGraph("read@2", "potside")), null, On).Trace.Reads[0];
            if (rd.Absent || rd.Lo > t || rd.Hi < t || rd.Hi - rd.Lo < 1 || rd.Typed is null || rd.Typed.Region != "potside") { exact = false; break; }
        }
        h.Check(exact, "every readable temperature 20..200 gives a band that holds it and is wider than one value, in the zone that was read");

        // ---- unknown observations carry a reason, in the trace and in the safe view
        void Reason(string label, string kind, string target, Env env, ObservationReason want, string words)
        {
            var mm = new MagicModel(b);
            var tr = mm.Spawn(Graph(ReadGraph(kind, target)), null, env).Trace;
            var r = tr.Reads[0];
            var entry = TraceProjection.Project(tr, new TraceContext(1, "r", 0, TraceDisclosure.Full)).First(e => e.Kind == TraceKind.Read);
            h.Check(r.Absent && r.Typed!.Reason == want && tr.Decisions[0].Decision == GraphCondition.Unknown &&
                    entry.State == "nothing to read" && entry.Fields[TraceFields.ObservedUnknownBecause] == words &&
                    !entry.Fields.ContainsKey(TraceFields.ObservedBand) && !entry.Fields.ContainsKey(TraceFields.ObservedRange),
                label + ": unknown with a reason, no band, no range, the decision is unknown");
        }
        Reason("interior zone", "read@2", "water", On, ObservationReason.NotAccessible, "cannot be reached by touch");
        Reason("no contact", "read@2", "potside", Off, ObservationReason.NoContact, "no contact");
        Reason("no such zone", "read@2", "ghost", On, ObservationReason.NoSuchTarget, "no such target");

        // ---- the view says exactly what the runtime produced
        var live = new MagicModel(b);
        live.TryRestore(With(live.Snapshot(), 3, new Dictionary<string, TargetState> { ["potside"] = new(70, Tunables.PotSideHeatCapacity, false) }));
        var trace = live.Spawn(Graph(ReadGraph("read@2", "potside")), null, On).Trace;
        var read = trace.Reads[0];
        var e = TraceProjection.Project(trace, new TraceContext(1, "r", 0, TraceDisclosure.Full)).First(x => x.Kind == TraceKind.Read);
        h.Check(e.Fields[TraceFields.ObservedBand] == read.Band && e.Fields[TraceFields.ObservedRange] == $"{read.Lo}..{read.Hi}" &&
                e.Fields[TraceFields.ObservedRegion] == read.Typed!.Region && e.Fields[TraceFields.ObservedMethod] == read.Typed.Method &&
                e.Fields[TraceFields.ObservedSampledAt] == read.SampledAt.ToString() && e.Fields[TraceFields.ObservedValidFor] == read.Typed.ValidFor.ToString() &&
                !e.Fields.ContainsKey(TraceFields.ObservedUnknownBecause) && !e.Fields.Values.Any(v => v.Contains("70")),
            "the projected entry carries the runtime's band, range, zone, method, sample boundary and validity, and not the exact temperature");
        var hidden = TraceProjection.Project(trace, new TraceContext(1, "r", 0, TraceDisclosure.Hiding(TraceFields.ObservedRange, TraceFields.ObservedMethod)))
            .First(x => x.Kind == TraceKind.Read);
        h.Check(!hidden.Fields.ContainsKey(TraceFields.ObservedRange) && !hidden.Fields.ContainsKey(TraceFields.ObservedMethod) && hidden.Fields.ContainsKey(TraceFields.ObservedBand),
            "a disclosure hides a typed field by leaving it out, never blanked");

        // ---- a typed cell is validated on restore
        var kept = new MagicModel(b);
        kept.Spawn(Graph("""
            {"schema":"mao.spellgraph/1","nodes":[{"id":"start","kind":"start@1"},{"id":"f","kind":"find@1","params":{"id":"potside"}},
             {"id":"r","kind":"read@2","params":{"property":"temperature"}},{"id":"m","kind":"remember@2","params":{"cell":"c"}},{"id":"w","kind":"wait@1","params":{"beats":4}},
             {"id":"h","kind":"heat@1"}],
             "edges":[{"from":"f.target","to":"r.target"},{"from":"start.out","to":"m.in"},{"from":"r.obs","to":"m.value"},{"from":"m.done","to":"w.in"},{"from":"w.out","to":"h.in"},{"from":"f.target","to":"h.target"}]}
            """), null, On);
        kept.Advance(1, On);
        var ks = kept.Snapshot();
        h.Check(ks.Version == MagicModel.SnapshotVersion3 && ks.Instances![0].Cells[0].Value.Meta is { Region: "potside", Method: ThermalZones.TouchMethod } &&
                new MagicModel(b).TryRestore(ks), "a typed cell is saved with its zone, method and validity and restores");
        void CellRefused(string label, ObservationMeta? meta, bool absent, string band, int lo, int hi)
        {
            var i = ks.Instances![0];
            var cells = new List<KeyValuePair<string, CellValue>> { new("c", new CellValue(absent, band, lo, hi, 0, meta)) };
            var inst = new InstanceInfo(i.Id, i.Status, i.DormantReason, i.TargetId, i.Graph, i.Pending, cells);
            var bad = new MagicSnapshot(ks.Version, ks.Mana, ks.CastCount, ks.Targets, ks.Beat, ks.NextInstanceId, new[] { inst }, ks.Zones);
            var live2 = new MagicModel(b);
            h.Check(!live2.TryRestore(bad) && live2.Beat == 0, "restore refuses a typed cell " + label);
        }
        var T = ThermalZones.TouchMethod;
        CellRefused("with an unknown method", new ObservationMeta("potside", "x-ray", 3, ObservationReason.None), false, "cold", 0, 49);
        CellRefused("with a zero validity", new ObservationMeta("potside", T, 0, ObservationReason.None), false, "cold", 0, 49);
        CellRefused("with a range but a reason for not having one", new ObservationMeta("potside", T, 3, ObservationReason.Stale), false, "cold", 0, 49);
        CellRefused("with no range and no reason", new ObservationMeta("potside", T, 3, ObservationReason.None), true, "absent", 0, 0);
        CellRefused("with a bad region id", new ObservationMeta("not a valid id!!", T, 3, ObservationReason.None), false, "cold", 0, 49);
        CellRefused("with an undefined reason", new ObservationMeta("potside", T, 3, (ObservationReason)99), true, "absent", 0, 0);

        return h.Report();
    }
}
