using Godot;
using MAO.Terrain;
using System.Collections.Generic;
using System.Text;
using GDictionary = Godot.Collections.Dictionary;
using GArray = Godot.Collections.Array;

namespace MAO.WorldLab;

/// <summary>
/// Godot-facing wrapper of MAO.Terrain. Holds no rules: the delta list, the bounds guard, the foundation
/// lock and the canonical save text are all <see cref="DeltaTerrain"/>. This file only converts types
/// (Cell to Vector3I, enum to the snake_case status names of the shared scenario) and reports which
/// cells changed so a view (hand-made chunks, Voxel Tools, hybrid) can follow. Same role as MagicBridge.
/// </summary>
public partial class TerrainBridge : RefCounted
{
    private readonly FieldLabBaseline _baseline = new();
    private DeltaTerrain _terrain;

    public TerrainBridge() { _terrain = new DeltaTerrain(_baseline); }

    public string BaselineId() => _baseline.Id;
    public Vector3I Size() => new(_baseline.SizeX, _baseline.SizeY, _baseline.SizeZ);
    public int LockedLayers() => _baseline.LockedLayers;
    public int EditCount() => _terrain.EditCount;
    public bool Contains(Vector3I c) => _terrain.Contains(ToCell(c));
    public bool IsSolid(Vector3I c) => _terrain.IsSolid(ToCell(c));
    public bool BaselineSolid(Vector3I c) => _baseline.IsSolid(ToCell(c));
    public string Validate(Vector3I c, bool solid) => Name(_terrain.Validate(ToCell(c), solid));

    public GDictionary Edit(Vector3I c, bool solid) => Result(_terrain.Edit(ToCell(c), solid));

    public GDictionary EditBox(Vector3I min, Vector3I max, bool solid) =>
        Result(_terrain.EditBox(ToCell(min), ToCell(max), solid));

    /// <summary>Canonical delta list text; this is what a save stores.</summary>
    public string ExportJson() => _terrain.ExportJson();

    /// <summary>Cells that currently differ from the baseline.</summary>
    public Godot.Collections.Array<Vector3I> EditCells()
    {
        var list = new Godot.Collections.Array<Vector3I>();
        foreach (var e in _terrain.Export().Edits) list.Add(new Vector3I(e.Cell.X, e.Cell.Y, e.Cell.Z));
        return list;
    }

    /// <summary>All-or-nothing. Returns accepted, reason, detail and the cells whose solidity changed.</summary>
    public GDictionary ImportJson(string json)
    {
        var before = Edits();
        var result = _terrain.ImportJson(json);
        var changed = new Godot.Collections.Array<Vector3I>();
        if (result.Accepted)
        {
            var after = Edits();
            var seen = new HashSet<Cell>(before.Keys);
            seen.UnionWith(after.Keys);
            var ordered = new List<Cell>(seen);
            ordered.Sort();
            foreach (var c in ordered)
                if (SolidIn(before, c) != SolidIn(after, c)) changed.Add(new Vector3I(c.X, c.Y, c.Z));
        }
        return new GDictionary { ["accepted"] = result.Accepted, ["reason"] = Name(result.Status), ["detail"] = result.Detail, ["changed"] = changed };
    }

    private Dictionary<Cell, bool> Edits()
    {
        var map = new Dictionary<Cell, bool>();
        foreach (var e in _terrain.Export().Edits) map[e.Cell] = e.Solid;
        return map;
    }

    private bool SolidIn(Dictionary<Cell, bool> edits, Cell c) => edits.TryGetValue(c, out var v) ? v : _baseline.IsSolid(c);

    private static Cell ToCell(Vector3I c) => new(c.X, c.Y, c.Z);

    private static GDictionary Result(EditResult r)
    {
        var changed = new Godot.Collections.Array<Vector3I>();
        foreach (var c in r.Changed) changed.Add(new Vector3I(c.X, c.Y, c.Z));
        return new GDictionary { ["status"] = Name(r.Status), ["changed"] = changed };
    }

    /// <summary>OutsideSite becomes "outside_site": the names used by the shared scenario.</summary>
    private static string Name(System.Enum value)
    {
        var text = value.ToString();
        var sb = new StringBuilder();
        for (var i = 0; i < text.Length; i++)
        {
            if (i > 0 && char.IsUpper(text[i])) sb.Append('_');
            sb.Append(char.ToLowerInvariant(text[i]));
        }
        return sb.ToString();
    }
}
