using System.Globalization;
using System.Reflection;
using System.Text;
using MAO.Core;

/// <summary>
/// Tunables (#34): every prototype constant of <see cref="Tunables"/> is printed with its value, and the table in DESIGN
/// section 14 must equal the one generated from the code. A silent change of a lab number therefore shows up twice in
/// review: in this output and as a documentation diff. `--emit-tunables` prints the table to paste between the markers.
/// </summary>
static class TunablesChecks
{
    public const string Begin = "<!-- tunables:begin (generated: dotnet run --project core/MAO.Core.Checks -- --emit-tunables) -->";
    public const string End = "<!-- tunables:end -->";

    static IEnumerable<(string Name, string Value, string Design)> All() =>
        typeof(Tunables).GetFields(BindingFlags.Public | BindingFlags.Static)
            .Where(f => f.IsLiteral)
            .OrderBy(f => f.MetadataToken)
            .Select(f => (f.Name,
                Convert.ToString(f.GetRawConstantValue(), CultureInfo.InvariantCulture) ?? "",
                f.GetCustomAttribute<TunableAttribute>()?.Design ?? ""));

    public static string Table()
    {
        var sb = new StringBuilder();
        sb.Append("| Constant | Value | DESIGN |\n|---|---|---|\n");
        foreach (var (name, value, design) in All()) sb.Append($"| `{name}` | `{value}` | {design} |\n");
        return sb.ToString();
    }

    public static bool Run()
    {
        var h = new Harness("TUNABLES");
        foreach (var (name, value, design) in All())
        {
            Console.WriteLine($"  TUNABLE {name} = {value} (DESIGN {design})");
            h.Check(design.Length > 0, $"tunable {name} names the DESIGN section it comes from");
        }
        h.Check(MagicModel.MaxMana == Tunables.MaxMana && MagicModel.HeatCost == Tunables.HeatCost && MagicModel.PushCost == Tunables.PushCost &&
                MagicModel.HeatEnergy == Tunables.HeatEnergy && MagicModel.MaxTemperature == Tunables.MaxTemperature &&
                MagicModel.PushImpulse == Tunables.PushImpulse && MagicModel.MaxCastCount == Tunables.MaxCastCount && MagicModel.MaxBeat == Tunables.MaxBeat,
            "MagicModel constants are aliases of Tunables");
        h.Check(GraphLimits.MaxNodes == Tunables.MaxNodes && GraphLimits.MaxEdges == Tunables.MaxEdges && GraphLimits.MaxDepth == Tunables.MaxDepth &&
                GraphLimits.MaxWaitBeats == Tunables.MaxWaitBeats && GraphLimits.MaxActiveInstances == Tunables.MaxActiveInstances &&
                GraphLimits.MaxRepeat == Tunables.MaxRepeat && GraphLimits.MaxCells == Tunables.MaxCells && GraphLimits.MaxTextLength == Tunables.MaxTextLength,
            "GraphLimits constants are aliases of Tunables");

        var path = Path.Combine(AppContext.BaseDirectory, "DESIGN.md");
        var text = File.Exists(path) ? File.ReadAllText(path).Replace("\r\n", "\n") : "";
        var a = text.IndexOf(Begin, StringComparison.Ordinal);
        var b = text.IndexOf(End, StringComparison.Ordinal);
        var documented = a >= 0 && b > a ? text.Substring(a + Begin.Length, b - a - Begin.Length).Trim('\n') : null;
        h.Check(documented is not null, "DESIGN section 14 carries the tunables table between its markers");
        var same = documented is not null && documented == Table().Trim('\n');
        if (!same && documented is not null) Console.WriteLine("  DESIGN section 14 differs from the code; regenerate with --emit-tunables");
        h.Check(same, "the tunables table in DESIGN section 14 equals the one generated from the code");
        return h.Report();
    }
}
