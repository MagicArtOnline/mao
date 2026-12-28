using System;
using System.Collections.Generic;

namespace MAO.Core;

/// <summary>The fully validated state a snapshot would install. Nothing here touches a live model.</summary>
internal sealed class RestoredState
{
    public Dictionary<string, TargetState> Targets = new(StringComparer.Ordinal);
    public Dictionary<string, TargetState> Zones = new(StringComparer.Ordinal);
    public int Mana;
    public int CastCount;
    public List<GraphInstance> Instances = new();
    public int Beat;
    public int NextInstanceId = 1;
    /// <summary>The ledger-backed source a version 4 snapshot (or a mapped older one) describes; null for a pool model.</summary>
    public LedgerManaSource? Ledger;
}

/// <summary>
/// Pure validation of a <see cref="MagicSnapshot"/> (DESIGN 10.2): every field is checked and the candidate state is
/// built before any live state is replaced, so a refusal changes nothing. Extracted from MagicModel without a change
/// of rule (#35).
/// </summary>
internal static class SnapshotRestorer
{
    private const int Version = MagicModel.Version;
    private const int SnapshotVersion = MagicModel.SnapshotVersion;
    private const int SnapshotVersion3 = MagicModel.SnapshotVersion3;
    private const int SnapshotVersion4 = MagicModel.SnapshotVersion4;
    private const int MaxBeat = MagicModel.MaxBeat;

    /// <param name="ledgerRate">The lab rate of a ledger-backed model, null for the pool. Version 4 is read only by a ledger model, and a
    /// ledger model reads versions 1 to 3 by mapping them onto a fresh ledger.</param>
    internal static bool TryBuild(MagicSnapshot? snapshot, int? ledgerRate, out RestoredState restored)
    {
        restored = new RestoredState();
        if (snapshot is not null && (snapshot.Version == SnapshotVersion4) != (snapshot.Source is not null)) return false; // the source block is exactly version 4
        if (snapshot is null || (snapshot.Version != Version && snapshot.Version != SnapshotVersion && snapshot.Version != SnapshotVersion3 &&
                (snapshot.Version != SnapshotVersion4 || ledgerRate is null)) ||
            snapshot.Mana < 0 || snapshot.Mana > MagicModel.MaxMana || snapshot.CastCount < 0 || snapshot.CastCount > MagicModel.MaxCastCount)
            return false;
        var candidate = MagicModel.NewTargets();
        if (snapshot.Targets.Count != candidate.Count) return false;
        foreach (var pair in MagicModel.NewTargets())
        {
            if (!snapshot.Targets.TryGetValue(pair.Key, out var state) ||
                state.Temperature < Tunables.InitialTemperature || state.Temperature > MagicModel.MaxTemperature ||
                state.HeatCapacity != pair.Value.HeatCapacity || state.Movable != pair.Value.Movable)
                return false;
            candidate[pair.Key] = state;
        }
        // Thermal zones exist from version 3 on; each must be a known zone, never a body, with its own capacity (DESIGN 3.6).
        var zones = new Dictionary<string, TargetState>(StringComparer.Ordinal);
        if (snapshot.Zones is not null && snapshot.Zones.Count > 0)
        {
            if (snapshot.Version != SnapshotVersion3 && snapshot.Version != SnapshotVersion4) return false;
            foreach (var pair in snapshot.Zones)
            {
                if (!ThermalZones.TryDefault(pair.Key, out var def) || !ThermalZones.IsAccessible(pair.Key) || pair.Value.Temperature < Tunables.InitialTemperature ||
                    pair.Value.Temperature > MagicModel.MaxTemperature || pair.Value.HeatCapacity != def.HeatCapacity ||
                    pair.Value.Movable != def.Movable)
                    return false;
                zones[pair.Key] = pair.Value;
            }
        }
        var beat = 0;
        var nextId = 1;
        var instances = new List<GraphInstance>();
        if (snapshot.Version >= SnapshotVersion)
        {
            if (!TryRestoreInstances(snapshot, out instances)) return false;
            beat = snapshot.Beat;
            nextId = snapshot.NextInstanceId;
        }
        else if (snapshot.Beat != 0 || (snapshot.Instances != null && snapshot.Instances.Count > 0))
            return false; // a version 1 snapshot carries no runtime state [PT-8]

        LedgerManaSource? ledger = null;
        if (ledgerRate is { } rate)
        {
            ledger = LedgerManaSource.TryRestore(rate, snapshot.Mana, snapshot.Source, instances, beat, nextId);
            if (ledger is null) return false;
        }
        restored = new RestoredState
        {
            Targets = candidate,
            Zones = zones,
            Mana = snapshot.Mana,
            CastCount = snapshot.CastCount,
            Instances = instances,
            Beat = beat,
            NextInstanceId = nextId,
            Ledger = ledger
        };
        return true;
    }

    /// <summary>
    /// Version 2 runtime state (DESIGN 10.2). Builds the instances without touching the model; any inconsistency
    /// refuses the whole snapshot. An instance whose graph uses a node the build cannot run becomes dormant (OPEN-6).
    /// </summary>
    private static bool TryRestoreInstances(MagicSnapshot snapshot, out List<GraphInstance> result)
    {
        result = new List<GraphInstance>();
        if (snapshot.Beat < 0 || snapshot.Beat > MaxBeat || snapshot.NextInstanceId < 1) return false;
        var saved = snapshot.Instances;
        // Version 2 always carries its instance list (possibly empty); a bare "version 2" is not a snapshot of this build.
        if (saved is null) return false;
        if (saved.Count > GraphLimits.MaxActiveInstances + GraphLimits.MaxRetainedDone) return false;
        var ids = new HashSet<int>();
        var active = 0;
        foreach (var s in saved)
        {
            if (s is null || s.Id < 1 || s.Id >= snapshot.NextInstanceId || !ids.Add(s.Id) || s.Graph is null) return false;
            var inst = new GraphInstance(s.Id, s.Graph, s.TargetId);
            // Cells exist only from version 3 on; every cell must be a well-formed observation taken no later than the snapshot.
            if (s.Cells.Count > 0 && snapshot.Version < SnapshotVersion3) return false;
            if (s.Cells.Count > GraphLimits.MaxCells) return false;
            foreach (var cell in s.Cells)
            {
                if (cell.Value is null || !GraphValidator.IsValidId(cell.Key) || !GraphRuntime.CellShapeValid(cell.Value) ||
                    cell.Value.Beat < 0 || cell.Value.Beat > snapshot.Beat || !inst.Cells.TryAdd(cell.Key, cell.Value))
                    return false;
            }
            // Every retained graph, runnable or not, is bounded like a live one (a dormant graph is saved again and again).
            if (s.Status != InstanceStatus.Dormant && s.Status != InstanceStatus.Active) return false; // done instances are never saved
            if (!GraphValidator.IsWellFormed(s.Graph) || GraphValidator.CheckContent(s.Graph).Reason != GraphReason.None) return false;
            if (s.Status == InstanceStatus.Dormant)
            {
                if (!GraphRuntime.CausesDormant(s.DormantReason)) return false;
                // The graph is judged again: it must still be unrunnable for a dormant cause (the build's own verdict replaces the
                // stored reason), or valid, when a newer build can run what an older one could not; it stays dormant either way (OPEN-6).
                // Any other failure means the save lies about its reason or is corrupt.
                var verdict = GraphValidator.Validate(s.Graph);
                if (!verdict.Ok && !GraphRuntime.CausesDormant(verdict.Reason)) return false;
                if (!PendingShapeValid(s.Pending, snapshot.Version)) return false;
                inst.Status = InstanceStatus.Dormant;
                inst.Reason = verdict.Ok ? s.DormantReason : verdict.Reason;
                inst.Pending.AddRange(s.Pending); // kept verbatim and inert: a build that can run the graph finds its work (OPEN-6, OPEN-8)
            }
            else if (s.Status == InstanceStatus.Active)
            {
                var check = GraphValidator.Validate(s.Graph);
                if (!check.Ok)
                {
                    // Not a corrupt save but a build that cannot run it: keep it, produce nothing, guess nothing.
                    if (!GraphRuntime.CausesDormant(check.Reason)) return false;
                    if (!PendingShapeValid(s.Pending, snapshot.Version)) return false;
                    inst.Status = InstanceStatus.Dormant;
                    inst.Reason = check.Reason;
                    inst.Pending.AddRange(s.Pending);
                }
                else
                {
                    inst.Compiled = CompiledGraph.Build(s.Graph);
                    if (s.Pending.Count == 0 || !PendingValid(inst.Compiled, s.Pending, snapshot.Beat, snapshot.Version)) return false;
                    foreach (var cell in inst.Cells) if (!GraphUsesCell(inst.Compiled, cell.Key)) return false;
                    inst.Pending.AddRange(s.Pending);
                    inst.Status = InstanceStatus.Active;
                    if (++active > GraphLimits.MaxActiveInstances) return false;
                }
            }
            else return false; // done instances are never saved
            result.Add(inst);
        }
        result.Sort((a, b) => a.Id.CompareTo(b.Id));
        return true;
    }

    /// <summary>
    /// Shape-only check of the deliveries a dormant instance keeps (the graph cannot be compiled, so ports cannot be
    /// checked): bounded count, well-formed "node.port", due within the beat bound, left at least -1 and only from version 3.
    /// Due may be at or before the snapshot beat: a dormant instance does not advance, so the beat moves on without it.
    /// </summary>
    internal static bool PendingShapeValid(IReadOnlyList<Delivery> pending, int version)
    {
        if (pending.Count > GraphLimits.MaxPendingPerInstance) return false;
        foreach (var d in pending)
        {
            if (d is null || d.To is null || d.Due < 0 || d.Due > MaxBeat + GraphLimits.MaxWaitBeats || d.Left < -1) return false;
            if (d.Left >= 0 && version < SnapshotVersion3) return false;
            var dot = d.To.IndexOf('.');
            if (dot <= 0 || dot == d.To.Length - 1 || dot > GraphLimits.MaxIdLength || d.To.Length - dot - 1 > GraphLimits.MaxIdLength) return false;
        }
        return true;
    }

    /// <summary>Every pending delivery must name a flow input of the graph and lie in the future of the snapshot beat.</summary>
    internal static bool GraphUsesCell(CompiledGraph c, string cell)
    {
        for (var i = 0; i < c.Nodes.Length; i++)
            if ((c.Names[i] == "recall" || (c.Names[i] == "remember" && c.Versions[i] == 2)) &&
                (string?)c.Nodes[i].Params["cell"] == cell) return true;
        return false;
    }

    /// <summary>
    /// Version 2 keeps its original rule (one delivery per input, no ticks). Version 3 allows several deliveries to one
    /// input at different times and repeat ticks, which must sit on a wait@2 "in" with a count that wait can still have.
    /// </summary>
    internal static bool PendingValid(CompiledGraph c, IReadOnlyList<Delivery> pending, int beat, int version)
    {
        var seen = new HashSet<string>(StringComparer.Ordinal);
        if (version >= SnapshotVersion3 && pending.Count > GraphLimits.MaxPendingPerInstance) return false;
        foreach (var d in pending)
        {
            if (d is null || d.To is null || d.Due <= beat || d.Due > MaxBeat + GraphLimits.MaxWaitBeats ||
                d.Left < -1 || !seen.Add(version >= SnapshotVersion3 ? d.To + "|" + d.Due + "|" + d.Left : d.To))
                return false;
            if (d.Left >= 0 && version < SnapshotVersion3) return false;
            var dot = d.To.IndexOf('.');
            if (dot <= 0 || dot == d.To.Length - 1 || !c.Index.TryGetValue(d.To.Substring(0, dot), out var node)) return false;
            NodeRegistry.TryGet(c.Names[node], out var info);
            var port = GraphValidator.FindPort(info.PortsOf(c.Nodes[node]), d.To.Substring(dot + 1));
            if (port is null || !port.IsInput || port.Type != PortType.Flow) return false;
            if (d.Left >= 0)
            {
                if (c.Names[node] != "wait" || c.Versions[node] != 2 || port.Name != "in") return false;
                NodeRegistry.TryInt(c.Nodes[node].Params["repeat"], out var repeat);
                if (d.Left > repeat - 1) return false;
            }
        }
        return true;
    }
}
