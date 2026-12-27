using System.Collections.Generic;

namespace MAO.Core;

/// <summary>World facts supplied by the adapter at every call (DESIGN 7.2). Never stored, never saved.</summary>
public readonly struct Env
{
    public bool Contact { get; }
    public bool ReactionValid { get; }
    public Env(bool contact, bool reactionValid = true) { Contact = contact; ReactionValid = reactionValid; }
}

public enum InstanceStatus { Active, Done, Dormant }

public enum GraphCondition { Yes, No, Unknown }

/// <summary>A flow activation scheduled for a later beat: input "node.port" and the beat it is due.</summary>
public sealed class Delivery
{
    public string To { get; }
    public int Due { get; }
    public Delivery(string to, int due) { To = to; Due = due; }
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
    internal GraphRead(string node, string? target, bool absent, string band, int lo, int hi)
    {
        Node = node; Target = target; Absent = absent; Band = band; Lo = lo; Hi = hi;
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
    internal GraphCastResult(bool accepted, CastStatus status, GraphReason reason, int instanceId, GraphTrace trace)
    {
        Accepted = accepted; Status = status; Reason = reason; InstanceId = instanceId; Trace = trace;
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
    public InstanceInfo(int id, InstanceStatus status, GraphReason dormantReason, string? targetId, SpellGraph graph,
        IEnumerable<Delivery> pending)
    {
        Id = id; Status = status; DormantReason = dormantReason; TargetId = targetId; Graph = graph;
        Pending = new List<Delivery>(pending).AsReadOnly();
    }
}
