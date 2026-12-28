using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.Core;

public sealed class PortInfo
{
    public string Name { get; }
    public PortType Type { get; }
    public bool IsInput { get; }
    public bool Required { get; }
    public PortInfo(string name, PortType type, bool isInput, bool required = true)
    {
        Name = name; Type = type; IsInput = isInput; Required = required;
    }
}

/// <summary>One node kind: supported versions, ports, param rules, reserved flag (DESIGN 3.1). Data, so kinds can be added or removed [D64].</summary>
public sealed class NodeKindInfo
{
    public string Name { get; }
    public IReadOnlyList<int> Versions { get; }
    /// <summary>True when every version of the kind is reserved (not executable). See <see cref="IsReserved"/>.</summary>
    public bool Reserved { get; }
    private readonly Func<int, bool>? _reservedVersion;
    /// <summary>True for start, when, wait, heat, push (they have flow ports); false for data nodes, which are pulled.</summary>
    public bool IsFlow { get; }
    private readonly PortInfo[] _ports;
    private readonly Func<GraphNode, PortInfo[]>? _dynamicPorts;
    private readonly Func<GraphNode, bool> _paramsValid;

    internal NodeKindInfo(string name, int[] versions, bool isFlow, PortInfo[] ports,
        Func<GraphNode, bool>? paramsValid = null, bool reserved = false, Func<GraphNode, PortInfo[]>? dynamicPorts = null,
        Func<int, bool>? reservedVersion = null)
    {
        Name = name; Versions = versions; IsFlow = isFlow; _ports = ports; Reserved = reserved;
        _paramsValid = paramsValid ?? (_ => true);
        _dynamicPorts = dynamicPorts;
        _reservedVersion = reservedVersion;
    }

    /// <summary>A version that is known but not executable (DESIGN 3.4). remember@1 stays reserved after remember@2 exists.</summary>
    public bool IsReserved(int version) => Reserved || (_reservedVersion?.Invoke(version) ?? false);

    public bool ParamsValid(GraphNode node) => _paramsValid(node);
    public IReadOnlyList<PortInfo> PortsOf(GraphNode node) => _dynamicPorts?.Invoke(node) ?? _ports;
}

public static class NodeRegistry
{
    // Declared before Kinds: static initialisers run in textual order and Build() fills it.
    private static readonly List<string> Order = new();
    private static readonly Dictionary<string, NodeKindInfo> Kinds = Build();

    public static bool TryGet(string name, out NodeKindInfo info) => Kinds.TryGetValue(name, out info!);

    /// <summary>
    /// Read-only query for tools (the spell editor's palette): every registered kind name in registration order.
    /// Versions and the reserved flag come from <see cref="NodeKindInfo"/>.
    /// </summary>
    public static IReadOnlyList<string> KindNames() => Array.AsReadOnly(Order.ToArray()); // a copy: the registry itself is shared by every model

    /// <summary>Splits "name@version". A missing or unparsable version gives version -1.</summary>
    public static void SplitKind(string kind, out string name, out int version)
    {
        var at = kind.LastIndexOf('@');
        if (at < 0) { name = kind; version = -1; return; }
        name = kind.Substring(0, at);
        version = int.TryParse(kind.Substring(at + 1), System.Globalization.NumberStyles.None,
            System.Globalization.CultureInfo.InvariantCulture, out var v) ? v : -1;
    }

    internal static bool TryInt(object? value, out long result)
    {
        switch (value)
        {
            case int i: result = i; return true;
            case long l: result = l; return true;
            default: result = 0; return false;
        }
    }

    /// <summary>Version suffix of a node's kind; -1 when it has none.</summary>
    internal static int VersionOf(GraphNode n)
    {
        SplitKind(n.Kind ?? "", out _, out var v);
        return v;
    }

    /// <summary>
    /// True for node versions whose live state needs snapshot version 3 (repeat ticks, memory cells): wait@2,
    /// remember@2, recall@1. A graph without them keeps writing snapshot version 1 or 2 exactly as before.
    /// </summary>
    internal static bool NeedsSnapshot3(string name, int version) =>
        (name == "wait" && version == 2) || (name == "remember" && version == 2) || name == "recall";

    internal static bool CellNameValid(object? v) => v is string s && GraphValidator.IsValidId(s);

    private static bool NodeCellOk(GraphNode n) => n.Params.TryGetValue("cell", out var v) && CellNameValid(v);

    private static string? Str(GraphNode n, string key) =>
        n.Params.TryGetValue(key, out var v) ? v as string : null;

    private static PortInfo In(string name, PortType type, bool required = true) => new(name, type, true, required);
    private static PortInfo Out(string name, PortType type) => new(name, type, false, false);

    private static Dictionary<string, NodeKindInfo> Build()
    {
        var d = new Dictionary<string, NodeKindInfo>(StringComparer.Ordinal);
        void Add(NodeKindInfo k) { d[k.Name] = k; Order.Add(k.Name); }
        var v1 = new[] { 1 };

        Add(new("start", v1, true, new[] { Out("out", PortType.Flow) }));
        Add(new("const", v1, false, new[] { Out("value", PortType.Temperature) },
            n => (Str(n, "type") is "temperature" or "duration") && n.Params.TryGetValue("value", out var v) && TryInt(v, out _),
            dynamicPorts: n => new[] { Out("value", Str(n, "type") == "duration" ? PortType.Duration : PortType.Temperature) }));
        Add(new("find", v1, false, new[] { Out("target", PortType.Target) },
            n => !n.Params.TryGetValue("id", out var v) || v is string));
        // read@2 (D145): the same touch read, but the observation is typed: zone, method, sample boundary, validity and, when unknown, a reason.
        Add(new("read", new[] { 1, 2 }, false, new[] { In("target", PortType.Target), Out("obs", PortType.ObsTemperature) },
            n => Str(n, "property") == "temperature"));
        Add(new("compare", v1, false,
            new[] { In("lhs", PortType.ObsTemperature), In("rhs", PortType.Temperature), Out("result", PortType.Condition) },
            n => Str(n, "op") is "lt" or "le" or "gt" or "ge"));
        Add(new("when", v1, true,
            new[] { In("in", PortType.Flow), In("cond", PortType.Condition),
                    Out("yes", PortType.Flow), Out("no", PortType.Flow), Out("unknown", PortType.Flow) }));
        // wait@1 fires once. wait@2 (OPEN-5, temporary choice (a)) adds `repeat`: its out edge fires `repeat` times,
        // every `beats` beats, from one activation. wait@1 refuses a stray `repeat` rather than ignore it silently.
        Add(new("wait", new[] { 1, 2 }, true, new[] { In("in", PortType.Flow), Out("out", PortType.Flow) },
            n => n.Params.TryGetValue("beats", out var v) && TryInt(v, out var b) &&
                 b >= GraphLimits.MinWaitBeats && b <= GraphLimits.MaxWaitBeats &&
                 (VersionOf(n) == 2
                     ? n.Params.TryGetValue("repeat", out var r) && TryInt(r, out var rep) && rep >= 1
                     : !n.Params.ContainsKey("repeat"))));
        Add(new("heat", v1, true,
            new[] { In("in", PortType.Flow), In("target", PortType.Target), In("route", PortType.Route, false), Out("done", PortType.Flow) }));
        Add(new("push", v1, true,
            new[] { In("in", PortType.Flow), In("target", PortType.Target), In("anchor", PortType.Anchor, false),
                    In("route", PortType.Route, false), Out("done", PortType.Flow) }));
        Add(new("channel", v1, false, new[] { Out("route", PortType.Route) }, n => Str(n, "source") == "personal"));
        Add(new("anchor", v1, false, new[] { Out("anchor", PortType.Anchor) }));
        // remember@1 stays reserved (DESIGN 3.4). remember@2 is OPEN-7's temporary choice: it stores an observation
        // (band, range, beat) in a named cell of the instance; the write commits at the end of the beat and `done`
        // fires on the next one, like heat. recall@1 reads the committed cell; a cell never written is absent.
        Add(new("remember", new[] { 1, 2 }, true,
            new[] { In("in", PortType.Flow), In("value", PortType.Temperature), Out("stored", PortType.Temperature) },
            n => VersionOf(n) == 1 || NodeCellOk(n),
            dynamicPorts: n => VersionOf(n) == 2
                ? new[] { In("in", PortType.Flow), In("value", PortType.ObsTemperature), Out("done", PortType.Flow) }
                : new[] { In("in", PortType.Flow), In("value", PortType.Temperature), Out("stored", PortType.Temperature) },
            reservedVersion: v => v == 1));
        // recall@2 (D145, D141): returns the typed observation as it was stored; one older than its validity is unknown (Stale).
        Add(new("recall", new[] { 1, 2 }, false, new[] { Out("obs", PortType.ObsTemperature) }, NodeCellOk));
        return d;
    }
}
