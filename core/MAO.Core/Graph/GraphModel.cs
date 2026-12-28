using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

// Magic Graph v1 data model (docs/magic-graph/DESIGN.md sections 3-5, 9). Plain data only:
// no parsing, no clock, no files. Array order of nodes and edges is significant (DESIGN 8.3).
// Everything here is a temporary prototype choice, not an approved decision.

/// <summary>Port value types (DESIGN 4.1). No implicit conversion between them.</summary>
public enum PortType { Flow, Target, ObsTemperature, Temperature, Duration, Condition, Anchor, Route }

/// <summary>Lab-only bounds of DESIGN section 6 [PT-6]. Engineering limits, not balance. The values live in <see cref="Tunables"/>.</summary>
public static class GraphLimits
{
    public const int MaxNodes = Tunables.MaxNodes;
    public const int MaxEdges = Tunables.MaxEdges;
    public const int MaxDepth = Tunables.MaxDepth;
    public const int MinWaitBeats = Tunables.MinWaitBeats;
    public const int MaxWaitBeats = Tunables.MaxWaitBeats;
    public const int MaxActiveInstances = Tunables.MaxActiveInstances;
    public const int MaxIdLength = Tunables.MaxIdLength;
    /// <summary>Finished instances kept in memory for inspection only (never saved).</summary>
    public const int MaxRetainedDone = Tunables.MaxRetainedDone;
    /// <summary>OPEN-5, temporary: most times one wait@2 fires its out edge, and the largest product of repeats along any path.</summary>
    public const int MaxRepeat = Tunables.MaxRepeat;
    /// <summary>OPEN-7, temporary: distinct memory cells a graph may name (remember@2 and recall@1 together).</summary>
    public const int MaxCells = Tunables.MaxCells;
    /// <summary>Deliveries one instance may hold at once in a version 3 snapshot (a repeat product of 16 needs far fewer).</summary>
    public const int MaxPendingPerInstance = Tunables.MaxPendingPerInstance;
    /// <summary>Temporary prototype choices (DESIGN 6 table, bounds on content): so a validated graph is small enough to keep, save and load.</summary>
    public const int MaxParamsPerNode = Tunables.MaxParamsPerNode;
    /// <summary>Longest schema, kind, param key, param string value or edge endpoint (UTF-16 units).</summary>
    public const int MaxTextLength = Tunables.MaxTextLength;
    /// <summary>Longest <see cref="GraphValidation.Where"/>; a longer attacker-supplied text is cut.</summary>
    public const int MaxWhereLength = Tunables.MaxWhereLength;
}

public sealed class GraphNode
{
    /// <summary>Null only for a graph that failed to parse (reported as Malformed).</summary>
    public string? Id { get; }
    /// <summary>"name@version", for example "heat@1".</summary>
    public string? Kind { get; }
    /// <summary>Values are string, int, long or bool; anything else is a BadParam.</summary>
    public IReadOnlyDictionary<string, object?> Params { get; }

    public GraphNode(string? id, string? kind, IReadOnlyDictionary<string, object?>? parameters = null)
    {
        Id = id;
        Kind = kind;
        var copy = new Dictionary<string, object?>(StringComparer.Ordinal);
        if (parameters != null) foreach (var p in parameters) copy[p.Key] = p.Value;
        Params = new ReadOnlyDictionary<string, object?>(copy);
    }
}

public sealed class GraphEdge
{
    /// <summary>"node.port" of an output.</summary>
    public string? From { get; }
    /// <summary>"node.port" of an input.</summary>
    public string? To { get; }
    public GraphEdge(string? from, string? to) { From = from; To = to; }
}

public sealed class SpellGraph
{
    public const string CurrentSchema = "mao.spellgraph/1";

    public string? Schema { get; }
    /// <summary>Null (or a null element) means the graph was structurally malformed.</summary>
    public IReadOnlyList<GraphNode?>? Nodes { get; }
    public IReadOnlyList<GraphEdge?>? Edges { get; }

    public SpellGraph(string? schema, IEnumerable<GraphNode?>? nodes, IEnumerable<GraphEdge?>? edges)
    {
        Schema = schema;
        Nodes = nodes is null ? null : new List<GraphNode?>(nodes).AsReadOnly();
        Edges = edges is null ? null : new List<GraphEdge?>(edges).AsReadOnly();
    }
}

public enum GraphReason
{
    None,
    UnknownSchema,
    Malformed,
    TooManyNodes,
    TooManyEdges,
    BadNodeId,
    DuplicateNodeId,
    UnknownNodeKind,
    UnknownNodeVersion,
    ReservedNodeKind,
    BadParam,
    StartCount,
    DanglingEdge,
    UnknownPort,
    MultipleInputs,
    TypeMismatch,
    MissingInput,
    Cycle,
    TooDeep,
    // Added with repeat and memory (OPEN-5, OPEN-7); existing values keep their numbers.
    TooManyRepeats,
    TooManyCells,
    // Added with the content bounds (issue 21); existing values keep their numbers.
    TooManyParams,
    TextTooLong,
    // Added with the editor's explicit configuration order (issue 50, D148); existing values keep their numbers.
    BadOrder
}

public readonly struct GraphValidation
{
    public bool Ok => Reason == GraphReason.None;
    public GraphReason Reason { get; }
    /// <summary>Node id or "from>to" of the first failing item; null when Ok or not attributable.</summary>
    public string? Where { get; }
    public GraphValidation(GraphReason reason, string? where = null)
    {
        Reason = reason;
        Where = where is not null && where.Length > GraphLimits.MaxWhereLength ? where.Substring(0, GraphLimits.MaxWhereLength) : where;
    }
}
