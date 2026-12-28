using Godot;
using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>
/// Turns the solid cells of the site into one smooth, continuous surface (surface nets over a smoothed solidity field).
/// Pure geometry of the station look: it is handed cells and gives back arrays; it knows no rule and changes nothing.
///
/// Ground nobody has touched is an eased height map: steps of the cells become banks. Near an edit the field is how much earth
/// there is around a point, minus one half, so holes come out scooped and fill heaped. Noise roughens both. Two promises, held
/// by the tests: around the middle of every cell its sign is the cell's own (so no block vanishes and no hole closes, however
/// thin), and the field depends only on the place and on cells at most <see cref="Margin"/> away (so chunks meet exactly).
/// Distances are in metres; one cell is one metre.
/// </summary>
public partial class SmoothEarth : RefCounted
{
    /// <summary>Lattice steps in a cell, and how many cells away an edit can still move the surface.</summary>
    private const int Cuts = 4;
    public const int Margin = 2;
    /// <summary>Cells along one side of a piece of the collision surface; only pieces that an edit moved are made again.</summary>
    private const int Piece = 4;
    private const float Step = 1f / Cuts;
    /// <summary>Half the width of the two boxes the earth is averaged over: the near one keeps the shape, the wide one rounds it.</summary>
    private const float Near = 0.49f, Wide = 1.2f, Touched = 0.8f;
    /// <summary>How strongly the wide average wears outer edges and fills inner corners; corners fill little, so a passage stays passable.</summary>
    private const float Wear = 0.30f, Fillet = 0.05f;
    /// <summary>A step in untouched ground becomes a bank this many metres deep to each side: the two add up.</summary>
    private const float Bank = 0.55f, Shoulder = 0.30f;
    /// <summary>How far the untouched ground may lie from the top of a column at its middle, and how wide a correction spreads.</summary>
    private const float Slack = 0.36f, Reach = 1.9f;
    /// <summary>Columns around the chunk that its untouched ground depends on; more than an edit's Margin, as this never changes.</summary>
    public const int Around = 6;
    /// <summary>The surface runs this many lattice steps past the site's border, where a cutting or a heap bulges over it.</summary>
    private const int Beyond = 3;
    /// <summary>Lattice nodes read around a chunk: one for the surface, one for its slope, one for the slope of the noise.</summary>
    private const int Rim = 3;

    private readonly Vector3I _size;
    private readonly int _ground;
    private readonly float[] _worn;
    // noise for the whole site, once: it depends only on the place
    private static float[] _broad = [], _rough = [];
    private readonly int _nx, _ny, _nz;

    // the chunk being built
    private int _x0, _y0, _z0, _sx, _sy, _sz;
    private float[] _field = [], _old = [], _wide = [];
    /// <summary>The ground of a chunk before any edit: its cells, its height map, and the field with the height it was made for.</summary>
    private sealed class Land(byte[] cells, float[] banks)
    {
        public readonly byte[] Cells = cells;
        public readonly float[] Banks = banks;
        public float[]? Field;
        public int Height;
    }
    private readonly Dictionary<Vector2I, Land> _befores = [];

    public SmoothEarth() : this(new Vector3I(16, 8, 16), 2) { }

    private SmoothEarth(Vector3I size, int ground)
    {
        _size = size;
        _ground = ground;
        _worn = new float[(size.X + 1) * (size.Z + 1) * Cuts * Cuts];
        _nx = size.X * Cuts + 2 * (Beyond + Rim) + 1;
        _ny = size.Y * Cuts + 2 * Rim + 3;
        _nz = size.Z * Cuts + 2 * (Beyond + Rim) + 1;
        if (_broad.Length > 0) return;  // the same for every mesher
        _broad = new float[_nx * _ny * _nz];
        _rough = new float[_nx * _ny * _nz];
        for (int x = 0, at = 0; x < _nx; x++)
            for (int y = 0; y < _ny; y++)
                for (int z = 0; z < _nz; z++, at++)
                {
                    var p = new Vector3(x, y, z) * Step;
                    _broad[at] = Noise(p * new Vector3(0.62f, 0.50f, 0.62f), 11) * 0.72f + Noise(p * 1.25f, 23) * 0.28f;
                    _rough[at] = Noise(p * new Vector3(1.9f, 2.6f, 1.9f), 37);
                }
    }

    /// <summary>How trodden the ground is (0 to 1) at every lattice point of the site, x first: (16 * 4 + 1) squared values.</summary>
    public void SetWorn(float[] worn)
    {
        int row = _size.Z * Cuts + 1;
        for (int x = 0; x < _size.X * Cuts; x++)
            for (int z = 0; z < _size.Z * Cuts; z++) _worn[x * _size.Z * Cuts + z] = worn[x * row + z];
    }

    private float Worn(float x, float z)
    {
        int i = Math.Clamp((int)(x * Cuts), 0, _size.X * Cuts - 1), k = Math.Clamp((int)(z * Cuts), 0, _size.Z * Cuts - 1);
        return _worn[i * _size.Z * Cuts + k];
    }

    // ---- noise -------------------------------------------------------------------------------------------------------

    private static uint Hash(int x, int y, int z, int seed)
    {
        unchecked
        {
            uint h = (uint)seed * 374761393u + (uint)x * 668265263u + (uint)y * 2246822519u + (uint)z * 3266489917u;
            h = (h ^ (h >> 15)) * 2654435761u;
            h = (h ^ (h >> 13)) * 3266489917u;
            return h ^ (h >> 16);
        }
    }

    private static float Unit(uint h) => (h & 0xFFFFFF) / 16777216f;

    /// <summary>Smooth value noise, about -1 to 1.</summary>
    private static float Noise(Vector3 p, int seed)
    {
        int x = (int)MathF.Floor(p.X), y = (int)MathF.Floor(p.Y), z = (int)MathF.Floor(p.Z);
        float u = Ease(p.X - x), v = Ease(p.Y - y), w = Ease(p.Z - z);
        float At(int dx, int dy, int dz) => Unit(Hash(x + dx, y + dy, z + dz, seed)) * 2f - 1f;
        return Mathf.Lerp(
            Mathf.Lerp(Mathf.Lerp(At(0, 0, 0), At(1, 0, 0), u), Mathf.Lerp(At(0, 1, 0), At(1, 1, 0), u), v),
            Mathf.Lerp(Mathf.Lerp(At(0, 0, 1), At(1, 0, 1), u), Mathf.Lerp(At(0, 1, 1), At(1, 1, 1), u), v), w);
    }

    private static float Ease(float t) => t * t * (3f - 2f * t);
    private static float Smooth(float from, float to, float v) => Ease(Math.Clamp((v - from) / (to - from), 0f, 1f));

    // ---- the field ---------------------------------------------------------------------------------------------------

    private int Index(int x, int y, int z) => ((x - _x0) * _sy + y - _y0) * _sz + z - _z0;

    /// <summary>
    /// Averages the cells (1 = earth) over a box of the given half width around every lattice node, one axis after the other.
    /// Weights come from the node's place alone and are added in the same order in every chunk, so seams get equal numbers.
    /// </summary>
    [MethodImpl(MethodImplOptions.AggressiveOptimization)]
    private float[] Average(float[] cells, Vector3I low, Vector3I span, float half)
    {
        var (xs, xw, xn) = Weights(_x0, _sx, half);
        var (ys, yw, yn) = Weights(_y0, _sy, half);
        var (zs, zw, zn) = Weights(_z0, _sz, half);
        // the last axis is the longest, and adding whole slices is what a processor does fastest
        var a = new float[span.X * span.Y * _sz];
        for (int row = 0; row < span.X * span.Y; row++)
            for (int z = 0; z < _sz; z++)
            {
                float sum = 0f;
                for (int k = 0; k < zn; k++) sum += zw[z * zn + k] * cells[row * span.Z + Math.Clamp(zs[z] + k - low.Z, 0, span.Z - 1)];
                a[row * _sz + z] = sum;
            }
        var b = new float[span.X * _sy * _sz];
        for (int x = 0; x < span.X; x++)
            for (int y = 0; y < _sy; y++)
                for (int k = 0; k < yn; k++)
                    AddScaled(b, (x * _sy + y) * _sz, a, (x * span.Y + Math.Clamp(ys[y] + k - low.Y, 0, span.Y - 1)) * _sz, _sz, yw[y * yn + k]);
        int slice = _sy * _sz;
        var r = new float[_sx * slice];
        for (int x = 0; x < _sx; x++)
            for (int k = 0; k < xn; k++)
                AddScaled(r, x * slice, b, Math.Clamp(xs[x] + k - low.X, 0, span.X - 1) * slice, slice, xw[x * xn + k]);
        return r;
    }

    [MethodImpl(MethodImplOptions.AggressiveOptimization)]
    private static void AddScaled(float[] to, int at, float[] from, int start, int count, float weight)
    {
        if (weight == 0f) return;
        int wide = System.Numerics.Vector<float>.Count, i = 0;
        for (; i <= count - wide; i += wide)
            (new System.Numerics.Vector<float>(to, at + i) + new System.Numerics.Vector<float>(from, start + i) * weight).CopyTo(to, at + i);
        for (; i < count; i++) to[at + i] += from[start + i] * weight;
    }

    private static (int[], float[], int) Weights(int first, int count, float half, float offset = 0f)
    {
        int reach = (int)MathF.Ceiling(half * 2f) + 1;
        var start = new int[count];
        var weights = new float[count * reach];
        for (int i = 0; i < count; i++)
        {
            float p = (first + i) * Step + offset, low = p - half, high = p + half;
            start[i] = (int)MathF.Floor(low);
            for (int k = 0; k < reach; k++)
                weights[i * reach + k] = Math.Max(0f, Math.Min(high, start[i] + k + 1) - Math.Max(low, start[i] + k)) / (2f * half);
        }
        return (start, weights, reach);
    }

    /// <summary>
    /// The field: the eased height map of the ground before any edit, giving way to the averages of the cells themselves where the
    /// box around them holds edited cells (edited; null: none do).
    /// </summary>
    [MethodImpl(MethodImplOptions.AggressiveOptimization)]
    private float[] Field(float[] cells, Vector3I low, Vector3I span, float[] heights, float[] near, float[] wide, float[]? edited)
    {
        var field = new float[near.Length];
        int dx = _sy * _sz, dy = _sz;
        // every slice reads shared numbers and writes its own, so the processor's cores can share the work
        Parallel.For(0, _sx, x =>
        {
            int at = x * dx;
            for (int y = 0; y < _sy; y++)
                for (int z = 0; z < _sz; z++, at++)
                {
                    float s = near[at], w = wide[at], dug = edited == null ? 0f : Smooth(0.005f, 0.10f, edited[at]);
                    float pull = w < 0.5f ? Wear : Fillet;
                    // a thin wall or block is worn less, so that it stays as thick as it is wide
                    if (w < 0.5f) pull *= Smooth(0.10f, 0.42f, w);
                    float f = s + pull * (w - 0.5f) - 0.5f - pull * (s - 0.5f) * 0.5f;
                    float bank = Math.Clamp(heights[x * _sz + z] - (y + _y0) * Step, -0.6f, 0.6f);
                    f = Mathf.Lerp(bank, f, dug);
                    if (Math.Abs(f) < 0.42f && x > 0 && y > 0 && z > 0 && x < _sx - 1 && y < _sy - 1 && z < _sz - 1)
                        f += Rough(x, y, z, wide[at + dx] - wide[at - dx], wide[at + dy] - wide[at - dy], wide[at + 1] - wide[at - 1], w, dug);
                    field[at] = Keep(f, dug, x + _x0, y + _y0, z + _z0, cells, low, span);
                }
        });
        return field;
    }

    private float Rough(int x, int y, int z, float gx, float gy, float gz, float wide, float dug)
    {
        int nx = x + _x0, ny = y + _y0, nz = z + _z0;
        float px = nx * Step, py = ny * Step, pz = nz * Step;
        float across = MathF.Sqrt(gx * gx + gz * gz), steep = across / (across + Math.Abs(gy) + 1e-4f);
        int n = (Math.Clamp(nx + Beyond + Rim, 0, _nx - 1) * _ny + Math.Clamp(ny + Rim, 0, _ny - 1)) * _nz + Math.Clamp(nz + Beyond + Rim, 0, _nz - 1);
        // how far inside the site: at its border the ground has to meet the land around it at exactly the same height
        float inside = Math.Min(Math.Min(px, _size.X - px), Math.Min(pz, _size.Z - pz));
        float level = Mathf.Lerp(0.035f, 0.075f, Smooth(_ground + 0.3f, _ground + 1.2f, py)) * Smooth(0f, 1.2f, inside);
        // narrow places keep their width: there the wide average is far from one half although the near one is not
        float narrow = 1f - Math.Clamp((Math.Abs(wide - 0.5f) - 0.12f) * 3.2f, 0f, 0.8f);
        float wild = (Mathf.Lerp(0f, 0.20f, dug) * _broad[n] + 0.075f * _rough[n]) * narrow - 0.03f * dug;
        // earth beyond the border counts as solid, and the cut stands a little inside it, so no straight edge of the land shows
        float lip = 0.20f * Smooth(0.9f, 0f, inside) * Smooth(_ground + 0.2f, _ground - 0.1f, py);
        return _broad[n] * level * (1f - steep) * dug + (wild + lip) * steep;
    }

    /// <summary>The first promise: a lump in the middle of every solid cell and a gap in the middle of every empty one.</summary>
    private static float Keep(float f, float dug, int nx, int ny, int nz, float[] cells, Vector3I low, Vector3I span)
    {
        int x = nx >> 2, y = ny >> 2, z = nz >> 2;
        float cx = (nx & 3) - 2, cy = (ny & 3) - 2, cz = (nz & 3) - 2;
        float room = Mathf.Lerp(0.10f, 0.30f, dug) * (1f - MathF.Sqrt(cx * cx + cy * cy + cz * cz) * Step / Mathf.Lerp(0.30f, 0.42f, dug)); // never the far corners of a cell, or cells would show
        if (room <= 0f) return f;
        bool solid = cells[(Math.Clamp(x - low.X, 0, span.X - 1) * span.Y + Math.Clamp(y - low.Y, 0, span.Y - 1)) * span.Z + Math.Clamp(z - low.Z, 0, span.Z - 1)] > 0f;
        return solid ? Math.Max(f, room) : Math.Min(f, -room);
    }

    // ---- the surface -------------------------------------------------------------------------------------------------

    private Task<GDictionary>? _work;
    private List<Vector3>[] _pieces = [], _handed = [];

    public bool Started() => _work != null;

    private byte[] _now = [], _before = [];

    /// <summary>
    /// Takes the chunk's cells out of the whole site's (x first, then y, then z) and puts the land around the site beside them.
    /// False, and an empty chunk, when it holds no earth.
    /// </summary>
    public bool Take(byte[] now, byte[] before, int x0, int x1, int z0, int z1, int sizeY)
    {
        _work?.Wait();
        int wide = x1 - x0 + 2 * Margin, tall = sizeY + 2 * Margin, deep = z1 - z0 + 2 * Margin;
        _now = new byte[wide * tall * deep];
        _before = new byte[wide * tall * deep];
        bool any = false;
        for (int x = 0, at = 0; x < wide; x++)
            for (int y = 0; y < tall; y++)
                for (int z = 0; z < deep; z++, at++)
                {
                    int cx = x + x0 - Margin, cy = y - Margin, cz = z + z0 - Margin;
                    if (cx < 0 || cz < 0 || cy < 0 || cx >= _size.X || cz >= _size.Z || cy >= sizeY)
                    {
                        _now[at] = _before[at] = (byte)(cy < _ground ? 1 : 0);
                        continue;
                    }
                    int cell = (cx * sizeY + cy) * _size.Z + cz;
                    _now[at] = now[cell];
                    _before[at] = before[cell];
                    any |= now[cell] != 0 && cx >= x0 && cx < x1 && cz >= z0 && cz < z1;
                }
        if (!any) _work = Task.FromResult(new GDictionary());
        return any;
    }

    /// <summary>Is the ground before any edit the same as in the last build, so that it needs no columns?</summary>
    public bool Knows(int x0, int z0) => Knows(_before, x0, z0);

    /// <summary>Begins <see cref="Build"/> on another thread; it only reads what it is given and touches no node or resource.</summary>
    public void Start(float[] columns, int x0, int x1, int z0, int z1, int sizeY)
    {
        byte[] now = _now, before = _before;
        _work = Task.Run(() => Build(now, before, columns, x0, x1, z0, z1, sizeY));
    }

    /// <summary>Waits for the chunk that was started and hands it over once. "touch" is its surface in pieces for collision shapes, null for each piece that is still what the last call handed over.</summary>
    public GDictionary Finish()
    {
        var made = _work!.GetAwaiter().GetResult();
        _work = null;
        if (made.Count == 0) _pieces = [];
        var touch = new Godot.Collections.Array();
        for (int i = 0; i < _pieces.Length; i++)
        {
            var now = CollectionsMarshal.AsSpan(_pieces[i]);
            bool same = i < _handed.Length && MemoryMarshal.AsBytes(now).SequenceEqual(MemoryMarshal.AsBytes(CollectionsMarshal.AsSpan(_handed[i])));
            touch.Add(same ? default : Variant.From(now.ToArray()));
        }
        _handed = _pieces;
        made["touch"] = touch;
        return made;
    }

    /// <summary>
    /// Builds the chunk [x0, x1) x [z0, z1). now and before are the cells with a margin of <see cref="Margin"/> on all six
    /// sides (x, then y, then z; bit 0 = earth). columns are the tops of the
    /// columns before any edit with a margin of <see cref="Around"/>; they may be empty when <see cref="Knows"/> says so. See earth.gd for what the colours mean.
    /// </summary>
    private GDictionary Build(byte[] now, byte[] before, float[] columns, int x0, int x1, int z0, int z1, int sizeY)
    {
        var low = new Vector3I(x0 - Margin, -Margin, z0 - Margin);
        var span = new Vector3I(x1 - x0 + 2 * Margin, sizeY + 2 * Margin, z1 - z0 + 2 * Margin);
        int fromX = x0 * Cuts - (x0 == 0 ? Beyond : 0), toX = x1 * Cuts + (x1 == _size.X ? Beyond : 0);
        int fromZ = z0 * Cuts - (z0 == 0 ? Beyond : 0), toZ = z1 * Cuts + (z1 == _size.Z ? Beyond : 0);
        int toY = (Highest(now, before, span) - Margin) * Cuts + 3;
        _x0 = fromX - Rim; _y0 = -Rim; _z0 = fromZ - Rim;
        _sx = toX - fromX + 2 * Rim; _sy = toY + 2 * Rim; _sz = toZ - fromZ + 2 * Rim;

        var cells = new float[now.Length];
        var was = new float[now.Length];
        var changed = new float[now.Length];
        bool edits = false;
        for (int i = 0; i < now.Length; i++)
        {
            cells[i] = now[i];
            was[i] = before[i];
            if (now[i] != before[i]) { changed[i] = 1f; edits = true; }
        }
        _wide = Average(cells, low, span, Wide);
        var heights = Heights(was, low, span);
        float[] banks;
        if (Knows(before, x0, z0)) banks = _befores[new Vector2I(x0, z0)].Banks;
        else
        {
            banks = Banks(columns, new Vector3I(x0 - Around, 0, z0 - Around), new Vector3I(x1 - x0 + 2 * Around, 0, z1 - z0 + 2 * Around));
            _befores[new Vector2I(x0, z0)] = new Land(before, banks);
        }
        _field = Field(cells, low, span, banks, Average(cells, low, span, Near), _wide, edits ? Average(changed, low, span, Touched) : null);
        if (edits)
        {
            _old = Before(new Vector2I(x0, z0), was, low, span, banks);
        }
        else { _old = _field; }
        var tops = Tops(heights, low, span);

        var surface = new Surface();
        var slot = new int[_sx * _sy * _sz];
        for (int x = fromX; x < toX; x++)
            for (int y = 0; y < toY; y++)
                for (int z = fromZ; z < toZ; z++)
                {
                    int at = Index(x, y, z);
                    bool solid = _field[at] > 0f;
                    if (solid != _field[at + _sy * _sz] > 0f) Quad(surface, slot, tops, solid, (x, y - 1, z - 1), (x, y, z - 1), (x, y, z), (x, y - 1, z));
                    if (solid != _field[at + _sz] > 0f) Quad(surface, slot, tops, solid, (x - 1, y, z - 1), (x - 1, y, z), (x, y, z), (x, y, z - 1));
                    if (solid != _field[at + 1] > 0f) Quad(surface, slot, tops, solid, (x - 1, y - 1, z), (x, y - 1, z), (x, y, z), (x - 1, y, z));
                }
        var result = surface.Arrays();
        _pieces = surface.Pieces(x0, x1, z0, z1);
        if (surface.Indices.Count > 0) Dress(surface, result);
        return result;
    }

    /// <summary>True when the untouched ground of this chunk is already worked out for these cells.</summary>
    private bool Knows(byte[] before, int x0, int z0) =>
        _befores.TryGetValue(new Vector2I(x0, z0), out var kept) && kept.Cells.AsSpan().SequenceEqual(before);

    private float[] Before(Vector2I key, float[] was, Vector3I low, Vector3I span, float[] banks)
    {
        var kept = _befores[key];
        if (kept.Field == null || kept.Height != _sy)
        {
            kept.Field = Field(was, low, span, banks, Average(was, low, span, Near), Average(was, low, span, Wide), null);
            kept.Height = _sy;
        }
        return kept.Field;
    }

    /// <summary>How many of the chunk's layers, margin included, hold any earth now or held some before; above them there is only air.</summary>
    private static int Highest(byte[] now, byte[] before, Vector3I span)
    {
        int most = 0;
        for (int i = 0; i < now.Length; i++)
            if (now[i] + before[i] != 0) most = Math.Max(most, i / span.Z % span.Y + 1);
        return most;
    }

    /// <summary>The top of every column of cells before any edit.</summary>
    private static float[] Heights(float[] was, Vector3I low, Vector3I span)
    {
        var heights = new float[span.X * span.Z];
        for (int x = 0; x < span.X; x++)
            for (int z = 0; z < span.Z; z++)
                for (int y = 0; y < span.Y; y++)
                    if (was[(x * span.Y + y) * span.Z + z] > 0f) heights[x * span.Z + z] = low.Y + y + 1;
        return heights;
    }

    /// <summary>
    /// The untouched ground as a height map over the chunk's lattice columns: steps eased into banks, uneven tops, and wide soft
    /// corrections where that would leave the middle of a column's top cell bare or bury the one above it. So corners of the
    /// cells become noses of a bank. columns covers a margin of Around, so chunks agree on every number at a seam.
    /// </summary>
    private float[] Banks(float[] columns, Vector3I low, Vector3I span)
    {
        // a lattice wide enough to see every column whose correction reaches the chunk
        const int more = (int)(Reach * Cuts) + 2;
        int fx = _x0 - more, fz = _z0 - more, nx = _sx + 2 * more, nz = _sz + 2 * more;
        var eased = Eased(columns, low, span, fx, fz, nx, nz);
        var land = new float[nx * nz];
        for (int x = 1; x < nx - 1; x++)
            for (int z = 1; z < nz - 1; z++)
            {
                int at = x * nz + z;
                float px = (x + fx) * Step, pz = (z + fz) * Step, e = eased[at];
                float slope = new Vector2(eased[at + nz] - eased[at - nz], eased[at + 1] - eased[at - 1]).Length() / (2f * Step);
                float inside = Math.Min(Math.Min(px, _size.X - px), Math.Min(pz, _size.Z - pz));
                float swell = Noise(new Vector3(px * 0.42f, 3.5f, pz * 0.42f), 51) * 0.62f + Noise(new Vector3(px * 1.05f, 7.5f, pz * 1.05f), 52) * 0.38f;
                float much = Mathf.Lerp(0.04f, 0.27f, Smooth(_ground + 0.1f, _ground + 1.1f, e)) + 0.10f * Smooth(0.3f, 1.6f, slope);
                land[at] = e + swell * much * Smooth(0f, 1.4f, inside);
            }
        var banks = new float[_sx * _sz];
        var up = new float[_sx * _sz];
        var down = new float[_sx * _sz];
        for (int cx = low.X; cx < low.X + span.X; cx++)
            for (int cz = low.Z; cz < low.Z + span.Z; cz++)
            {
                int ix = cx * Cuts + 2 - fx, iz = cz * Cuts + 2 - fz;
                if (ix < 1 || iz < 1 || ix >= nx - 1 || iz >= nz - 1) continue;
                float off = columns[(cx - low.X) * span.Z + cz - low.Z] - land[ix * nz + iz];
                if (Math.Abs(off) <= Slack) continue;
                off -= Math.Sign(off) * Slack;
                for (int x = Math.Max(0, ix - more); x < Math.Min(_sx, ix - more + 2 * more); x++)
                    for (int z = Math.Max(0, iz - more); z < Math.Min(_sz, iz - more + 2 * more); z++)
                    {
                        float ex = x + _x0 - cx * Cuts - 2, ez = z + _z0 - cz * Cuts - 2;
                        float push = off * Smooth(Reach, 0f, MathF.Sqrt(ex * ex + ez * ez) * Step);
                        int at = x * _sz + z;
                        up[at] = Math.Max(up[at], push);
                        down[at] = Math.Min(down[at], push);
                    }
            }
        for (int x = 0; x < _sx; x++)
            for (int z = 0; z < _sz; z++)
                banks[x * _sz + z] = land[(x + more) * nz + z + more] + up[x * _sz + z] + down[x * _sz + z];
        return banks;
    }

    /// <summary>The columns' tops averaged with soft shoulders, so a step becomes a bank.</summary>
    private static float[] Eased(float[] columns, Vector3I low, Vector3I span, int fx, int fz, int nx, int nz)
    {
        var across = new float[nx * span.Z];
        var eased = new float[nx * nz];
        for (int part = -2; part <= 2; part++)
        {
            var (xs, xw, xn) = Weights(fx, nx, Bank, part * Shoulder * 0.5f);
            for (int x = 0; x < nx; x++)
                for (int k = 0; k < xn; k++)
                    for (int c = 0; c < span.Z; c++) across[x * span.Z + c] += 0.2f * xw[x * xn + k] * columns[Math.Clamp(xs[x] + k - low.X, 0, span.X - 1) * span.Z + c];
        }
        for (int part = -2; part <= 2; part++)
        {
            var (zs, zw, zn) = Weights(fz, nz, Bank, part * Shoulder * 0.5f);
            for (int x = 0; x < nx; x++)
                for (int z = 0; z < nz; z++)
                    for (int k = 0; k < zn; k++) eased[x * nz + z] += 0.2f * zw[z * zn + k] * across[x * span.Z + Math.Clamp(zs[z] + k - low.Z, 0, span.Z - 1)];
        }
        return eased;
    }

    /// <summary>The height of the ground before any edit, eased from column to column, at every lattice column of the chunk.</summary>
    private float[] Tops(float[] heights, Vector3I low, Vector3I span)
    {
        var tops = new float[_sx * _sz];
        for (int x = 0; x < _sx; x++)
            for (int z = 0; z < _sz; z++)
            {
                float px = (x + _x0) * Step - 0.5f - low.X, pz = (z + _z0) * Step - 0.5f - low.Z;
                int cx = Math.Clamp((int)MathF.Floor(px), 0, span.X - 2), cz = Math.Clamp((int)MathF.Floor(pz), 0, span.Z - 2);
                float u = Math.Clamp(px - cx, 0f, 1f), w = Math.Clamp(pz - cz, 0f, 1f);
                int i = cx * span.Z + cz;
                tops[x * _sz + z] = Mathf.Lerp(Mathf.Lerp(heights[i], heights[i + 1], w), Mathf.Lerp(heights[i + span.Z], heights[i + span.Z + 1], w), u);
            }
        return tops;
    }

    private void Quad(Surface to, int[] slot, float[] tops, bool solid, (int, int, int) a, (int, int, int) b, (int, int, int) c, (int, int, int) d)
    {
        int ia = Point(to, slot, tops, a), ib = Point(to, slot, tops, b), ic = Point(to, slot, tops, c), id = Point(to, slot, tops, d);
        // the land around the site draws its own flat ground
        if (to.Outside[ia] && to.Outside[ib] && to.Outside[ic] && to.Outside[id]) return;
        if (!solid) (ib, id) = (id, ib);
        // the shorter diagonal, and always the same one of two equal ones
        if (to.Points[ia].DistanceSquaredTo(to.Points[ic]) <= to.Points[ib].DistanceSquaredTo(to.Points[id]))
        {
            to.Triangle(ia, ic, ib);
            to.Triangle(ia, id, ic);
        }
        else
        {
            to.Triangle(ia, id, ib);
            to.Triangle(ib, id, ic);
        }
    }

    /// <summary>The surface point inside one lattice box: the middle of the places where its edges cross the surface.</summary>
    private int Point(Surface to, int[] slot, float[] tops, (int X, int Y, int Z) box)
    {
        int at = Index(box.X, box.Y, box.Z);
        if (slot[at] > 0) return slot[at] - 1;
        Span<float> f = stackalloc float[8];
        int dx = _sy * _sz, dy = _sz;
        for (int i = 0; i < 8; i++) f[i] = _field[at + ((i & 1) != 0 ? dx : 0) + ((i & 2) != 0 ? dy : 0) + ((i & 4) != 0 ? 1 : 0)];
        var sum = Vector3.Zero;
        int count = 0;
        for (int axis = 0; axis < 3; axis++)
            for (int i = 0; i < 8; i++)
            {
                int bit = 1 << axis;
                if ((i & bit) != 0 || f[i] > 0f == f[i | bit] > 0f) continue;
                var p = new Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
                p[axis] = f[i] / (f[i] - f[i | bit]);
                sum += p;
                count++;
            }
        var part = sum / Math.Max(count, 1);
        var place = (new Vector3(box.X, box.Y, box.Z) + part) * Step;
        Span<float> w = stackalloc float[8];
        for (int i = 0; i < 8; i++)
            w[i] = ((i & 1) != 0 ? part.X : 1f - part.X) * ((i & 2) != 0 ? part.Y : 1f - part.Y) * ((i & 4) != 0 ? part.Z : 1f - part.Z);
        Vector3 slope = Vector3.Zero;
        float old = 0f, wide = 0f, top = 0f;
        for (int i = 0; i < 8; i++)
        {
            int n = at + ((i & 1) != 0 ? dx : 0) + ((i & 2) != 0 ? dy : 0) + ((i & 4) != 0 ? 1 : 0);
            slope += w[i] * new Vector3(_field[n + dx] - _field[n - dx], _field[n + dy] - _field[n - dy], _field[n + 1] - _field[n - 1]);
            old += w[i] * _old[n];
            wide += w[i] * _wide[n];
            top += w[i] * tops[(box.X + (i & 1) - _x0) * _sz + box.Z + ((i >> 2) & 1) - _z0];
        }
        var normal = slope.LengthSquared() > 1e-10f ? -slope.Normalized() : Vector3.Up;
        bool outside = place.X < 0f || place.Z < 0f || place.X > _size.X || place.Z > _size.Z;
        bool flat = outside && Math.Abs(place.Y - _ground) < 0.12f && normal.Y > 0.9f;
        if (flat) place.Y = Math.Min(place.Y, _ground) - 0.02f;  // just under the land that takes over here
        float worn = Worn(place.X, place.Z);
        slot[at] = to.Add(place, normal, new Color(1f - worn, Smooth(0.03f, 0.17f, old), Smooth(-0.03f, -0.17f, old), Math.Clamp(1f - (wide - 0.5f) * 1.7f, 0.35f, 1f)),
            new Vector2(top - place.Y, place.Y), new Vector2(old, worn), flat) + 1;
        return slot[at] - 1;
    }

    private sealed class Surface
    {
        public readonly List<Vector3> Points = [], Normals = [];
        public readonly List<Color> Colors = [];
        public readonly List<Vector2> Depths = [], Marks = [];
        public readonly List<bool> Outside = [];
        public readonly List<int> Indices = [];

        public int Add(Vector3 p, Vector3 n, Color c, Vector2 depth, Vector2 marks, bool outside)
        {
            Points.Add(p); Normals.Add(n); Colors.Add(c); Depths.Add(depth); Marks.Add(marks); Outside.Add(outside);
            return Points.Count - 1;
        }

        public void Triangle(int a, int b, int c) { Indices.Add(a); Indices.Add(b); Indices.Add(c); }

        /// <summary>The same triangles, corner by corner, as collision shapes want them, in squares of <see cref="Piece"/> cells.</summary>
        public List<Vector3>[] Pieces(int x0, int x1, int z0, int z1)
        {
            int wide = (x1 - x0 + Piece - 1) / Piece, deep = (z1 - z0 + Piece - 1) / Piece;
            var pieces = new List<Vector3>[wide * deep];
            for (int i = 0; i < pieces.Length; i++) pieces[i] = [];
            for (int i = 0; i < Indices.Count; i += 3)
            {
                Vector3 a = Points[Indices[i]], b = Points[Indices[i + 1]], c = Points[Indices[i + 2]], middle = (a + b + c) / 3f;
                int x = Math.Clamp((int)MathF.Floor((middle.X - x0) / Piece), 0, wide - 1);
                int z = Math.Clamp((int)MathF.Floor((middle.Z - z0) / Piece), 0, deep - 1);
                pieces[x * deep + z].AddRange([a, b, c]);
            }
            return pieces;
        }

        public GDictionary Arrays() => new()
        {
            ["points"] = Points.ToArray(), ["normals"] = Normals.ToArray(), ["colors"] = Colors.ToArray(),
            ["depths"] = Depths.ToArray(), ["marks"] = Marks.ToArray(), ["indices"] = Indices.ToArray(),
        };
    }

    // ---- what lies on it ---------------------------------------------------------------------------------------------

    /// <summary>
    /// Scatters grass, clods, stones and roots over the triangles. Every choice is a hash of the triangle's place, so an
    /// edit changes only what stands on the ground that moved. Grass rows are 16 floats, the rest 12 (MultiMesh buffers).
    /// </summary>
    private static void Dress(Surface s, GDictionary result)
    {
        List<float> tall = [], sparse = [], clods = [], stones = [], roots = [];
        for (int t = 0; t < s.Indices.Count; t += 3)
        {
            int ia = s.Indices[t], ib = s.Indices[t + 1], ic = s.Indices[t + 2];
            Vector3 a = s.Points[ia], b = s.Points[ib], c = s.Points[ic];
            var cross = (b - a).Cross(c - a);
            float area = cross.Length() * 0.5f;
            if (area < 1e-5f) continue;
            var n = (s.Normals[ia] + s.Normals[ib] + s.Normals[ic]).Normalized();
            var middle = (a + b + c) / 3f;
            uint seed = Hash((int)MathF.Round(middle.X * 64f), (int)MathF.Round(middle.Y * 64f), (int)MathF.Round(middle.Z * 64f), 5);
            var dice = new Dice(seed);
            var color = (s.Colors[ia] + s.Colors[ib] + s.Colors[ic]) / 3f;
            float old = (s.Marks[ia].X + s.Marks[ib].X + s.Marks[ic].X) / 3f;
            float depth = (s.Depths[ia].X + s.Depths[ib].X + s.Depths[ic].X) / 3f;
            if (s.Outside[ia] || s.Outside[ib] || s.Outside[ic]) continue;
            Vector3 Somewhere()
            {
                float u = dice.Next(), v = dice.Next();
                if (u + v > 1f) { u = 1f - u; v = 1f - v; }
                return a + (b - a) * u + (c - a) * v;
            }
            float sod = Smooth(0.10f, 0.03f, Math.Abs(old)) * color.R;
            float patch = Noise(middle * 0.9f, 53);
            float cover = sod * (n.Y > 0.80f ? 1f : Smooth(0.10f, 0.75f, n.Y + patch * 0.35f));
            float foot = 1f - color.A;  // sheltered: taller
            for (float left = area * 38f * cover; dice.Next() < left; left -= 1f)
            {
                float height = Mathf.Lerp(0.085f, 0.17f, dice.Next()) + patch * 0.035f + foot * 0.22f + (n.Y < 0.75f ? 0.05f : 0f);
                Grass(dice.Next() < 0.28f ? sparse : tall, Somewhere() - n * 0.015f, height, dice, patch);
            }
            float fresh = Math.Max(color.G, color.B);
            if (n.Y > 0.55f && dice.Next() < area * 16f * fresh * (0.5f + 1.2f * foot))
                Lump(clods, Somewhere(), Mathf.Lerp(0.02f, 0.075f, dice.Next() * dice.Next()), dice);
            if (n.Y > 0.6f && foot > 0.12f && dice.Next() < area * 5f * foot * (1f - fresh))
                Lump(stones, Somewhere(), Mathf.Lerp(0.04f, 0.12f, dice.Next() * dice.Next()), dice);
            if (n.Y is < 0.45f and > -0.5f && dice.Next() < area * (depth > 1.2f ? 0.9f : 0.35f) * (1f - color.B))
                Lump(stones, Somewhere() - n * 0.04f, Mathf.Lerp(0.05f, 0.14f, dice.Next()), dice);
            if (n.Y < 0.35f && fresh > 0.4f && color.B < 0.3f && depth < 0.75f && dice.Next() < area * 9f)
                Root(roots, Somewhere() - n * 0.02f, n, Mathf.Lerp(0.10f, 0.26f, dice.Next()), dice);
        }
        result["grass_near"] = tall.ToArray();
        result["grass_far"] = sparse.ToArray();
        result["clods"] = clods.ToArray();
        result["stones"] = stones.ToArray();
        result["roots"] = roots.ToArray();
    }

    private struct Dice(uint seed)
    {
        private uint _state = seed | 1u;
        public float Next()
        {
            _state ^= _state << 13; _state ^= _state >> 17; _state ^= _state << 5;
            return Unit(_state >> 3);
        }
    }

    /// <summary>One clump as plants.gd plants it: a transform, then dryness, random, blade width, height.</summary>
    private static void Grass(List<float> to, Vector3 at, float height, Dice dice, float patch)
    {
        dice.Next();
        float turn = dice.Next() * MathF.Tau, spread = height * 0.75f + 0.12f, c = MathF.Cos(turn) * spread, s = MathF.Sin(turn) * spread;
        to.AddRange([c, 0f, s, at.X, 0f, height, 0f, at.Y, -s, 0f, c, at.Z,
            Math.Clamp(0.5f + patch * 0.4f + (dice.Next() - 0.5f) * 0.35f, 0f, 1f), dice.Next(), 0.85f + 0.35f * dice.Next(), height]);
    }

    private static void Lump(List<float> to, Vector3 at, float size, Dice dice)
    {
        dice.Next();
        var turn = Basis.FromEuler(new Vector3(dice.Next() - 0.5f, dice.Next() * MathF.Tau, dice.Next() - 0.5f));
        Place(to, turn.Scaled(new Vector3(size, size * 0.8f, size)), at);
    }

    /// <summary>A root hangs out of the cut and then down.</summary>
    private static void Root(List<float> to, Vector3 at, Vector3 outward, float length, Dice dice)
    {
        dice.Next();
        var side = new Vector3(outward.X, 0f, outward.Z);
        side = side.LengthSquared() > 0.01f ? side.Normalized().Rotated(Vector3.Up, dice.Next() - 0.5f) : Vector3.Right.Rotated(Vector3.Up, dice.Next() * MathF.Tau);
        Place(to, new Basis(side, Vector3.Up, side.Cross(Vector3.Up)).ScaledLocal(new Vector3(length, length, length)), at);
    }

    private static void Place(List<float> to, Basis b, Vector3 at) =>
        to.AddRange([b.X.X, b.Y.X, b.Z.X, at.X, b.X.Y, b.Y.Y, b.Z.Y, at.Y, b.X.Z, b.Y.Z, b.Z.Z, at.Z]);
}
