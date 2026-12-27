using System;
using System.Collections.Generic;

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
    public bool Reserved { get; }
    /// <summary>True for start, when, wait, heat, push (they have flow ports); false for data nodes, which are pulled.</summary>
    public bool IsFlow { get; }
    private readonly PortInfo[] _ports;
    private readonly Func<GraphNode, PortInfo[]>? _dynamicPorts;
    private readonly Func<GraphNode, bool> _paramsValid;

    internal NodeKindInfo(string name, int[] versions, bool isFlow, PortInfo[] ports,
        Func<GraphNode, bool>? paramsValid = null, bool reserved = false, Func<GraphNode, PortInfo[]>? dynamicPorts = null)
    {
        Name = name; Versions = versions; IsFlow = isFlow; _ports = ports; Reserved = reserved;
        _paramsValid = paramsValid ?? (_ => true);
        _dynamicPorts = dynamicPorts;
    }

    public bool ParamsValid(GraphNode node) => _paramsValid(node);
    public IReadOnlyList<PortInfo> PortsOf(GraphNode node) => _dynamicPorts?.Invoke(node) ?? _ports;
}

public static class NodeRegistry
{
    private static readonly Dictionary<string, NodeKindInfo> Kinds = Build();

    public static bool TryGet(string name, out NodeKindInfo info) => Kinds.TryGetValue(name, out info!);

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

    private static string? Str(GraphNode n, string key) =>
        n.Params.TryGetValue(key, out var v) ? v as string : null;

    private static PortInfo In(string name, PortType type, bool required = true) => new(name, type, true, required);
    private static PortInfo Out(string name, PortType type) => new(name, type, false, false);

    private static Dictionary<string, NodeKindInfo> Build()
    {
        var d = new Dictionary<string, NodeKindInfo>(StringComparer.Ordinal);
        void Add(NodeKindInfo k) => d[k.Name] = k;
        var v1 = new[] { 1 };

        Add(new("start", v1, true, new[] { Out("out", PortType.Flow) }));
        Add(new("const", v1, false, new[] { Out("value", PortType.Temperature) },
            n => (Str(n, "type") is "temperature" or "duration") && n.Params.TryGetValue("value", out var v) && TryInt(v, out _),
            dynamicPorts: n => new[] { Out("value", Str(n, "type") == "duration" ? PortType.Duration : PortType.Temperature) }));
        Add(new("find", v1, false, new[] { Out("target", PortType.Target) },
            n => !n.Params.TryGetValue("id", out var v) || v is string));
        Add(new("read", v1, false, new[] { In("target", PortType.Target), Out("obs", PortType.ObsTemperature) },
            n => Str(n, "property") == "temperature"));
        Add(new("compare", v1, false,
            new[] { In("lhs", PortType.ObsTemperature), In("rhs", PortType.Temperature), Out("result", PortType.Condition) },
            n => Str(n, "op") is "lt" or "le" or "gt" or "ge"));
        Add(new("when", v1, true,
            new[] { In("in", PortType.Flow), In("cond", PortType.Condition),
                    Out("yes", PortType.Flow), Out("no", PortType.Flow), Out("unknown", PortType.Flow) }));
        Add(new("wait", v1, true, new[] { In("in", PortType.Flow), Out("out", PortType.Flow) },
            n => n.Params.TryGetValue("beats", out var v) && TryInt(v, out var b) &&
                 b >= GraphLimits.MinWaitBeats && b <= GraphLimits.MaxWaitBeats));
        Add(new("heat", v1, true,
            new[] { In("in", PortType.Flow), In("target", PortType.Target), In("route", PortType.Route, false), Out("done", PortType.Flow) }));
        Add(new("push", v1, true,
            new[] { In("in", PortType.Flow), In("target", PortType.Target), In("anchor", PortType.Anchor, false),
                    In("route", PortType.Route, false), Out("done", PortType.Flow) }));
        Add(new("channel", v1, false, new[] { Out("route", PortType.Route) }, n => Str(n, "source") == "personal"));
        Add(new("anchor", v1, false, new[] { Out("anchor", PortType.Anchor) }));
        // Reserved (DESIGN 3.4, OPEN-7): schema known, not executable in v1.
        Add(new("remember", v1, true,
            new[] { In("in", PortType.Flow), In("value", PortType.Temperature), Out("stored", PortType.Temperature) },
            reserved: true));
        return d;
    }
}
