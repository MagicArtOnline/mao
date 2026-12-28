using static MAO.WorldGen.Noise;

namespace MAO.WorldGen;

/// <summary>
/// Trails that can always be walked, from a bounded neighbourhood. A triangular lattice of stops (about 450 m apart) is
/// joined as a tree: every stop has a trail to a neighbour one step closer to the origin, so from any stop the start can be
/// reached. A few extra links make loops. Each link finds its own way over the natural ground, going round steep slopes and
/// water, and is then graded: never steeper than <see cref="MaxGrade"/>, with fords where it must cross a river.
/// </summary>
internal sealed class Trails
{
    public const double MaxGrade = 0.28;
    public const double FordDepth = 0.35;

    private const double Spacing = 450;
    private const double RowHeight = 0.8660254037844386 * Spacing;
    private const double Tile = 128;
    private const double Shoulder = 9;
    private const double Shared = 240;  // how far trails agree on their levels: enough for 120 m of height
    private const double SharedGrade = 0.5; // the steepest a trail gets to meet another one
    private const int Pace = 16;        // metres between search points
    private const int Margin = 10;      // search points beyond the box around both ends

    private static readonly (int I, int J)[] Around = [(1, 0), (0, 1), (-1, 1), (-1, 0), (0, -1), (1, -1)];

    private static readonly (int X, int Z)[] Compass = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)];

    private readonly Landforms _land;
    private readonly ulong _lattice;
    private readonly BoundedCache<(int I, int J), StripPoint> _stops;
    private readonly BoundedCache<(int I, int J, int D), Strip[]> _links;
    private readonly BoundedCache<(int, int), Strip[]> _tiles;

    public Trails(ulong seed, Landforms land)
    {
        _land = land;
        _lattice = Hash.Channel(seed, 30);
        _stops = new(512, key => PlaceStop(key.I, key.J));
        _links = new(256, key => FindWay(_stops.Get((key.I, key.J)), _stops.Get((key.I + Around[key.D].I, key.J + Around[key.D].J))));
        _tiles = new(1024, key => Build(key.Item1, key.Item2));
    }

    public int CachedItems => _stops.Count + _links.Count + _tiles.Count;

    /// <summary>Natural ground with the trails laid into it.</summary>
    public Column Lay(Column ground, double x, double z)
    {
        var strips = _tiles.Get(((int)Math.Floor(x / Tile), (int)Math.Floor(z / Tile)));
        if (strips.Length == 0) return ground;
        var field = StripField.Of(strips, x, z, Shoulder);
        if (field.Edge >= Shoulder) return ground;
        // Hand-made ground is only painted, never moved.
        var laid = (1 - Step(0, Shoulder, field.Edge)) * _land.Movable(x, z);
        var height = Lerp(ground.Height, field.Level, laid);
        // Water deeper than a ford is never filled up, only narrowed where it is shallow.
        if (ground.IsWet) height = Lerp(height, Math.Min(height, Math.Max(ground.Height, ground.Water - FordDepth)), Step(0, 0.6, ground.Water - ground.Height));
        var outside = 1 - laid;
        return ground with
        {
            Height = height,
            Carve = ground.Carve * Step(0.5, 1, outside),
            Mouths = ground.Mouths * Step(0.5, 1, outside),
            Trail = 1 - Step(0, 1.6, field.Edge),
        };
    }

    public (double X, double Z) Stop(int i, int j) => _stops.Get((i, j)) is var stop ? (stop.X, stop.Z) : default;

    /// <summary>The stop whose lattice cell holds a place.</summary>
    public (int I, int J) StopNear(double x, double z)
    {
        var j = (int)Math.Round(z / RowHeight);
        return ((int)Math.Round(x / Spacing - j * 0.5), j);
    }

    /// <summary>The origin is always a stop. Elsewhere the flattest dry place of six tries.</summary>
    private StripPoint PlaceStop(int i, int j)
    {
        if (i == 0 && j == 0) return new(0, 0, _land.At(0, 0).Height, 0);
        var h = Hash.At(_lattice, i, j);
        (double X, double Z) best = default;
        var least = double.MaxValue;
        for (uint k = 0; k < 6; k++)
        {
            var x = (i + 0.5 * j + 0.5 * (Hash.Unit(h, 2 * k) - 0.5)) * Spacing;
            var z = (j + 0.5 * (Hash.Unit(h, 2 * k + 1) - 0.5)) * RowHeight;
            var here = _land.At(x, z);
            var uneven = Math.Abs(_land.At(x + 6, z).Height - here.Height) + Math.Abs(_land.At(x, z + 6).Height - here.Height)
                         + (here.IsWet ? 100 : 0);
            if (uneven < least) (best, least) = ((x, z), uneven);
        }
        return new(best.X, best.Z, StopLevel(best.X, best.Z), 0);
    }

    /// <summary>
    /// The height a trail can reach from everywhere around without being steeper than allowed. A stop on a crest is cut down
    /// to it; filling the land up to the crest instead would dam the rivers below.
    /// </summary>
    private double StopLevel(double x, double z)
    {
        var level = Walked(_land.At(x, z));
        for (var ring = 1; ring <= 10; ring++)
            for (var d = 0; d < 8; d++)
            {
                var (dx, dz) = Compass[d];
                var way = ring * 12 * Length(dx, dz);
                level = Math.Min(level, Walked(_land.At(x + ring * 12 * dx, z + ring * 12 * dz)) + MaxGrade * way);
            }
        return level;
    }

    /// <summary>The height one walks at: the ground, or the bed of a ford.</summary>
    private static double Walked(in Column ground) => ground.IsWet ? Math.Max(ground.Height, ground.Water - FordDepth) : ground.Height;

    private static int StepsFromOrigin(int i, int j) => Math.Max(Math.Max(Math.Abs(i), Math.Abs(j)), Math.Abs(i + j));

    /// <summary>The direction of the tree link from a stop towards the origin; -1 at the origin.</summary>
    private int Homeward(int i, int j)
    {
        var steps = StepsFromOrigin(i, j);
        if (steps == 0) return -1;
        var first = (int)(Hash.At(_lattice, i, j) % 6);
        for (var k = 0; ; k++)
        {
            var d = (first + k) % 6;
            if (StepsFromOrigin(i + Around[d].I, j + Around[d].J) < steps) return d;
        }
    }

    private bool IsLinked(int i, int j, int d)
    {
        int ni = i + Around[d].I, nj = j + Around[d].J;
        return Homeward(i, j) == d || Homeward(ni, nj) == d + 3 || Hash.Unit(Hash.At(_lattice + 1, i, j, d)) < 0.12;
    }

    private Strip[] Build(int tileX, int tileZ)
    {
        double minX = tileX * Tile, minZ = tileZ * Tile, maxX = minX + Tile, maxZ = minZ + Tile;
        const double reach = Shoulder + Shared + (Margin + 1) * Pace;
        var strips = new List<Strip>();
        var (ci, cj) = StopNear((minX + maxX) / 2, (minZ + maxZ) / 2);
        for (var i = ci - 3; i <= ci + 3; i++)
            for (var j = cj - 2; j <= cj + 2; j++)
                for (var d = 0; d < 3; d++) // the other three directions belong to the neighbours
                {
                    if (!IsLinked(i, j, d)) continue;
                    var (a, b) = (Stop(i, j), Stop(i + Around[d].I, j + Around[d].J));
                    var box = new Strip(new(a.X, a.Z, 0, 0), new(b.X, b.Z, 0, 0), 0);
                    if (box.Touches(minX, minZ, maxX, maxZ, reach))
                        strips.AddRange(_links.Get((i, j, d)).Where(s => s.Touches(minX, minZ, maxX, maxZ, Shoulder + Shared)));
                }
        // Each trail was graded alone. Where two run together or cross, both take the lowest level that every trail point around
        // allows, which depends on the place only: so they agree, and neither has a step where the other one leaves.
        StripPoint Agree(StripPoint p)
        {
            var level = p.Level;
            foreach (var s in strips)
            {
                double dx = s.A.X - p.X, dz = s.A.Z - p.Z;
                if (dx * dx + dz * dz < Shared * Shared) level = Math.Min(level, s.A.Level + SharedGrade * Length(dx, dz));
            }
            return p with { Level = level };
        }
        return strips.Where(s => s.Touches(minX, minZ, maxX, maxZ, Shoulder)).Select(s => new Strip(Agree(s.A), Agree(s.B), 0)).ToArray();
    }

    private Strip[] FindWay(StripPoint a, StripPoint b)
    {
        var line = Subdivide(Smooth(Search((a.X, a.Z), (b.X, b.Z))));
        var ground = line.Select(p => _land.At(p.X, p.Z)).ToArray();
        var levels = Grade(line, ground, a.Level, b.Level);
        var strips = new Strip[line.Count - 1];
        StripPoint Point(int i) => new(line[i].X, line[i].Z, levels[i], 1.3);
        for (var i = 0; i < strips.Length; i++) strips[i] = new Strip(Point(i), Point(i + 1), 0);
        return strips;
    }

    /// <summary>Cheapest way over a grid that is fixed to the world. Costs are whole numbers and ties go to the lower index.</summary>
    private List<(double X, double Z)> Search((double X, double Z) a, (double X, double Z) b)
    {
        int Grid(double v) => (int)Math.Round(v / Pace);
        int minX = Math.Min(Grid(a.X), Grid(b.X)) - Margin, minZ = Math.Min(Grid(a.Z), Grid(b.Z)) - Margin;
        int width = Math.Max(Grid(a.X), Grid(b.X)) + Margin - minX + 1, depth = Math.Max(Grid(a.Z), Grid(b.Z)) + Margin - minZ + 1;
        int Index((double X, double Z) p) => (Grid(p.Z) - minZ) * width + Grid(p.X) - minX;
        int start = Index(a), goal = Index(b);

        var ground = new Column?[width * depth];
        Column Ground(int i) => ground[i] ??= _land.At((minX + i % width) * Pace, (minZ + i / width) * Pace);
        // Without this, flat land would give dead straight trails.
        double Wander(int i) => 1.2 + 1.2 * Noise.At(_lattice, (minX + i % width) / 5.3, (minZ + i / width) / 5.3).V;
        var cost = new long[ground.Length];
        Array.Fill(cost, long.MaxValue);
        var from = new int[ground.Length];
        var open = new PriorityQueue<int, (long, int)>();
        cost[start] = 0;
        open.Enqueue(start, (0, start));
        while (open.TryDequeue(out var here, out var priority) && here != goal)
        {
            if (priority.Item1 > cost[here]) continue;
            int x = here % width, z = here / width;
            for (var dz = -1; dz <= 1; dz++)
                for (var dx = -1; dx <= 1; dx++)
                {
                    if ((dx == 0 && dz == 0) || x + dx < 0 || x + dx >= width || z + dz < 0 || z + dz >= depth) continue;
                    var next = here + dz * width + dx;
                    var length = Pace * (dx != 0 && dz != 0 ? 1.4142135623730951 : 1);
                    var steep = (Ground(next).Height - Ground(here).Height) / length / 0.13;
                    var effort = length * (1 + steep * steep + Wander(next) + (Ground(next).IsWet ? 9 : 0) + 6 * Ground(next).Carve / 20);
                    var total = cost[here] + (long)(effort * 16);
                    if (total >= cost[next]) continue;
                    cost[next] = total;
                    from[next] = here;
                    open.Enqueue(next, (total, next));
                }
        }

        var way = new List<(double X, double Z)> { b };
        for (var i = from[goal]; i != start; i = from[i]) way.Add(((minX + i % width) * Pace, (minZ + i / width) * Pace));
        way.Add(a);
        way.Reverse();
        return way;
    }

    /// <summary>Rounds the corners of the search grid; the ends stay.</summary>
    private static List<(double X, double Z)> Smooth(List<(double X, double Z)> line)
    {
        for (var round = 0; round < 4; round++)
        {
            var next = new List<(double X, double Z)>(line);
            for (var i = 1; i < line.Count - 1; i++)
                next[i] = ((line[i - 1].X + 2 * line[i].X + line[i + 1].X) / 4, (line[i - 1].Z + 2 * line[i].Z + line[i + 1].Z) / 4);
            line = next;
        }
        return line;
    }

    private static List<(double X, double Z)> Subdivide(List<(double X, double Z)> line)
    {
        var fine = new List<(double X, double Z)> { line[0] };
        for (var i = 1; i < line.Count; i++)
            for (var k = 1; k <= 4; k++)
                fine.Add((Lerp(line[i - 1].X, line[i].X, k / 4.0), Lerp(line[i - 1].Z, line[i].Z, k / 4.0)));
        return fine;
    }

    /// <summary>
    /// Levels along the line: the ground, or the ford bed under water, cut down until no part is too steep, then filled near
    /// the ends where it would miss the level of its stop.
    /// </summary>
    private static double[] Grade(List<(double X, double Z)> line, Column[] ground, double first, double last)
    {
        var n = line.Count;
        var way = new double[n]; // distance walked
        for (var i = 1; i < n; i++) way[i] = way[i - 1] + Length(line[i].X - line[i - 1].X, line[i].Z - line[i - 1].Z);
        var levels = ground.Select(g => Walked(g)).ToArray();
        (levels[0], levels[n - 1]) = (first, last);
        for (var i = 1; i < n; i++) levels[i] = Math.Min(levels[i], levels[i - 1] + MaxGrade * (way[i] - way[i - 1]));
        for (var i = n - 2; i >= 0; i--) levels[i] = Math.Min(levels[i], levels[i + 1] + MaxGrade * (way[i + 1] - way[i]));
        for (var i = 0; i < n; i++)
            levels[i] = Math.Max(levels[i], Math.Max(first - MaxGrade * way[i], last - MaxGrade * (way[n - 1] - way[i])));
        return levels;
    }
}
