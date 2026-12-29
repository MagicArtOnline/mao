using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using Godot;
using MAO.WorldGen;
using Material = Godot.Material;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>
/// The station look on generated land: grows the low meadow on the finished ground itself, so it always stands on what is drawn, and
/// puts a shape where the generator scattered a thing. What grows and stands where is read from regions.gd; land_dress.gd makes the meshes.
/// </summary>
public partial class LandDress : RefCounted, ILandDress
{
    private readonly record struct Growth(float Near, float Far, float Low, float High, float Dry, float Wide);
    /// <param name="Kinds">Per level of detail, the kinds that make up the shape.</param>
    private readonly record struct Stand(int[][] Kinds, float Small, float Large, float Lean, float Sink);

    /// <summary>Metres along one side of a patch of grass: small near the viewer, where little is drawn in vain.</summary>
    private const int ClosePatch = 8, FarPatch = 16;
    /// <summary>The share of trees drawn at each level; the fewer there are, the larger, so a wood keeps its weight.</summary>
    private static readonly float[] Trees = [1, 1, 1, 0.55f];

    private readonly List<LandKind> _kinds = [];
    private readonly Growth[] _growth = new Growth[8];
    private Stand[,] _stands = new Stand[0, 0];
    private Color[] _water = [];
    private int _closeGrass, _farGrass;
    private float _amount;
    private Vector2 _wind;
    private BoundedCache<(int X, int Z), List<Thing>>? _things;
    private World? _world;
    private readonly object _turn = new();

    public IReadOnlyList<LandKind> Kinds => _kinds;
    public Material Ground { get; private set; } = null!;
    public Material GroundFading { get; private set; } = null!;
    public Material Water { get; private set; } = null!;

    public void Setup(Material ground, Material groundFading, Material water, GArray kinds, GArray grounds, GArray regions, GDictionary shapes, GArray grass, float amount, Vector2 wind)
    {
        (Ground, GroundFading, Water) = (ground, groundFading, water);
        (_amount, _wind) = (amount, wind);
        foreach (GDictionary row in kinds.Select(v => v.AsGodotDictionary()))
            _kinds.Add(new LandKind(row["mesh"].As<Mesh>(), row["material"].As<Material>(), row["reach"].AsSingle(), row["shadow"].AsBool(), row["custom"].AsBool()));
        (_closeGrass, _farGrass) = (grass[0].AsInt32(), grass[1].AsInt32());
        for (var i = 0; i < _growth.Length; i++)
        {
            var row = grounds[i].AsGodotDictionary();
            var tall = row["tall"].AsVector2();
            _growth[i] = new Growth(row["near"].AsSingle(), row["far"].AsSingle(), tall.X, tall.Y, row["dry"].AsSingle(), row["wide"].AsSingle());
        }
        var kindNames = Enum.GetNames<ThingKind>();
        _stands = new Stand[regions.Count, kindNames.Length];
        _water = new Color[regions.Count];
        for (var r = 0; r < regions.Count; r++)
        {
            var row = regions[r].AsGodotDictionary();
            if (row["name"].AsString() != ((Region)r).ToString().ToLowerInvariant()) throw new ArgumentException($"regions.gd: row {r} should be {(Region)r}");
            _water[r] = row["water"].AsColor();
            for (var k = 0; k < kindNames.Length; k++)
            {
                var stand = row[kindNames[k].ToLowerInvariant()].AsGodotDictionary();
                var size = stand["size"].AsVector2();
                var levels = shapes[stand["shape"]].AsGodotArray();
                _stands[r, k] = new Stand([.. levels.Select(level => level.AsGodotArray().Select(v => v.AsInt32()).ToArray())], size.X, size.Y, stand["lean"].AsSingle(), stand["sink"].AsSingle());
            }
        }
    }

    public Color WaterTint(RegionWeights w)
    {
        var (h, s, r, g) = (_water[0] * (float)w.Hills, _water[1] * (float)w.Swamp, _water[2] * (float)w.Ridge, _water[3] * (float)w.Glass);
        return h + s + r + g;
    }

    public List<LandPatch> Grow(World world, ChunkMesh chunk, LandLayer layer, CancellationToken cancel) => layer switch
    {
        LandLayer.Picture => Things(world, chunk.Id, cancel),
        LandLayer.Solid => Grass(chunk, false, FarPatch, cancel),
        _ => Grass(chunk, true, ClosePatch, cancel),
    };

    // ---- what the generator scattered ----

    private List<LandPatch> Things(World world, ChunkId id, CancellationToken cancel)
    {
        if (id.Level >= Trees.Length) return [];
        lock (_turn)
            if (_world != world)
            {
                _world = world;
                _things = new(4096, tile => world.Scatter(tile.X, tile.Z));
            }
        var rows = new Dictionary<int, List<float>>();
        var tiles = 1 << id.Level;
        double low = id.Y * (double)id.Size + 0.5, corner = 0.5;
        for (var i = 0; i < tiles; i++)
            for (var k = 0; k < tiles; k++)
            {
                cancel.ThrowIfCancellationRequested();
                foreach (var thing in _things!.Get((id.X * tiles + i, id.Z * tiles + k)))
                {
                    if (thing.Y < low || thing.Y >= low + id.Size) continue;
                    var stand = _stands[(int)thing.Region, (int)thing.Kind];
                    // the generator's own size runs from 0.7 to 1.3, for rocks from 0.5 to 2.3
                    var size = thing.Kind == ThingKind.Rock ? (float)thing.Size * stand.Large : Mathf.Lerp(stand.Small, stand.Large, ((float)thing.Size - 0.7f) / 0.6f);
                    if (thing.Kind == ThingKind.Tree)
                    {
                        if (thing.Turn * 97 % 1 > Trees[id.Level]) continue;
                        size *= 1 + 0.35f * (1 - Trees[id.Level]);
                    }
                    else if (size < 0.5f * (id.Step - 1)) continue; // smaller than a dot from here
                    foreach (var kind in stand.Kinds[id.Level])
                    {
                        if (!rows.TryGetValue(kind, out var list)) rows.Add(kind, list = []);
                        var turn = (float)thing.Turn * Mathf.Tau;
                        float c = MathF.Cos(turn) * size, s = MathF.Sin(turn) * size;
                        // far land is drawn coarsely: a little deeper, and nothing hangs in the air
                        var y = (float)(thing.Y - low) - stand.Sink * size - 0.12f * (id.Step - 1);
                        CollectionExtensions.AddRange(list, [c, stand.Lean * _wind.X * size, s, (float)(i * World.ScatterTile + thing.X - corner), 0, size, 0, y, -s, stand.Lean * _wind.Y * size, c, (float)(k * World.ScatterTile + thing.Z - corner)]);
                    }
                }
            }
        return [.. rows.Select(pair => new LandPatch(pair.Key, [.. pair.Value], Box(pair.Value, 12, 11)))];
    }

    // ---- low growth ----

    /// <summary>Clumps spread evenly over the triangles that lie flat enough, as many as the materials under them allow.</summary>
    private List<LandPatch> Grass(ChunkMesh chunk, bool close, int patch, CancellationToken cancel)
    {
        var across = ChunkId.Cells / patch;
        var rows = new List<float>?[across * across];
        var id = chunk.Id;
        var dice = new Dice(HashCode(id, close));
        Span<float> weights = stackalloc float[8];
        for (var t = 0; t < chunk.Indices.Length; t += 3)
        {
            if (t % 3000 == 0) cancel.ThrowIfCancellationRequested();
            int a = chunk.Indices[t], b = chunk.Indices[t + 1], c = chunk.Indices[t + 2];
            Vector3 pa = At(chunk.Positions, a), pb = At(chunk.Positions, b), pc = At(chunk.Positions, c);
            var span = (pc - pa).Cross(pb - pa);
            var area = span.Length() * 0.5f;
            if (area < 1e-5f || span.Y / (2 * area) < 0.66f) continue;
            float densest = 0;
            foreach (var v in (ReadOnlySpan<int>)[a, b, c])
            {
                float density = 0;
                for (var m = 0; m < 8; m++) density += chunk.Materials[v * 8 + m] / 255f * (close ? _growth[m].Near : _growth[m].Far);
                densest = Math.Max(densest, density);
            }
            var tries = area * densest * _amount;
            for (var n = (int)tries + (dice.Next() < tries % 1 ? 1 : 0); n > 0; n--)
            {
                float u = dice.Next(), v = dice.Next(), keep = dice.Next() * densest;
                if (u + v > 1) (u, v) = (1 - u, 1 - v);
                var place = pa + (pb - pa) * u + (pc - pa) * v;
                float sum = 0, low = 0, high = 0, dry = 0, wide = 0;
                for (var m = 0; m < 8; m++)
                {
                    var share = (chunk.Materials[a * 8 + m] * (1 - u - v) + chunk.Materials[b * 8 + m] * u + chunk.Materials[c * 8 + m] * v) / 255f;
                    var growth = _growth[m];
                    weights[m] = share * (close ? growth.Near : growth.Far);
                    sum += weights[m];
                    low += weights[m] * growth.Low;
                    high += weights[m] * growth.High;
                    dry += weights[m] * growth.Dry;
                    wide += weights[m] * growth.Wide;
                }
                if (keep > sum || sum <= 0) continue;
                // taller and drier in slow drifts that depend only on the place, so they run on across chunks
                double x = id.X * 32.0 + place.X, z = id.Z * 32.0 + place.Z;
                var drift = (float)(0.5 + 0.25 * Math.Sin(x * 0.31 + 1.7 * Math.Sin(z * 0.13)) + 0.25 * Math.Sin(z * 0.27 + 1.9 * Math.Sin(x * 0.11 + 2)));
                var tall = Mathf.Lerp(low, high, 0.7f * drift + 0.3f * dice.Next()) / sum;
                var spread = tall * 0.75f + 0.12f;
                var turn = dice.Next() * Mathf.Tau;
                float cos = MathF.Cos(turn) * spread, sin = MathF.Sin(turn) * spread;
                var cell = Math.Clamp((int)(place.Z / patch), 0, across - 1) * across + Math.Clamp((int)(place.X / patch), 0, across - 1);
                CollectionExtensions.AddRange(rows[cell] ??= new(4096), [cos, 0, sin, place.X, 0, tall, 0, place.Y - 0.02f, -sin, 0, cos, place.Z,
                    Math.Clamp(dry / sum + 0.5f * (drift - 0.5f) + 0.36f * (dice.Next() - 0.5f), 0, 1), dice.Next(), wide / sum * (0.85f + 0.35f * dice.Next()), tall]);
            }
        }
        var kind = close ? _closeGrass : _farGrass;
        return [.. rows.Where(r => r != null).Select(r => new LandPatch(kind, [.. r!], Box(r!, 16, 2)))];
    }

    private static Vector3 At(float[] numbers, int i) => new(numbers[i * 3], numbers[i * 3 + 1], numbers[i * 3 + 2]);

    /// <summary>The box around all rows; size is how far a thing of scale 1 reaches.</summary>
    private static Aabb Box(List<float> rows, int stride, float size)
    {
        Vector3 low = Vector3.Inf, high = -Vector3.Inf;
        for (var i = 0; i < rows.Count; i += stride)
        {
            var at = new Vector3(rows[i + 3], rows[i + 7], rows[i + 11]);
            var reach = Vector3.One * size * Math.Max(rows[i + 5], 0.2f) * 0.7f;
            low = low.Min(at - reach * new Vector3(1, 0.3f, 1));
            high = high.Max(at + reach);
        }
        return new Aabb(low, high - low);
    }

    private static ulong HashCode(ChunkId id, bool close)
    {
        var h = 0x9E3779B97F4A7C15UL;
        foreach (var part in new[] { id.X, id.Y, id.Z, close ? 1 : 0 }) h = (h ^ (uint)part) * 0xBF58476D1CE4E5B9UL + (h >> 29);
        return h;
    }

    private struct Dice(ulong state)
    {
        public float Next()
        {
            state += 0x9E3779B97F4A7C15UL;
            var z = (state ^ (state >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return (float)((z ^ (z >> 31)) >> 40) / (1 << 24);
        }
    }
}
