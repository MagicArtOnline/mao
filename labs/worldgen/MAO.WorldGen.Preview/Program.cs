using System.Globalization;
using System.Numerics;
using MAO.WorldGen;

// Writes preview pictures of generated worlds.
//   dotnet run --project labs/worldgen/MAO.WorldGen.Preview -c Release -- <folder> maps <seed>...      maps and a cut, 4 km
//   dotnet run --project labs/worldgen/MAO.WorldGen.Preview -c Release -- <folder> views <seed>...     pictures from the ground
//   dotnet run --project labs/worldgen/MAO.WorldGen.Preview -c Release -- <folder> seeds <first> <last>  candidates, best first
//   dotnet run --project labs/worldgen/MAO.WorldGen.Preview -c Release -- <folder> view <seed> <x> <z> <eye height> <look x> <look z>
CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
if (args.Length < 3)
{
    Console.WriteLine("usage: <folder> maps|views <seed>... | <folder> seeds <first> <last> | <folder> view <seed> <x> <z> <eye height> <look x> <look z>");
    return 2;
}
var folder = Directory.CreateDirectory(args[0]).FullName;
if (args[1] == "view")
{
    var n = args[3..].Select(double.Parse).ToArray();
    View(Make(ulong.Parse(args[2])), $"seed{args[2]}-view-{n[0]:0}-{n[1]:0}", (n[0], n[1]), n[2], (n[3], n[4]));
    return 0;
}
if (args[1] == "seeds")
{
    Save(Candidates.Sheet(ulong.Parse(args[2]), ulong.Parse(args[3]), Make), $"seeds-{args[2]}-{args[3]}");
    return 0;
}
foreach (var seed in args[2..].Select(ulong.Parse))
{
    var world = Make(seed);
    if (args[1] == "maps") DrawMaps(world, $"seed{seed}");
    else DrawViews(world, $"seed{seed}");
}
return 0;

static World Make(ulong seed) => new(new WorldSpec(seed, WorldSpec.EarthHalfSize, Station.Site));

void DrawMaps(World world, string name)
{
    var (relief, regions, rivers) = Maps.Draw(world, Maps.Survey(world, 4096, 1024), 4096);
    Save(relief, name + "-relief");
    Save(regions, name + "-regions");
    Save(rivers, name + "-rivers");
    var (x, z) = MostCaves(world);
    var middle = world.Height(x, z);
    Save(Maps.Section(world, x - 160, z, 320, middle + 55, middle - 95, 1280), name + "-section");
}

void DrawViews(World world, string name)
{
    View(world, name + "-station", (-6, 34), 3, (60, -160));
    foreach (var (region, x, z) in world.OpeningLands())
    {
        // Stand between the start and the land's centre, on a trail stop, and look at the centre.
        var from = world.TrailStopNear(x * 0.55, z * 0.55);
        View(world, $"{name}-to-{region}", from, 3, (x, z));
        var inside = world.TrailStopNear(x, z);
        View(world, $"{name}-in-{region}", inside, 4, (2 * inside.X - x + 90, 2 * inside.Z - z + 40));
    }
}

void View(World world, string name, (double X, double Z) eye, double height, (double X, double Z) look)
{
    var y = world.Ground(eye.X, eye.Z) + height;
    var scene = new Scene(world, eye.X, y, eye.Z, 3000);
    var flat = Vector2.Normalize(new((float)(look.X - eye.X), (float)(look.Z - eye.Z)));
    Save(scene.Render(new(flat.X, -0.06f, flat.Y), 1280, 720), name);
    Console.WriteLine($"  {scene.Triangles:N0} ground triangles to 3 km");
}

void Save(Picture picture, string name)
{
    var path = Path.Combine(folder, name + ".png");
    picture.Save(path);
    Console.WriteLine(path);
}

// The spot within 2 km with the most empty space underground, on a coarse grid.
static (double X, double Z) MostCaves(World world) =>
    Enumerable.Range(0, 61 * 61).AsParallel().AsOrdered().Select(i =>
    {
        double x = (i % 61 - 30) * 60, z = (i / 61 - 30) * 60, height = world.Height(x, z);
        return (X: x, Z: z, Open: Enumerable.Range(1, 200).Count(k => world.Density(x + k % 40 * 6 - 120, height - 3 - k / 40 * 9, z) <= 0));
    }).MaxBy(spot => spot.Open) is var best ? (best.X, best.Z) : default;
