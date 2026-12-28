using System.Globalization;
using System.Text;
using MAO.Terrain;

/// <summary>
/// The field-lab ridge exists in several languages (GDScript generators in the game and in the Voxel Tools lab, a GDScript sandbox model).
/// C# is the source: this writes the language-neutral table `contracts/terrain/baseline-field-lab-v1.json` from
/// <see cref="FieldLabBaseline"/> and fails when the committed file differs by one character. The GDScript copies are
/// then checked against that file by tools/terrain/check_baseline.py (run by tools/terrain/compare.py, so by CI).
/// </summary>
public static class BaselineChecks
{
    /// <summary>Canonical text: fixed key order, one row of heights per x (index = z), LF line ends, trailing newline.</summary>
    public static string ToJson(ITerrainBaseline b)
    {
        var sb = new StringBuilder();
        sb.Append("{\"schema\":1,\"id\":\"").Append(b.Id).Append("\",\"size\":[")
          .Append(b.SizeX.ToString(CultureInfo.InvariantCulture)).Append(',')
          .Append(b.SizeY.ToString(CultureInfo.InvariantCulture)).Append(',')
          .Append(b.SizeZ.ToString(CultureInfo.InvariantCulture)).Append("],\"lockedLayers\":")
          .Append(b.LockedLayers.ToString(CultureInfo.InvariantCulture)).Append(",\"heights\":[\n");
        for (var x = 0; x < b.SizeX; x++)
        {
            sb.Append("  [");
            for (var z = 0; z < b.SizeZ; z++)
            {
                if (z > 0) sb.Append(',');
                sb.Append(ColumnHeight(b, x, z).ToString(CultureInfo.InvariantCulture));
            }
            sb.Append(x < b.SizeX - 1 ? "],\n" : "]\n");
        }
        return sb.Append("]}\n").ToString();
    }

    /// <summary>Number of solid cells in the column, counted from y=0; the baseline must be a solid column with air above (a height map).</summary>
    public static int ColumnHeight(ITerrainBaseline b, int x, int z)
    {
        var h = 0;
        while (h < b.SizeY && b.IsSolid(new Cell(x, h, z))) h++;
        return h;
    }

    public static void Run(Action<bool, string> check, string? contractPath, string? writePath)
    {
        var baseline = new FieldLabBaseline();
        var text = ToJson(baseline);
        if (writePath != null) File.WriteAllText(writePath, text);
        // A height map: nothing solid above the column's height, and the static Height agrees with IsSolid.
        var shape = true;
        for (var x = 0; x < baseline.SizeX; x++)
            for (var z = 0; z < baseline.SizeZ; z++)
            {
                var h = ColumnHeight(baseline, x, z);
                if (h != FieldLabBaseline.Height(x, z)) shape = false;
                for (var y = h; y < baseline.SizeY; y++) if (baseline.IsSolid(new Cell(x, y, z))) shape = false;
            }
        check(shape, "baseline is a height map and Height(x,z) equals the solid column");
        if (contractPath == null || !File.Exists(contractPath)) { check(false, "baseline contract file found"); return; }
        var committed = File.ReadAllText(contractPath).Replace("\r\n", "\n");
        check(committed == text, "contracts/terrain/baseline-field-lab-v1.json equals what FieldLabBaseline generates, character for character");
    }

    public static string? Find()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d != null; d = d.Parent)
        {
            var p = Path.Combine(d.FullName, "contracts", "terrain", "baseline-field-lab-v1.json");
            if (File.Exists(p)) return p;
            if (File.Exists(Path.Combine(d.FullName, "contracts", "terrain", "terrain-contract.json")))
                return p; // folder found, file missing
        }
        return null;
    }
}
