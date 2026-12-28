using Godot;
using System;
using System.Collections.Generic;
using System.Numerics;

namespace MAO.WorldLab;

/// <summary>
/// The arithmetic of sky_light.gd (read that first): from which cells are earth, how much of the sky reaches every place.
/// Purely visual: it is told which cells are solid and hands back texels; no rule reads it and nothing of it is saved.
///
/// Three steps, and an edit repeats each only where its result can differ:
///   rays    from the middle of every empty cell a fixed fan of rays goes up; those that leave the site count
///   spread  light passes on from cell to cell for a few cells, weaker each time, so a passage darkens gradually
///   texels  two per metre, smoothed between cells joined by an opening, never through earth or around its edge
/// It is C# because one cut has to cost well under a frame; the same loops in GDScript took many milliseconds.
/// </summary>
public partial class SkyCells : RefCounted
{
    /// <summary>Texels per cell, and cells kept around the site.</summary>
    private const int Fine = 2, Margin = 1;
    /// <summary>A place that sees this share of the fan counts as open: a wall on one side alone does not make it a cave.</summary>
    private const float Open = 0.62f;
    /// <summary>What a cell passes on to the next one, and over how many cells.</summary>
    private const float Spread = 0.6f;
    private const int Reach = 5;
    /// <summary>With more changed cells than this (a load, a reset) everything is worked out again, which bounds the cost.</summary>
    private const int Many = 32;
    private const int Rays = 48;
    private const ulong AllRays = (1UL << Rays) - 1;

    /// <summary>The fan: rays in the ring, sine of its height angle, turn in degrees. Every ray stands for the same part of the
    /// sky, and the fan looks the same from all four sides.</summary>
    private static readonly (int Count, double Up, double Turn)[] Rings = { (12, 0.125, 0), (16, 0.417, 11.25), (12, 0.708, 0), (8, 0.917, 22.5) };

    private Vector3I _size, _cells, _texels;
    private int _ground, _roof;                       // no earth at _roof or above; may be too high after digging, never too low
    private int _stepX, _stepY;
    private int[] _around = Array.Empty<int>();
    private Vector3I[][] _rays = Array.Empty<Vector3I[]>();
    private bool[] _solid = Array.Empty<bool>();
    private ulong[] _seen = Array.Empty<ulong>();     // one bit per ray that reaches the sky
    private readonly float[][] _light = new float[Reach + 1][]; // after 0..Reach steps of spreading; 0 is the rays alone
    private byte[] _target = Array.Empty<byte>(), _shown = Array.Empty<byte>(), _from = Array.Empty<byte>();
    private readonly HashSet<int> _fading = new();    // the light byte of every texel that is not there yet
    private readonly HashSet<int> _layers = new();    // texture layers that differ from what was last taken

    /// <summary>Cells whose light was worked out again by the last change.</summary>
    public int Recomputed { get; private set; }

    /// <summary>size: the site in cells. ground: the height below which the land around it is solid. Starts as open sky.</summary>
    public void Setup(Vector3I size, int ground)
    {
        _size = size;
        _ground = _roof = ground;
        _cells = size + Vector3I.One * (2 * Margin);
        _texels = _cells * Fine;
        _stepX = _cells.Y * _cells.Z;
        _stepY = _cells.Z;
        _around = new[] { _stepX, -_stepX, _stepY, -_stepY, 1, -1 };
        _rays = Fan(_cells);
        int count = _cells.X * _stepX;
        _solid = new bool[count];
        _seen = new ulong[count];
        for (int i = 0; i <= Reach; i++) _light[i] = new float[count];
        _shown = new byte[_texels.X * _texels.Y * _texels.Z * 2];
        Array.Fill(_shown, (byte)255);
        _target = (byte[])_shown.Clone();
        _from = (byte[])_shown.Clone();
    }

    public Vector3I Texels() => _texels;
    /// <summary>Where the texture's low corner lies, seen from the low corner of the site.</summary>
    public Godot.Vector3 Corner() => Godot.Vector3.One * -Margin;
    public bool Settled() => _fading.Count == 0;
    /// <summary>Where the picture is heading: 0 (no sky, or earth) to 1 (open).</summary>
    public float Light(Vector3I cell) => _light[Reach][Index(cell)];
    public byte[] Target() => (byte[])_target.Clone();
    public byte[] Shown() => (byte[])_shown.Clone();
    public int ByteOf(Vector3I texel) => ((texel.Y * _texels.Z + texel.Z) * _texels.X + texel.X) * 2;

    /// <summary>The whole site at once, one byte per cell in the order x, y, z. Shown without a fade.</summary>
    public void Read(byte[] solid)
    {
        int i = 0;
        _roof = _ground;
        for (int x = -Margin; x < _size.X + Margin; x++)
            for (int y = -Margin; y < _size.Y + Margin; y++)
                for (int z = -Margin; z < _size.Z + Margin; z++, i++)
                {
                    var cell = new Vector3I(x, y, z);
                    _solid[i] = Inside(cell) ? solid[(x * _size.Y + y) * _size.Z + z] != 0 : y < _ground;
                    if (_solid[i]) _roof = Math.Max(_roof, y + 1);
                }
        All();
        _shown = (byte[])_target.Clone();
        _fading.Clear();
        for (int y = 0; y < _texels.Y; y++) _layers.Add(y);
    }

    /// <summary>These cells are now earth (1) or air (0). Works out the new light; Fade then brings it into the picture.</summary>
    public void Change(Godot.Collections.Array<Vector3I> cells, byte[] solid)
    {
        var changed = new List<Vector3I>();
        for (int i = 0; i < cells.Count; i++)
        {
            if (!Inside(cells[i]) || _solid[Index(cells[i])] == (solid[i] != 0)) continue;
            _solid[Index(cells[i])] = solid[i] != 0;
            if (solid[i] != 0) _roof = Math.Max(_roof, cells[i].Y + 1);
            changed.Add(cells[i]);
        }
        Recomputed = 0;
        if (changed.Count == 0) return;
        if (changed.Count > Many) All();
        else Some(changed);
        Array.Copy(_shown, _from, _shown.Length);
    }

    /// <summary>Moves the picture to the given part of the way (0..1) from the light before the last change to the light after it.</summary>
    public void Fade(float part)
    {
        int layer = _texels.X * _texels.Z * 2;
        foreach (int at in _fading)
        {
            _shown[at] = part >= 1f ? _target[at] : (byte)MathF.Round(_from[at] + (_target[at] - _from[at]) * part);
            _layers.Add(at / layer);
        }
        if (part >= 1f) _fading.Clear();
    }

    /// <summary>The numbers of the layers that changed since this was last asked.</summary>
    public int[] TakeLayers()
    {
        var list = new int[_layers.Count];
        _layers.CopyTo(list);
        _layers.Clear();
        return list;
    }

    /// <summary>One layer of the texture (x across, z down), two bytes a texel.</summary>
    public byte[] Layer(int y)
    {
        int length = _texels.X * _texels.Z * 2;
        return _shown.AsSpan(y * length, length).ToArray();
    }

    private bool Inside(Vector3I c) => c.X >= 0 && c.Y >= 0 && c.Z >= 0 && c.X < _size.X && c.Y < _size.Y && c.Z < _size.Z;
    private bool Kept(Vector3I c) => Above(c) && c.Y >= -Margin && c.Y < _size.Y + Margin;
    /// <summary>Over the site or the cells kept around it, at any height.</summary>
    private bool Above(Vector3I c) => c.X >= -Margin && c.Z >= -Margin && c.X < _size.X + Margin && c.Z < _size.Z + Margin;
    private int Index(Vector3I c) => ((c.X + Margin) * _cells.Y + c.Y + Margin) * _cells.Z + c.Z + Margin;

    /// <summary>The cells each ray passes after the one it starts in, until it is past anything the site can hold.</summary>
    private static Vector3I[][] Fan(Vector3I cells)
    {
        var rays = new List<Vector3I[]>();
        foreach (var ring in Rings)
            for (int i = 0; i < ring.Count; i++)
            {
                double turn = ring.Turn * Math.PI / 180 + Math.Tau * i / ring.Count, flat = Math.Sqrt(1 - ring.Up * ring.Up);
                double[] way = { Math.Cos(turn) * flat, ring.Up, Math.Sin(turn) * flat };
                var steps = new List<Vector3I>();
                var cell = Vector3I.Zero;
                // distance along the ray to the next wall of the grid on each axis, starting from the middle of a cell
                var stride = new double[3];
                var next = new double[3];
                for (int axis = 0; axis < 3; axis++)
                {
                    stride[axis] = Math.Abs(way[axis]) > 0.0001 ? 1 / Math.Abs(way[axis]) : double.PositiveInfinity;
                    next[axis] = stride[axis] / 2;
                }
                while (true)
                {
                    int axis = next[0] <= next[1] ? (next[0] <= next[2] ? 0 : 2) : (next[1] <= next[2] ? 1 : 2);
                    cell[axis] += Math.Sign(way[axis]);
                    next[axis] += stride[axis];
                    if (cell.Y >= cells.Y || Math.Abs(cell.X) >= cells.X || Math.Abs(cell.Z) >= cells.Z) break;
                    steps.Add(cell);
                }
                rays.Add(steps.ToArray());
            }
        return rays.ToArray();
    }

    /// <summary>Whether that ray gets out from that cell. Past the side of the site it is under the land, or in the open.</summary>
    private bool ReachesSky(Vector3I cell, int ray)
    {
        foreach (var step in _rays[ray])
        {
            var at = cell + step;
            if (at.Y >= _roof) return true;
            if (!Above(at)) return at.Y >= _ground;
            if (_solid[Index(at)]) return false;
        }
        return true;
    }

    private ulong LookUp(Vector3I cell)
    {
        if (_solid[Index(cell)]) return 0;
        if (cell.Y >= _roof) return AllRays;
        ulong seen = 0;
        for (int ray = 0; ray < Rays; ray++)
            if (ReachesSky(cell, ray)) seen |= 1UL << ray;
        return seen;
    }

    /// <summary>High rays count for more than low ones (0.5 + sine of the height), so a hole in the roof tells more than one in a wall.</summary>
    private static float Opened(ulong seen)
    {
        double sum = 0;
        int first = 0;
        foreach (var ring in Rings)
        {
            sum += BitOperations.PopCount((seen >> first) & ((1UL << ring.Count) - 1)) * (0.5 + ring.Up);
            first += ring.Count;
        }
        return MathF.Min(1f, (float)(sum / (Rays * Open))); // the weights add up to Rays
    }

    private float Passed(int index, int layer)
    {
        if (_solid[index]) return 0f;
        float own = _light[0][index], best = 0f;
        if (own >= 1f) return 1f;
        float[] before = _light[layer - 1];
        foreach (int step in _around)
        {
            int other = index + step;
            if (other >= 0 && other < before.Length) best = MathF.Max(best, before[other]);
        }
        return own + (1f - own) * Spread * best;
    }

    private IEnumerable<Vector3I> Box(Vector3I low, Vector3I high)
    {
        low = low.Clamp(-Vector3I.One * Margin, _size);
        high = high.Clamp(-Vector3I.One * Margin, _size);
        for (int x = low.X; x <= high.X; x++)
            for (int y = low.Y; y <= high.Y; y++)
                for (int z = low.Z; z <= high.Z; z++) yield return new Vector3I(x, y, z);
    }

    private void All()
    {
        Recomputed = 0;
        var whole = Box(-Vector3I.One * Margin, _size);
        foreach (var cell in whole)
        {
            int index = Index(cell);
            _seen[index] = LookUp(cell);
            _light[0][index] = Opened(_seen[index]);
            if (!_solid[index]) Recomputed++;
        }
        for (int layer = 1; layer <= Reach; layer++)
            for (int index = 0; index < _solid.Length; index++) _light[layer][index] = Passed(index, layer);
        foreach (var cell in whole) Draw(cell);
    }

    private void Some(List<Vector3I> changed)
    {
        // rays: only those that pass a changed cell can end differently
        var fresh = new HashSet<Vector3I>(changed);
        foreach (var cell in changed)
        {
            bool solid = _solid[Index(cell)];
            _seen[Index(cell)] = LookUp(cell);
            for (int ray = 0; ray < Rays; ray++)
                foreach (var step in _rays[ray])
                {
                    var from = cell - step;
                    if (from.Y < 0) break;
                    if (!Above(from)) continue;
                    int other = Index(from);
                    ulong bit = 1UL << ray;
                    if (_solid[other] || (!solid && ReachesSky(from, ray)) == ((_seen[other] & bit) != 0)) continue;
                    _seen[other] ^= bit;
                    fresh.Add(from);
                }
        }
        var first = new HashSet<Vector3I>();
        foreach (var cell in fresh)
        {
            int index = Index(cell);
            float now = Opened(_seen[index]);
            if (now == _light[0][index] && !changed.Contains(cell)) continue;
            _light[0][index] = now;
            first.Add(cell);
        }
        // spread: each step can only differ next to where the step before did
        var looked = new HashSet<Vector3I>(fresh);
        var dirty = first;
        for (int layer = 1; layer <= Reach; layer++)
        {
            var near = new HashSet<Vector3I>(first);
            foreach (var cell in dirty)
            {
                near.Add(cell);
                for (int axis = 0; axis < 3; axis++)
                    for (int way = -1; way <= 1; way += 2)
                    {
                        var beside = cell;
                        beside[axis] += way;
                        if (Kept(beside)) near.Add(beside);
                    }
            }
            dirty = new HashSet<Vector3I>();
            foreach (var cell in near)
            {
                looked.Add(cell);
                float now = Passed(Index(cell), layer);
                if (now == _light[layer][Index(cell)]) continue;
                _light[layer][Index(cell)] = now;
                dirty.Add(cell);
            }
        }
        Recomputed = looked.Count;
        // a texel looks at the cells around its own
        dirty.UnionWith(changed);
        var draw = new HashSet<Vector3I>();
        foreach (var cell in dirty)
            foreach (var near in Box(cell - Vector3I.One, cell + Vector3I.One)) draw.Add(near);
        foreach (var cell in draw) Draw(cell);
    }

    /// <summary>
    /// The eight texels of a cell: three parts its own light, one part its neighbours' on that side, on every axis. A neighbour
    /// across an edge or a corner takes part only when empty cells join the two, so rooms that touch at an edge stay apart.
    /// </summary>
    private void Draw(Vector3I cell)
    {
        int home = Index(cell);
        bool earth = _solid[home];
        float[] light = _light[Reach];
        Span<bool> joined = stackalloc bool[8];
        Span<int> at = stackalloc int[8];
        for (int octant = 0; octant < 8; octant++)
        {
            var side = new Vector3I(octant & 1, (octant >> 1) & 1, (octant >> 2) & 1);
            float sum = 0f, weight = 0f;
            for (int k = 0; k < 8 && !earth; k++)
            {
                var other = cell;
                int away = 0;
                bool reached = k == 0;
                for (int axis = 0; axis < 3; axis++)
                {
                    if ((k & (1 << axis)) == 0) continue;
                    other[axis] += side[axis] * 2 - 1;
                    away++;
                    reached |= joined[k & ~(1 << axis)];
                }
                joined[k] = reached && Kept(other) && !_solid[at[k] = Index(other)];
                if (!joined[k]) continue;
                float part = away switch { 0 => 27f, 1 => 9f, 2 => 3f, _ => 1f };
                sum += part * light[at[k]];
                weight += part;
            }
            int place = ByteOf((cell + Vector3I.One * Margin) * Fine + side);
            byte value = weight > 0f ? (byte)MathF.Round(sum / weight * 255f) : (byte)0;
            byte air = earth ? (byte)0 : (byte)255;
            bool turned = _target[place + 1] != air;
            _target[place] = value;
            _target[place + 1] = air;
            if (turned)
            {
                // earth became air or air became earth: there is no light from before to fade from
                _shown[place] = value;
                _shown[place + 1] = air;
            }
            if (turned || _shown[place] != value) _fading.Add(place);
            else _fading.Remove(place);
        }
    }
}
