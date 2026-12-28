using System.Collections.Generic;

namespace MAO.Core;

/// <summary>World facts supplied by the adapter at every call (DESIGN 7.2). Never stored, never saved.</summary>
public readonly struct Env
{
    public bool Contact { get; }
    public bool ReactionValid { get; }
    /// <summary>What happened to the source at this application (D143, D78). Only a ledger-backed model reads it.</summary>
    public SourceLoss Loss { get; }
    public Env(bool contact, bool reactionValid = true, SourceLoss loss = SourceLoss.None) { Contact = contact; ReactionValid = reactionValid; Loss = loss; }
}

public enum InstanceStatus { Active, Done, Dormant }

public enum GraphCondition { Yes, No, Unknown }

/// <summary>A flow activation scheduled for a later beat: input "node.port" and the beat it is due.</summary>
public sealed class Delivery
{
    public string To { get; }
    public int Due { get; }
    /// <summary>
    /// -1 for an ordinary activation. 0 or more marks the repeat tick of a wait@2 (To is that wait's "in"):
    /// when due, its out edge fires and, if Left is above 0, the next tick is scheduled with Left - 1 (OPEN-5).
    /// </summary>
    public int Left { get; }
    public Delivery(string to, int due, int left = -1) { To = to; Due = due; Left = left; }
}

/// <summary>Why a typed observation (read@2, recall@2) carries no range: it is unknown, and this says why in plain terms (D145).</summary>
public enum ObservationReason
{
    None,
    /// <summary>No contact with the target at the sample boundary (touch sensing).</summary>
    NoContact,
    /// <summary>No target, or no such body or zone.</summary>
    NoSuchTarget,
    /// <summary>The zone is not reachable by touch (the interior of a vessel): nothing is inferred from a neighbouring zone.</summary>
    NotAccessible,
    /// <summary>A remembered observation older than its validity: the old range is not offered as a current one.</summary>
    Stale,
    /// <summary>A memory cell nothing has written to.</summary>
    NeverObserved
}

/// <summary>
/// What a typed observation (D145) says besides the range: the zone it describes, the method that produced it, how long it stays usable and,
/// when it holds no range, why. The sample boundary is <see cref="CellValue.Beat"/> / <see cref="GraphRead.SampledAt"/>. Absent on a legacy
/// observation (read@1, recall@1), which is what keeps every old trace and snapshot unchanged.
/// </summary>
public sealed class ObservationMeta
{
    public string? Region { get; }
    public string Method { get; }
    public int ValidFor { get; }
    public ObservationReason Reason { get; }
    public ObservationMeta(string? region, string method, int validFor, ObservationReason reason)
    {
        Region = region; Method = method; ValidFor = validFor; Reason = reason;
    }
}

/// <summary>
/// A remembered observation (OPEN-7): the coarse band and range of a reading, with the beat it was taken.
/// Never the exact value, and never a number invented for a cell that was not written [SA05][D67].
/// </summary>
public sealed class CellValue
{
    public bool Absent { get; }
    public string Band { get; }
    public int Lo { get; }
    public int Hi { get; }
    public int Beat { get; }
    /// <summary>Typed observation details (D145); null for a legacy cell.</summary>
    public ObservationMeta? Meta { get; }
    public CellValue(bool absent, string band, int lo, int hi, int beat, ObservationMeta? meta = null)
    {
        Absent = absent; Band = band; Lo = lo; Hi = hi; Beat = beat; Meta = meta;
    }
}

/// <summary>One trace row. Action rows (heat/push) carry cost and effect; graph-level refusals have Node == null.</summary>
public sealed class GraphRow
{
    public string? Node { get; }
    public SpellAction Action { get; }
    public CastStatus Status { get; }
    public GraphReason Reason { get; }
    public int ManaCost { get; }
    public int HeatEnergy { get; }
    public float Impulse { get; }
    /// <summary>The instance this entry belongs to; 0 when the runtime did not say (the trace projection then uses its context).</summary>
    public int Instance { get; internal set; }

    internal GraphRow(string? node, SpellAction action, CastStatus status, GraphReason reason = GraphReason.None,
        int cost = 0, int heatEnergy = 0, float impulse = 0)
    {
        Node = node; Action = action; Status = status; Reason = reason;
        ManaCost = cost; HeatEnergy = heatEnergy; Impulse = impulse;
    }
}

/// <summary>A `when` decision shown in the trace [D50].</summary>
public sealed class GraphDecision
{
    public string Node { get; }
    public GraphCondition Decision { get; }
    /// <summary>The instance this entry belongs to; 0 when the runtime did not say (the trace projection then uses its context).</summary>
    public int Instance { get; internal set; }
    internal GraphDecision(string node, GraphCondition decision) { Node = node; Decision = decision; }
}

/// <summary>A `read` observation shown in the trace [D50][K06]: the coarse band and range, never the exact value.</summary>
public sealed class GraphRead
{
    public string Node { get; }
    public string? Target { get; }
    public bool Absent { get; }
    public string Band { get; }
    public int Lo { get; }
    public int Hi { get; }
    /// <summary>Typed observation details (read@2, recall@2); null for a legacy read, which is what keeps old traces unchanged.</summary>
    public ObservationMeta? Typed { get; }
    /// <summary>The boundary the observation was sampled at. Meaningful only when <see cref="Typed"/> is set (a recall keeps its original time).</summary>
    public int SampledAt { get; }
    /// <summary>The instance this entry belongs to; 0 when the runtime did not say (the trace projection then uses its context).</summary>
    public int Instance { get; internal set; }
    internal GraphRead(string node, string? target, bool absent, string band, int lo, int hi, ObservationMeta? typed = null, int sampledAt = 0)
    {
        Node = node; Target = target; Absent = absent; Band = band; Lo = lo; Hi = hi; Typed = typed; SampledAt = sampledAt;
    }
}

/// <summary>Everything one Spawn/Advance call tells the player: reads, decisions, then action rows in application order.</summary>
public sealed class GraphTrace
{
    private readonly List<GraphRow> _rows = new();
    private readonly List<GraphDecision> _decisions = new();
    private readonly List<GraphRead> _reads = new();
    public IReadOnlyList<GraphRow> Rows => _rows;
    public IReadOnlyList<GraphDecision> Decisions => _decisions;
    public IReadOnlyList<GraphRead> Reads => _reads;
    /// <summary>What an Advance call did (always <see cref="AdvanceStatus.Advanced"/> for a Spawn). Anything else means nothing changed.</summary>
    public AdvanceStatus Status { get; internal set; }
    internal void Add(GraphRow row) => _rows.Add(row);
    internal void Add(GraphDecision d) => _decisions.Add(d);
    internal void Add(GraphRead r) => _reads.Add(r);
}

public sealed class GraphCastResult
{
    public bool Accepted { get; }
    /// <summary>Applied when accepted; GraphInvalid, CounterLimit or TooManyInstances when refused.</summary>
    public CastStatus Status { get; }
    public GraphReason Reason { get; }
    public int InstanceId { get; }
    public GraphTrace Trace { get; }
    /// <summary>
    /// Boundary profile (D144): ids of the nodes whose own defect refused their branch while the rest of the graph ran. Empty
    /// for a fully valid graph, for a refused graph, and always in the legacy profile. The same refusals are rows of the trace.
    /// </summary>
    public IReadOnlyList<string> RejectedBranches { get; }
    internal GraphCastResult(bool accepted, CastStatus status, GraphReason reason, int instanceId, GraphTrace trace,
        IReadOnlyList<string>? rejectedBranches = null)
    {
        Accepted = accepted; Status = status; Reason = reason; InstanceId = instanceId; Trace = trace;
        RejectedBranches = rejectedBranches ?? System.Array.Empty<string>();
    }
}

/// <summary>Read-only copy of one instance, for inspection and snapshots.</summary>
public sealed class InstanceInfo
{
    public int Id { get; }
    public InstanceStatus Status { get; }
    public GraphReason DormantReason { get; }
    public string? TargetId { get; }
    public SpellGraph Graph { get; }
    public IReadOnlyList<Delivery> Pending { get; }
    /// <summary>Memory cells in name order (ordinal). Empty for an instance that never remembered anything.</summary>
    public IReadOnlyList<KeyValuePair<string, CellValue>> Cells { get; }
    public InstanceInfo(int id, InstanceStatus status, GraphReason dormantReason, string? targetId, SpellGraph graph,
        IEnumerable<Delivery> pending, IEnumerable<KeyValuePair<string, CellValue>>? cells = null)
    {
        Id = id; Status = status; DormantReason = dormantReason; TargetId = targetId; Graph = graph;
        Pending = new List<Delivery>(pending).AsReadOnly();
        var list = new List<KeyValuePair<string, CellValue>>(cells ?? new List<KeyValuePair<string, CellValue>>());
        list.Sort((a, b) => string.CompareOrdinal(a.Key, b.Key));
        Cells = list.AsReadOnly();
    }
}
