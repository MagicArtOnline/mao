using System;
using System.Collections.Generic;

namespace MAO.Core;

public enum ParamKind { Int, Text, Choice }

/// <summary>
/// One editable parameter of a node kind, for the spell editor's form. An editing affordance only: the rules stay
/// in <see cref="NodeRegistry"/> and <see cref="GraphValidator"/>, which judge every value. A test builds each
/// kind with its defaults and asks the validator, so this table cannot silently drift from the registry.
/// </summary>
public sealed class ParamSpec
{
    public string Key { get; }
    public ParamKind Kind { get; }
    public IReadOnlyList<string> Choices { get; }
    /// <summary>Null means the parameter is optional and absent by default (find's id).</summary>
    public object? Default { get; }
    public ParamSpec(string key, ParamKind kind, object? defaultValue, params string[] choices)
    {
        Key = key; Kind = kind; Default = defaultValue; Choices = choices;
    }
}

public sealed class KindEntry
{
    /// <summary>"name@version".</summary>
    public string Kind { get; }
    public string Name { get; }
    public int Version { get; }
    public bool IsFlow { get; }
    public IReadOnlyList<ParamSpec> Params { get; }
    internal KindEntry(string name, int version, bool isFlow, IReadOnlyList<ParamSpec> ps)
    {
        Name = name; Version = version; Kind = name + "@" + version; IsFlow = isFlow; Params = ps;
    }
}

/// <summary>The palette: every executable (non-reserved) node kind the registry knows, with its editable parameters.</summary>
public static class EditorCatalog
{
    private static readonly string[] None = Array.Empty<string>();

    private static IReadOnlyList<ParamSpec> SpecsFor(string name, int version)
    {
        switch (name)
        {
            case "const":
                return new[]
                {
                    new ParamSpec("type", ParamKind.Choice, "temperature", "temperature", "duration"),
                    new ParamSpec("value", ParamKind.Int, 50L)
                };
            case "find": return new[] { new ParamSpec("id", ParamKind.Text, null) };
            case "read": return new[] { new ParamSpec("property", ParamKind.Choice, "temperature", "temperature") };
            case "compare": return new[] { new ParamSpec("op", ParamKind.Choice, "lt", "lt", "le", "gt", "ge") };
            case "wait":
                return version == 2
                    ? new[] { new ParamSpec("beats", ParamKind.Int, 1L), new ParamSpec("repeat", ParamKind.Int, 1L) }
                    : new[] { new ParamSpec("beats", ParamKind.Int, 1L) };
            case "channel": return new[] { new ParamSpec("source", ParamKind.Choice, "personal", "personal") };
            case "remember":
            case "recall": return new[] { new ParamSpec("cell", ParamKind.Text, "cell") };
            default: return Array.Empty<ParamSpec>();
        }
    }

    public static IReadOnlyList<KindEntry> Kinds()
    {
        var list = new List<KindEntry>();
        foreach (var name in NodeRegistry.KindNames())
        {
            NodeRegistry.TryGet(name, out var info);
            foreach (var v in info.Versions)
                if (!info.IsReserved(v)) list.Add(new KindEntry(name, v, info.IsFlow, SpecsFor(name, v)));
        }
        return list;
    }

    public static bool TryGet(string kind, out KindEntry entry)
    {
        foreach (var k in Kinds())
            if (k.Kind == kind) { entry = k; return true; }
        entry = null!;
        return false;
    }
}
