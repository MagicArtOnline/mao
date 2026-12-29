using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>
/// Rivers, lakes and swamp pools from a bounded neighbourhood.
///
/// A triangular lattice of points (one per 256 m, moved about by the seed) carries a water level: the broad land height minus
/// the cut of the valley. Each point drains to its lowest neighbour if that is lower than itself, else it is a lake. So water
/// can only go down, and whether two chunks agree is never a question: both derive the same lattice.
///
/// A point is a river when at least <see cref="MinSources"/> points drain through it within <see cref="Hops"/> steps upstream.
/// With MinSources at most Hops + 1 a river can never vanish on its way down: if its upstream tree is shorter than Hops, the
/// next point sees all of it; otherwise the chain alone already gives the next point enough.
/// </summary>
internal sealed class Rivers
{
    public const double Reach = 120;   // how far a valley can shape the land
    public const double Spacing = 256;
    public const int Hops = 6;
    public const int MinSources = 5;

    private const double RowHeight = 0.8660254037844386 * Spacing;
    private const double Tile = 128;
    private const int Pieces = 6;       // straight pieces per river bend
    private const double PoolGrid = 58;
    private const int Shown = 6;        // lattice steps around a tile whose rivers can matter to it

    private static readonly (int I, int J)[] Around = [(1, 0), (0, 1), (-1, 1), (-1, 0), (0, -1), (1, -1)];

    private readonly Regions _regions;
    private readonly IReadOnlyList<Site> _sites;
    private readonly ulong _lattice, _pools;
    private readonly BoundedCache<(int, int), Strip[]> _tiles;

    public Rivers(ulong seed, Regions regions, IReadOnlyList<Site> sites)
    {
        _regions = regions;
        _sites = sites;
        _lattice = Hash.Channel(seed, 10);
        _pools = Hash.Channel(seed, 11);
        _tiles = new(1024, tile => Build(tile.Item1, tile.Item2));
    }

    public int CachedTiles => _tiles.Count;

    /// <summary>Water around a bent position.</summary>
    public StripField At(double x, double z) => StripField.Of(StripsNear(x, z), x, z, Reach);

    /// <summary>The rivers, lakes and pools (bent coordinates) that can shape the tile around a bent position.</summary>
    public Strip[] StripsNear(double x, double z) => _tiles.Get(((int)Math.Floor(x / Tile), (int)Math.Floor(z / Tile)));

    /// <summary>A lattice point. Drain is the index of the direction it flows to, or -1; Sources counts what drains through it.</summary>
    private struct Node
    {
        public double X, Z, Level;
        public bool Blocked;
        public int Drain, Sources;
        public readonly double Half => 1.4 + 0.75 * Math.Sqrt(Sources);
        public readonly bool IsRiver => Sources >= MinSources;
        public readonly StripPoint Point => new(X, Z, Level, Half);
    }

    private Strip[] Build(int tileX, int tileZ)
    {
        double minX = tileX * Tile, minZ = tileZ * Tile, maxX = minX + Tile, maxZ = minZ + Tile;
        var strips = Lines((minX + maxX) / 2, (minZ + maxZ) / 2);
        var rivers = strips.ToArray();

        // Pools: flat round water in the swamp, wherever no river valley is near.
        const double margin = Reach + 40;
        for (var i = (int)Math.Floor((minX - margin) / PoolGrid); i <= (maxX + margin) / PoolGrid; i++)
            for (var j = (int)Math.Floor((minZ - margin) / PoolGrid); j <= (maxZ + margin) / PoolGrid; j++)
            {
                var h = Hash.At(_pools, i, j);
                double x = (i + Hash.Unit(h, 1)) * PoolGrid, z = (j + Hash.Unit(h, 2)) * PoolGrid;
                var macro = _regions.At(x, z);
                if (Hash.Unit(h) > 0.8 * macro.Regions.Swamp - 0.15 || StripField.Of(rivers, x, z, 60).Edge < 60) continue;
                // Not on a slope, where the next pool would hang above this one.
                if (Math.Abs(_regions.At(x + 40, z).Base - macro.Base) + Math.Abs(_regions.At(x, z + 40).Base - macro.Base) > 2.5) continue;
                var size = Hash.Unit(h, 3);
                AddWater(strips, new StripPoint(x, z, macro.Base - 0.5, 3 + 15 * size * size), h, 1.1);
            }
        return strips.Where(s => s.Touches(minX, minZ, maxX, maxZ, Reach)).ToArray();
    }

    /// <summary>All river bends and lakes within <see cref="Shown"/> lattice steps of a bent position.</summary>
    private List<Strip> Lines(double x, double z)
    {
        const int radius = Shown + Hops + 4, size = 2 * radius + 1;
        var row = (int)Math.Round(z / RowHeight);
        var column = (int)Math.Round(x / Spacing - row * 0.5);
        var nodes = new Node[size, size];
        for (var i = 0; i < size; i++)
            for (var j = 0; j < size; j++)
                nodes[i, j] = Place(column - radius + i, row - radius + j);

        for (var i = 1; i < size - 1; i++)
            for (var j = 1; j < size - 1; j++)
            {
                ref var node = ref nodes[i, j];
                node.Drain = -1;
                if (node.Blocked) continue;
                var lowest = node.Level;
                for (var d = 0; d < Around.Length; d++)
                {
                    ref var next = ref nodes[i + Around[d].I, j + Around[d].J];
                    if (!next.Blocked && next.Level < lowest) (lowest, node.Drain) = (next.Level, d);
                }
            }
        for (var hop = 1; hop <= Hops; hop++) CountSources(nodes, hop);

        var strips = new List<Strip>();
        for (var i = radius - Shown; i <= radius + Shown; i++)
            for (var j = radius - Shown; j <= radius + Shown; j++)
                if (nodes[i, j].IsRiver) AddBends(strips, nodes, i, j);
        return strips;
    }

    private Node Place(int i, int j)
    {
        var h = Hash.At(_lattice, i, j);
        var node = new Node
        {
            X = (i + 0.5 * j + 0.56 * (Hash.Unit(h, 1) - 0.5)) * Spacing,
            Z = (j + 0.56 * (Hash.Unit(h, 2) - 0.5)) * RowHeight,
            Sources = 1,
        };
        var macro = _regions.At(node.X, node.Z);
        node.Level = macro.Base - Lerp(3.2, 1.2, macro.Regions.Swamp);
        node.Blocked = macro.CraterDistance < 1.4;
        return node;
    }

    /// <summary>After hop k, Sources is the number of points that drain through a point within k steps.</summary>
    private static void CountSources(Node[,] nodes, int hop)
    {
        var size = nodes.GetLength(0);
        var before = (Node[,])nodes.Clone();
        for (var i = hop + 1; i < size - hop - 1; i++)
            for (var j = hop + 1; j < size - hop - 1; j++)
            {
                var sources = 1;
                for (var d = 0; d < Around.Length; d++)
                    if (DrainsInto(before, i, j, d, out var from)) sources += from.Sources;
                nodes[i, j].Sources = sources;
            }
    }

    /// <summary>Whether the neighbour in direction d drains into (i, j).</summary>
    private static bool DrainsInto(Node[,] nodes, int i, int j, int d, out Node from)
    {
        from = nodes[i + Around[d].I, j + Around[d].J];
        return !from.Blocked && from.Drain == (d + 3) % 6;
    }

    /// <summary>
    /// The water through one river point: a smooth bend from the midpoint towards each river that arrives to the midpoint
    /// towards the drain. Branches share that last midpoint and its direction, so they join like real confluences.
    /// </summary>
    private void AddBends(List<Strip> strips, Node[,] nodes, int i, int j)
    {
        var node = nodes[i, j];
        var isLake = node.Drain < 0;
        var basin = isLake ? Basin(nodes, i, j) : default;
        var end = isLake ? basin with { Half = node.Half } : Middle(node, nodes[i + Around[node.Drain].I, j + Around[node.Drain].J]);
        var arrives = false;
        for (var d = 0; d < Around.Length; d++)
        {
            if (!DrainsInto(nodes, i, j, d, out var from) || !from.IsRiver) continue;
            arrives = true;
            AddBend(strips, Middle(from, node), node.Point, end, isLake ? basin.Half * 1.7 : 0);
        }
        if (!arrives && !isLake) AddBend(strips, node.Point with { Half = 0.6 }, node.Point, end, 0);
        if (isLake)
        {
            var h = Hash.At(_lattice, (int)Math.Floor(node.X), (int)Math.Floor(node.Z));
            AddWater(strips, basin, h, 4.5);
        }
    }

    /// <summary>
    /// Where a lake lies and how large it is. It is moved out of the way of craters and sites as a whole, and stays small
    /// enough not to touch water of another level: a river that passes by, or the next lake.
    /// </summary>
    private StripPoint Basin(Node[,] nodes, int i, int j)
    {
        var node = nodes[i, j];
        var size = 24 + 10 * Math.Sqrt(node.Sources);
        var centre = Avoid(node.Point with { Half = 2 * size });
        for (var ni = i - 2; ni <= i + 2; ni++)
            for (var nj = j - 2; nj <= j + 2; nj++)
            {
                var other = nodes[ni, nj];
                if ((ni == i && nj == j) || !other.IsRiver) continue;
                var here = Avoid(other.Point);
                if (other.Drain < 0)
                {
                    size = Math.Min(size, 0.22 * Length(here.X - centre.X, here.Z - centre.Z));
                    continue;
                }
                var (ti, tj) = (ni + Around[other.Drain].I, nj + Around[other.Drain].J);
                if (ti == i && tj == j) continue;
                var passing = new Strip(here, Avoid(nodes[ti, tj].Point), 0);
                size = Math.Min(size, 0.42 * passing.Nearest(centre.X, centre.Z).Distance);
            }
        return centre with { Half = Math.Max(size, 6) };
    }

    /// <summary>Standing water: one round basin and three smaller ones that overlap it, all at one level.</summary>
    private static void AddWater(List<Strip> strips, StripPoint centre, uint h, double depth)
    {
        strips.Add(new Strip(centre, centre, depth));
        for (uint k = 0; k < 3; k++)
        {
            var (x, z) = Direction((uint)(Hash.Unit(h, 10 + k) * 1024));
            var arm = centre with
            {
                X = centre.X + x * centre.Half * (0.6 + 0.5 * Hash.Unit(h, 20 + k)),
                Z = centre.Z + z * centre.Half * (0.6 + 0.5 * Hash.Unit(h, 20 + k)),
                Half = centre.Half * (0.4 + 0.5 * Hash.Unit(h, 30 + k)),
            };
            strips.Add(new Strip(arm, arm, depth * 0.7));
        }
    }

    private static StripPoint Middle(Node from, Node to) =>
        new((from.X + to.X) / 2, (from.Z + to.Z) / 2, (from.Level + to.Level) / 2, from.Half);

    /// <summary>A quadratic curve in straight pieces. Water that ends in a lake is already at lake level at its shore.</summary>
    private void AddBend(List<Strip> strips, StripPoint a, StripPoint bend, StripPoint b, double shore)
    {
        var whole = Length(b.X - a.X, b.Z - a.Z);
        shore = Math.Min(shore, 0.75 * whole);
        var previous = Avoid(a);
        for (var k = 1; k <= Pieces; k++)
        {
            var t = (double)k / Pieces;
            double Curve(double p, double q, double r) => Lerp(Lerp(p, q, t), Lerp(q, r, t), t);
            var point = new StripPoint(Curve(a.X, bend.X, b.X), Curve(a.Z, bend.Z, b.Z), Curve(a.Level, bend.Level, b.Level), Curve(a.Half, bend.Half, b.Half));
            if (shore > 0)
            {
                var left = Math.Clamp((Length(point.X - b.X, point.Z - b.Z) - shore) / (whole - shore), 0, 1);
                // A bend can lead away from the lake for a moment; the water still must not rise.
                point = point with { Level = Math.Min(previous.Level, b.Level + (a.Level - b.Level) * left) };
            }
            // The last point is the end itself, to the last bit: the next bend starts there.
            point = k < Pieces ? Avoid(point) : shore > 0 ? b : Avoid(b);
            strips.Add(new Strip(previous, point, 0.7 + 0.16 * point.Half));
            previous = point;
        }
    }

    /// <summary>Pushes water out of craters and hand-made places. Continuous, so a river bends round them and stays whole.</summary>
    private StripPoint Avoid(StripPoint p)
    {
        Span<Crater> near = stackalloc Crater[Regions.MostCraters];
        foreach (var crater in near[.._regions.CratersNear(p.X, p.Z, near)]) p = Push(p, crater.X, crater.Z, crater.Radius * 1.15 + p.Half);
        foreach (var site in _sites)
        {
            var (x, z) = _regions.Bend(site.X, site.Z);
            p = Push(p, x, z, site.Radius + site.Blend + p.Half + 12);
        }
        return p;
    }

    private static StripPoint Push(StripPoint p, double x, double z, double clear)
    {
        double dx = p.X - x, dz = p.Z - z, r = Length(dx, dz);
        if (r >= 3 * clear) return p;
        if (r < 0.001) (dx, dz, r) = (0.001, 0, 0.001);
        var left = 1 - r / (3 * clear);
        var stretch = (r + clear * left * left) / r;
        return p with { X = x + dx * stretch, Z = z + dz * stretch };
    }
}
