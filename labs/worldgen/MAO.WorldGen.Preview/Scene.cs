using System.Numerics;
using MAO.WorldGen;

/// <summary>
/// A small software renderer that draws the real chunk meshes, with every detail level a game would use, plus stand-in trees,
/// shrubs and rocks where the scatter puts them. Sun with shadows, sky light and haze; no engine and no graphics card.
/// </summary>
internal sealed class Scene
{
    private const float Near = 0.25f;
    private const int Smoothing = 2;
    private static readonly Vector3 Sun = Vector3.Normalize(new(-0.62f, 0.46f, -0.42f));
    private static readonly Vector3 SunLight = new(3.3f, 2.75f, 2.05f), SkyLight = new(0.62f, 0.76f, 0.95f), Haze = new(0.50f, 0.58f, 0.66f);

    private readonly record struct Corner(Vector3 Position, Vector3 Normal, Vector3 Colour);

    private readonly List<Corner[]> _solids = []; // three corners per triangle
    private readonly List<Corner[]> _water = [];
    private readonly Vector3 _eye;

    /// <summary>Loads everything seen from the eye. Positions are kept relative to the eye's ground point.</summary>
    public Scene(World world, double x, double y, double z, double viewDistance)
    {
        _eye = new Vector3(0, (float)y, 0);
        var meshes = ChunkLayout.Around(x, y, z, viewDistance).AsParallel()
            .Select(request => world.Mesh(request, Edits.None, CancellationToken.None)).Where(m => !m.IsEmpty).ToList();
        Triangles = meshes.Sum(m => m.Indices.Length / 3);
        foreach (var mesh in meshes)
        {
            var id = mesh.Id;
            var corner = new Vector3((float)(id.X * (double)id.Size + 0.5 - x), id.Y * id.Size + 0.5f, (float)(id.Z * (double)id.Size + 0.5 - z));
            _solids.Add(Array.ConvertAll(mesh.Indices, i =>
            {
                var colour = Vector3.Zero;
                for (var m = 0; m < 8; m++) colour += Maps.Colours[m] * (mesh.Materials[i * 8 + m] / 255f);
                return new Corner(corner + new Vector3(mesh.Positions.AsSpan(i * 3, 3)), new Vector3(mesh.Normals.AsSpan(i * 3, 3)), colour);
            }));
            _water.Add(Array.ConvertAll(mesh.WaterIndices, i => new Corner(corner + new Vector3(mesh.WaterPositions.AsSpan(i * 3, 3)), Vector3.UnitY, default)));
        }

        int tileX = (int)Math.Floor(x / World.ScatterTile), tileZ = (int)Math.Floor(z / World.ScatterTile);
        const int around = 20;
        _solids.AddRange(Enumerable.Range(0, (2 * around + 1) * (2 * around + 1)).AsParallel().Select(n =>
        {
            int dx = n % (2 * around + 1) - around, dz = n / (2 * around + 1) - around;
            var corner = new Vector3((float)((tileX + dx) * (double)World.ScatterTile - x), 0, (float)((tileZ + dz) * (double)World.ScatterTile - z));
            var near = dx * dx + dz * dz < 30;
            var shapes = new List<Corner>();
            foreach (var thing in world.Scatter(tileX + dx, tileZ + dz))
                if (near || thing.Kind == ThingKind.Tree) Shapes.Add((p, normal, c) => shapes.Add(new(p + corner, normal, c)), thing);
            return shapes.ToArray();
        }).ToList());
    }

    public int Triangles { get; }

    public Picture Render(Vector3 direction, int width, int height)
    {
        width *= Smoothing;
        height *= Smoothing;
        var forward = Vector3.Normalize(direction);
        var right = Vector3.Normalize(Vector3.Cross(forward, Vector3.UnitY));
        var up = Vector3.Cross(right, forward);
        var focal = 0.75f * width; // about 67 degrees across
        Vector3 Project(Vector3 p)
        {
            p -= _eye;
            var depth = Vector3.Dot(p, forward);
            return depth < Near ? new(0, 0, -1)
                : new(width / 2f + focal * Vector3.Dot(p, right) / depth, height / 2f - focal * Vector3.Dot(p, up) / depth, 1 / depth);
        }

        var solid = new Layer(width, height);
        solid.Draw(_solids, Project);
        var water = new Layer(width, height);
        water.Draw(_water, Project);
        var shadows = new[] { new Shadow(_solids, 110), new Shadow(_solids, 1500) };

        var picture = new Picture(width, height);
        Parallel.For(0, height, py =>
        {
            for (var px = 0; px < width; px++)
            {
                var ray = Vector3.Normalize(forward * focal + right * (px + 0.5f - width / 2f) + up * (height / 2f - py - 0.5f));
                var along = Vector3.Dot(ray, forward);
                var i = py * width + px;
                var glow = MathF.Pow(Math.Max(0, Vector3.Dot(ray, Sun)), 6);
                Vector3 Sky(Vector3 r) => Vector3.Lerp(Haze * 1.15f, new(0.20f, 0.34f, 0.56f), MathF.Sqrt(Math.Clamp(r.Y, 0, 1))) + new Vector3(0.35f, 0.25f, 0.12f) * glow;
                var colour = Sky(ray);
                var distance = float.PositiveInfinity;
                if (solid.Depth[i] > 0)
                {
                    distance = 1 / solid.Depth[i] / along;
                    var normal = Vector3.Normalize(solid.Normal[i]);
                    var at = _eye + ray * distance;
                    var sun = Math.Max(0, Vector3.Dot(normal, Sun));
                    if (sun > 0) sun *= (distance < 90 ? shadows[0] : shadows[1]).Lit(at, normal);
                    colour = solid.Colour[i] * (SunLight * sun + SkyLight * (0.55f + 0.45f * normal.Y));
                }
                if (water.Depth[i] > solid.Depth[i])
                {
                    var surface = 1 / water.Depth[i] / along;
                    var clear = MathF.Exp(-0.55f * Math.Min(distance - surface, 50));
                    var mirror = 0.04f + 0.9f * MathF.Pow(1 - Math.Clamp(-ray.Y, 0, 1), 5);
                    colour = Vector3.Lerp(Vector3.Lerp(new(0.02f, 0.04f, 0.045f), colour, clear), Sky(ray with { Y = Math.Abs(ray.Y) }), mirror);
                    distance = surface;
                }
                if (distance < float.PositiveInfinity) colour = Vector3.Lerp(Haze * 1.1f + new Vector3(0.35f, 0.25f, 0.12f) * glow, colour, MathF.Exp(-distance / 1700));
                picture[px, py] = Maps.Display(colour * 0.95f / (Vector3.One + colour * 0.35f));
            }
        });
        return picture.Shrink(Smoothing);
    }

    /// <summary>What is nearest in each pixel. Depth is 1 / distance along the view (0 = nothing).</summary>
    private sealed class Layer(int width, int height)
    {
        public readonly float[] Depth = new float[width * height];
        public readonly Vector3[] Normal = new Vector3[width * height], Colour = new Vector3[width * height];

        public void Draw(List<Corner[]> parts, Func<Vector3, Vector3> project)
        {
            var projected = parts.AsParallel().AsOrdered().Select(p => Array.ConvertAll(p, c => project(c.Position))).ToList();
            const int bands = 32;
            Parallel.For(0, bands, band =>
            {
                int top = height * band / bands, bottom = height * (band + 1) / bands;
                for (var part = 0; part < parts.Count; part++)
                    for (var t = 0; t < parts[part].Length; t += 3)
                        Fill(projected[part].AsSpan(t, 3), parts[part].AsSpan(t, 3), top, bottom);
            });
        }

        private void Fill(ReadOnlySpan<Vector3> p, ReadOnlySpan<Corner> corners, int top, int bottom)
        {
            if (p[0].Z <= 0 || p[1].Z <= 0 || p[2].Z <= 0) return;
            foreach (var (x, y, w) in Raster.Triangle(p[0], p[1], p[2], width, top, bottom))
            {
                var depth = Vector3.Dot(w, new(p[0].Z, p[1].Z, p[2].Z));
                var i = y * width + x;
                if (depth <= Depth[i]) continue;
                Depth[i] = depth;
                var share = new Vector3(w.X * p[0].Z, w.Y * p[1].Z, w.Z * p[2].Z) / depth;
                Normal[i] = corners[0].Normal * share.X + corners[1].Normal * share.Y + corners[2].Normal * share.Z;
                Colour[i] = corners[0].Colour * share.X + corners[1].Colour * share.Y + corners[2].Colour * share.Z;
            }
        }
    }

    /// <summary>A depth picture from the sun over a square of the given half width round the eye.</summary>
    private sealed class Shadow
    {
        private const int Size = 3000;
        private static readonly Vector3 Right = Vector3.Normalize(Vector3.Cross(Sun, Vector3.UnitY)), Up = Vector3.Cross(Right, Sun);
        private readonly float[] _height = new float[Size * Size];
        private readonly float _scale;

        public Shadow(List<Corner[]> parts, float half)
        {
            _scale = Size / (2 * half);
            Array.Fill(_height, float.NegativeInfinity);
            const int bands = 32;
            Parallel.For(0, bands, band =>
            {
                foreach (var part in parts)
                    for (var t = 0; t < part.Length; t += 3)
                    {
                        Vector3 a = Project(part[t].Position), b = Project(part[t + 1].Position), c = Project(part[t + 2].Position);
                        foreach (var (x, y, w) in Raster.Triangle(a, b, c, Size, Size * band / bands, Size * (band + 1) / bands))
                        {
                            ref var height = ref _height[y * Size + x];
                            height = Math.Max(height, Vector3.Dot(w, new(a.Z, b.Z, c.Z)));
                        }
                    }
            });
        }

        private Vector3 Project(Vector3 p) => new(Size / 2f + Vector3.Dot(p, Right) * _scale, Size / 2f + Vector3.Dot(p, Up) * _scale, Vector3.Dot(p, Sun));

        public float Lit(Vector3 p, Vector3 normal)
        {
            var q = Project(p + normal * (0.1f + 3 / _scale)); // clear of the ground's own coarse shadow
            var lit = 0;
            for (var n = 0; n < 9; n++)
            {
                int x = (int)q.X + n % 3 - 1, y = (int)q.Y + n / 3 - 1;
                if (x < 0 || y < 0 || x >= Size || y >= Size || _height[y * Size + x] < q.Z + 1.2f / _scale) lit++;
            }
            return lit / 9f;
        }
    }
}

internal static class Raster
{
    /// <summary>The pixels of a triangle between two rows, each with its three corner weights.</summary>
    public static IEnumerable<(int X, int Y, Vector3 Weights)> Triangle(Vector3 a, Vector3 b, Vector3 c, int width, int top, int bottom)
    {
        var area = (b.X - a.X) * (c.Y - a.Y) - (b.Y - a.Y) * (c.X - a.X);
        if (area == 0) return [];
        int y0 = Math.Max(top, (int)Math.Ceiling(Math.Min(a.Y, Math.Min(b.Y, c.Y)) - 0.5f)), y1 = Math.Min(bottom - 1, (int)Math.Floor(Math.Max(a.Y, Math.Max(b.Y, c.Y)) - 0.5f));
        int x0 = Math.Max(0, (int)Math.Ceiling(Math.Min(a.X, Math.Min(b.X, c.X)) - 0.5f)), x1 = Math.Min(width - 1, (int)Math.Floor(Math.Max(a.X, Math.Max(b.X, c.X)) - 0.5f));
        return y0 > y1 || x0 > x1 ? [] : Pixels();

        IEnumerable<(int, int, Vector3)> Pixels()
        {
            for (var y = y0; y <= y1; y++)
                for (var x = x0; x <= x1; x++)
                {
                    float px = x + 0.5f, py = y + 0.5f;
                    var wb = ((px - a.X) * (c.Y - a.Y) - (py - a.Y) * (c.X - a.X)) / area;
                    var wc = ((b.X - a.X) * (py - a.Y) - (b.Y - a.Y) * (px - a.X)) / area;
                    if (wb >= 0 && wc >= 0 && wb + wc <= 1) yield return (x, y, new Vector3(1 - wb - wc, wb, wc));
                }
        }
    }
}

/// <summary>Stand-in shapes so that scale and spacing can be judged. Not a proposal for how anything looks.</summary>
internal static class Shapes
{
    private static readonly Vector3 Bark = new(0.09f, 0.07f, 0.055f), Stone = new(0.2f, 0.2f, 0.195f), Pane = new(0.24f, 0.31f, 0.19f);

    public static void Add(Action<Vector3, Vector3, Vector3> corner, Thing thing)
    {
        var foot = new Vector3(thing.X, thing.Y, thing.Z);
        var size = (float)thing.Size;
        var turn = (float)thing.Turn;
        var shade = 0.8f + 0.4f * turn;
        switch (thing.Kind)
        {
            case ThingKind.Tree when thing.Region == Region.Swamp:
                Cone(corner, foot, 0.28f * size, 6.5f * size, Bark * 0.9f, turn);
                Cone(corner, foot + new Vector3(0, 2.6f * size, 0), 0.9f * size, 1.4f * size, new Vector3(0.075f, 0.08f, 0.045f) * shade, turn);
                break;
            case ThingKind.Tree when thing.Region == Region.Ridge:
                Cone(corner, foot, 0.2f * size, 3f * size, Bark, turn);
                for (var i = 0; i < 2; i++) Blob(corner, foot + new Vector3(0.5f + 0.5f * i, 2f + 0.8f * i, 0.3f) * size, new Vector3(1.3f, 0.6f, 0.9f) * size, new Vector3(0.09f, 0.11f, 0.05f) * shade, turn + i);
                break;
            case ThingKind.Tree:
                Cone(corner, foot, 0.3f * size, 6f * size, Bark, turn);
                for (var i = 0; i < 3; i++) Blob(corner, foot + new Vector3(0.7f * (i - 1), 4.2f + 1.3f * (i % 2), 0.6f * (1 - i)) * size, new Vector3(2f, 1.6f, 2f) * size, new Vector3(0.085f, 0.125f, 0.04f) * shade, turn + i);
                break;
            case ThingKind.Shrub:
                Blob(corner, foot + new Vector3(0, 0.25f * size, 0), new Vector3(0.7f, 0.5f, 0.6f) * size, new Vector3(0.12f, 0.13f, 0.055f) * shade, turn);
                break;
            default:
                Blob(corner, foot + new Vector3(0, 0.15f * size, 0), new Vector3(0.9f, 0.6f, 0.7f) * size, thing.Region == Region.Glass ? Pane : Stone * shade, turn);
                break;
        }
    }

    private static Vector3 Around(float turn)
    {
        var (sin, cos) = MathF.SinCos(turn * MathF.Tau);
        return new Vector3(cos, 0, sin);
    }

    private static void Cone(Action<Vector3, Vector3, Vector3> corner, Vector3 foot, float radius, float height, Vector3 colour, float turn)
    {
        for (var i = 0; i < 6; i++)
        {
            Vector3 a = Around(turn + i / 6f), b = Around(turn + (i + 1) / 6f);
            corner(foot + a * radius - Vector3.UnitY * 0.3f, a, colour);
            corner(foot + b * radius - Vector3.UnitY * 0.3f, b, colour);
            corner(foot + Vector3.UnitY * height, (a + b) / 2, colour);
        }
    }

    /// <summary>A lumpy flat-sided ball.</summary>
    private static void Blob(Action<Vector3, Vector3, Vector3> corner, Vector3 centre, Vector3 radius, Vector3 colour, float turn)
    {
        const int rings = 5, sides = 7;
        Vector3 Point(int ring, int side)
        {
            var (sin, cos) = MathF.SinCos(MathF.PI * ring / rings);
            var lump = ring is 0 or rings ? 1 : 0.86f + 0.28f * MathF.Abs(MathF.Sin(turn * 31 + ring * 2.3f + side % sides * 4.1f));
            return new Vector3(0, cos, 0) + Around(turn + (side + ring * 0.5f) / sides) * sin * lump;
        }
        for (var ring = 0; ring < rings; ring++)
            for (var side = 0; side < sides; side++)
            {
                Vector3 a = Point(ring, side), b = Point(ring, side + 1), c = Point(ring + 1, side), d = Point(ring + 1, side + 1);
                Face(a, b, c);
                Face(b, d, c);
            }
        void Face(Vector3 a, Vector3 b, Vector3 c)
        {
            var normal = Vector3.Normalize((a + b + c) / radius);
            foreach (var p in (ReadOnlySpan<Vector3>)[a, b, c]) corner(centre + p * radius, normal, colour);
        }
    }
}
