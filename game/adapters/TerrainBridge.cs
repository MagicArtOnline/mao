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

    /// <summary>
    /// All-or-nothing. Returns accepted, reason, detail and the cells whose solidity changed (MAO.Terrain computes
    /// the set; this only converts it).
    /// </summary>
    public GDictionary ImportJson(string json)
    {
        var result = _terrain.ImportJson(json);
        return new GDictionary { ["accepted"] = result.Accepted, ["reason"] = Name(result.Status), ["detail"] = result.Detail, ["changed"] = ToArray(result.Changed) };
    }

    /// <summary>The chunk (floor(cell / size) per axis) a cell falls in, as a Vector3I.</summary>
    public Vector3I ChunkOf(Vector3I c, int size) => ToVec(ChunkKey.Of(ToCell(c), size));

    /// <summary>Distinct chunks that hold any of the cells, ascending: what a view refreshes after a change.</summary>
    public Godot.Collections.Array<Vector3I> ChunksOf(Godot.Collections.Array<Vector3I> cells, int size)
    {
        var list = new List<Cell>();
        foreach (var c in cells) list.Add(ToCell(c));
        var keys = new Godot.Collections.Array<Vector3I>();
        foreach (var k in DeltaTerrain.ChunksOf(list, size)) keys.Add(ToVec(k));
        return keys;
    }

    /// <summary>Chunks that hold at least one saved edit, ascending.</summary>
    public Godot.Collections.Array<Vector3I> EditedChunks(int size)
    {
        var keys = new Godot.Collections.Array<Vector3I>();
        foreach (var k in _terrain.EditedChunks(size)) keys.Add(ToVec(k));
        return keys;
    }

    /// <summary>The saved edits inside one chunk, in the same text format as <see cref="ExportJson"/>.</summary>
    public string ExportChunkJson(Vector3I key, int size) => _terrain.ExportChunkJson(new ChunkKey(key.X, key.Y, key.Z), size);

    private static Vector3I ToVec(ChunkKey k) => new((int)k.X, (int)k.Y, (int)k.Z);

    private static Godot.Collections.Array<Vector3I> ToArray(IReadOnlyList<Cell> cells)
    {
        var changed = new Godot.Collections.Array<Vector3I>();
        foreach (var c in cells) changed.Add(new Vector3I(c.X, c.Y, c.Z));
        return changed;
    }

    private static Cell ToCell(Vector3I c) => new(c.X, c.Y, c.Z);

    private static GDictionary Result(EditResult r)
    {
        return new GDictionary { ["status"] = Name(r.Status), ["changed"] = ToArray(r.Changed) };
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
