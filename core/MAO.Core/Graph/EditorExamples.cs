namespace MAO.Core;

/// <summary>
/// Lab examples built only from editor operations, so they exercise exactly what a player can do. Node ids and edge
/// order match scenarios GS01-style/GS21 in contracts/spell-graph. Not designs, not balance: demonstration graphs.
/// </summary>
public static class EditorExamples
{
    public static readonly string[] Names = { "heat-after-wait", "keep-warm" };

    public static GraphEditResult Build(GraphEditor ed, string name)
    {
        ed.Reset();
        switch (name)
        {
            case "heat-after-wait": return HeatAfterWait(ed);
            case "keep-warm": return KeepWarm(ed);
            default: return new(GraphReason.UnknownNodeKind, name);
        }
    }

    private static GraphEditResult Run(params GraphEditResult[] steps)
    {
        foreach (var s in steps) if (!s.Ok) return s;
        return new(GraphReason.None);
    }

    /// <summary>start -> wait 2 beats -> heat the found target.</summary>
    public static GraphEditResult HeatAfterWait(GraphEditor ed) => Run(
        ed.AddNode("find@1", 0, 120, "f"),
        ed.AddNode("wait@1", 220, 0, "w"), ed.SetParam("w", "beats", 2),
        ed.AddNode("heat@1", 440, 0, "h"),
        ed.Connect("start.out", "w.in"), ed.Connect("w.out", "h.in"), ed.Connect("f.target", "h.target"));

    /// <summary>GS21: read, compare, when, heat every beat for 12 beats, with a remembered latch for hysteresis.</summary>
    public static GraphEditResult KeepWarm(GraphEditor ed)
    {
        var steps = new System.Collections.Generic.List<GraphEditResult>
        {
            ed.AddNode("wait@2", 220, 0, "wt"), ed.SetParam("wt", "beats", 1), ed.SetParam("wt", "repeat", 12),
            ed.AddNode("find@1", 0, 120, "f"),
            ed.AddNode("read@1", 220, 120, "r"),
            ed.AddNode("const@1", 0, 240, "k50"), ed.SetParam("k50", "value", 50),
            ed.AddNode("const@1", 0, 360, "k100"), ed.SetParam("k100", "value", 100),
            ed.AddNode("compare@1", 440, 120, "c1"),
            ed.AddNode("compare@1", 440, 240, "c2"),
            ed.AddNode("recall@1", 220, 360, "rc"), ed.SetParam("rc", "cell", "mode"),
            ed.AddNode("compare@1", 440, 360, "c3"),
            ed.AddNode("when@1", 660, 0, "wlat"),
            ed.AddNode("when@1", 880, 0, "whi"),
            ed.AddNode("when@1", 880, 240, "wlo"),
            ed.AddNode("heat@1", 1100, 0, "ha"),
            ed.AddNode("heat@1", 1100, 240, "hb"),
            ed.AddNode("remember@2", 220, 480, "m0"), ed.SetParam("m0", "cell", "mode"),
            ed.AddNode("remember@2", 1100, 120, "ma"), ed.SetParam("ma", "cell", "mode"),
            ed.AddNode("remember@2", 1100, 360, "mb"), ed.SetParam("mb", "cell", "mode"),
        };
        void C(string a, string b) => steps.Add(ed.Connect(a, b));
        C("start.out", "wt.in"); C("start.out", "m0.in"); C("wt.out", "wlat.in");
        C("wlat.yes", "whi.in"); C("wlat.no", "wlo.in"); C("whi.yes", "ha.in"); C("whi.no", "ma.in");
        C("wlo.yes", "hb.in"); C("wlo.yes", "mb.in");
        C("f.target", "r.target"); C("f.target", "ha.target"); C("f.target", "hb.target");
        C("r.obs", "c1.lhs"); C("k50.value", "c1.rhs"); C("r.obs", "c2.lhs"); C("k100.value", "c2.rhs");
        C("rc.obs", "c3.lhs"); C("k50.value", "c3.rhs");
        C("c1.result", "wlo.cond"); C("c2.result", "whi.cond"); C("c3.result", "wlat.cond");
        C("r.obs", "m0.value"); C("r.obs", "ma.value"); C("r.obs", "mb.value");
        return Run(steps.ToArray());
    }
}
