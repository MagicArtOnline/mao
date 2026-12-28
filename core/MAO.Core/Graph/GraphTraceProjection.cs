using System;
using System.Collections.Generic;
using System.Globalization;

namespace MAO.Core;

/// <summary>What one trace entry is (D148): an observation, a decision, a request for an action, or the result of that request.</summary>
public enum TraceKind { Read, Decision, Request, Result }

/// <summary>Names of the optional fields of a <see cref="TraceEntry"/>; a field is either present with its text or absent.</summary>
public static class TraceFields
{
    public const string ObservedTarget = "observed.target";
    public const string ObservedBand = "observed.band";
    public const string ObservedRange = "observed.range";
    // Typed observation (D145), present only for read@2 / recall@2: where it was taken, how, when, for how long it holds, and why it is unknown.
    public const string ObservedRegion = "observed.region";
    public const string ObservedMethod = "observed.method";
    public const string ObservedSampledAt = "observed.sampledAt";
    public const string ObservedValidFor = "observed.validFor";
    public const string ObservedUnknownBecause = "observed.unknownBecause";
    public const string Condition = "condition";
    public const string Requested = "requested";
    public const string CommittedCost = "committed.cost";
    public const string CommittedEffect = "committed.effect";
    public const string KnownReason = "knownReason";
}

/// <summary>Which fields the viewer may not be shown. A hidden field is left out of the entry altogether, never blanked.</summary>
public sealed class TraceDisclosure
{
    private readonly HashSet<string> _hidden;
    private TraceDisclosure(IEnumerable<string> hidden) { _hidden = new HashSet<string>(hidden, StringComparer.Ordinal); }
    /// <summary>Everything the operator of the recipe is entitled to see; engine-only failure reasons are still replaced (always).</summary>
    public static TraceDisclosure Full { get; } = new TraceDisclosure(Array.Empty<string>());
    public static TraceDisclosure Hiding(params string[] fields) => new TraceDisclosure(fields);
    public bool Shows(string field) => !_hidden.Contains(field);
}

/// <summary>Where a projected trace belongs. <see cref="Instance"/> is used for entries the runtime did not stamp with one.</summary>
public sealed class TraceContext
{
    public int Instance { get; }
    /// <summary>The version of the recipe that ran (<see cref="GraphIdentity.Fingerprint"/> is the lab's choice).</summary>
    public string RecipeVersion { get; }
    /// <summary>The beat these entries were produced at.</summary>
    public int Boundary { get; }
    public TraceDisclosure Disclosure { get; }
    public TraceContext(int instance, string recipeVersion, int boundary, TraceDisclosure disclosure)
    { Instance = instance; RecipeVersion = recipeVersion; Boundary = boundary; Disclosure = disclosure; }
}

/// <summary>
/// One line of the semantic trace (D148). Not a wire format. Identity: (Instance, Boundary, Sequence) is unique and stable.
/// State is a short plain word ("observed", "decided", "requested", "committed", "rejected", "nothing to read").
/// </summary>
public sealed class TraceEntry
{
    public int Instance { get; }
    public string RecipeVersion { get; }
    public int Boundary { get; }
    public int Sequence { get; }
    public string Node { get; }
    public TraceKind Kind { get; }
    public string State { get; }
    public IReadOnlyDictionary<string, string> Fields { get; }
    internal TraceEntry(int instance, string recipe, int boundary, int sequence, string node, TraceKind kind, string state, Dictionary<string, string> fields)
    { Instance = instance; RecipeVersion = recipe; Boundary = boundary; Sequence = sequence; Node = node; Kind = kind; State = state; Fields = fields; }
}

/// <summary>
/// The safe projection of a <see cref="GraphTrace"/> for display (D148, D149 for hidden fields): reads, decisions, then each action row as a
/// request and its result, in a fixed order. It adds nothing the trace did not hold and changes no behaviour. A failure only the engine
/// knew (a thermal limit, an anchor that was not valid) is shown as "condition not verified", never by its internal name. Not shown here
/// because the runtime does not report it yet: nodes that did not fire, waits and cancellations.
/// </summary>
public static class TraceProjection
{
    public static IReadOnlyList<TraceEntry> Project(GraphTrace trace, TraceContext ctx)
    {
        var list = new List<TraceEntry>();
        void Add(int instance, string node, TraceKind kind, string state, Dictionary<string, string> raw)
        {
            var fields = new Dictionary<string, string>(StringComparer.Ordinal);
            foreach (var kv in raw) if (ctx.Disclosure.Shows(kv.Key)) fields[kv.Key] = kv.Value;
            list.Add(new TraceEntry(instance != 0 ? instance : ctx.Instance, ctx.RecipeVersion, ctx.Boundary, list.Count, node, kind, state, fields));
        }
        foreach (var r in trace.Reads)
        {
            var f = new Dictionary<string, string>(StringComparer.Ordinal);
            if (r.Target != null) f[TraceFields.ObservedTarget] = r.Target;
            if (!r.Absent)
            {
                f[TraceFields.ObservedBand] = r.Band;
                f[TraceFields.ObservedRange] = r.Lo.ToString(CultureInfo.InvariantCulture) + ".." + r.Hi.ToString(CultureInfo.InvariantCulture);
            }
            if (r.Typed != null)
            {
                if (r.Typed.Region != null) f[TraceFields.ObservedRegion] = r.Typed.Region;
                f[TraceFields.ObservedMethod] = r.Typed.Method;
                f[TraceFields.ObservedSampledAt] = r.SampledAt.ToString(CultureInfo.InvariantCulture);
                f[TraceFields.ObservedValidFor] = r.Typed.ValidFor.ToString(CultureInfo.InvariantCulture);
                if (r.Absent) f[TraceFields.ObservedUnknownBecause] = UnknownBecause(r.Typed.Reason);
            }
            Add(r.Instance, r.Node, TraceKind.Read, r.Absent ? "nothing to read" : "observed", f);
        }
        foreach (var d in trace.Decisions)
            Add(d.Instance, d.Node, TraceKind.Decision, "decided", new Dictionary<string, string> { [TraceFields.Condition] = d.Decision.ToString().ToLowerInvariant() });
        foreach (var row in trace.Rows)
        {
            var node = row.Node ?? "";
            var action = row.Action switch { SpellAction.Heat => "heat", SpellAction.Push => "push", SpellAction.Remember => "remember", _ => "" };
            Add(row.Instance, node, TraceKind.Request, "requested", new Dictionary<string, string> { [TraceFields.Requested] = action });
            var f = new Dictionary<string, string>(StringComparer.Ordinal);
            if (row.Status == CastStatus.Applied)
            {
                f[TraceFields.CommittedCost] = row.ManaCost.ToString(CultureInfo.InvariantCulture);
                if (row.HeatEnergy > 0) f[TraceFields.CommittedEffect] = "energy " + row.HeatEnergy.ToString(CultureInfo.InvariantCulture);
                else if (row.Impulse > 0) f[TraceFields.CommittedEffect] = "impulse " + row.Impulse.ToString("0.##", CultureInfo.InvariantCulture);
                Add(row.Instance, node, TraceKind.Result, "committed", f);
            }
            else
            {
                f[TraceFields.KnownReason] = SafeReason(row.Status);
                Add(row.Instance, node, TraceKind.Result, "rejected", f);
            }
        }
        return list;
    }

    /// <summary>The plain words a player may be told for an unknown observation (D145). Shared by every view, so the UI cannot say more or less than the runtime.</summary>
    public static string UnknownBecause(ObservationReason reason) => reason switch
    {
        ObservationReason.NoContact => "no contact",
        ObservationReason.NoSuchTarget => "no such target",
        ObservationReason.NotAccessible => "cannot be reached by touch",
        ObservationReason.Stale => "too old",
        ObservationReason.NeverObserved => "never observed",
        _ => "unknown"
    };

    /// <summary>Only what the operator can know. Anything the engine alone knew becomes a statement that a condition was not verified.</summary>
    public static string SafeReason(CastStatus status) => status switch
    {
        CastStatus.InsufficientMana => "not enough mana",
        CastStatus.OutOfContact => "not in contact",
        CastStatus.MemoryConflict => "two writers used one memory cell",
        _ => "condition not verified"
    };
}
