using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using MAO.Terrain;
using MAO.WorldGen;
using TerrainCell = MAO.Terrain.Cell;
using Cell = MAO.WorldGen.Cell;

// Dependency-free executable checks; exits non-zero when one fails.
//   dotnet run --project labs/worldgen/MAO.WorldGen.Checks -c Release               the checks
//   dotnet run --project labs/worldgen/MAO.WorldGen.Checks -c Release -- --rivers N the river survey over N seeds, near and far
//   dotnet run --project labs/worldgen/MAO.WorldGen.Checks -c Release -- --walk N   what can be reached on foot, over N seeds
//   dotnet run --project labs/worldgen/MAO.WorldGen.Checks -c Release -- --cost     processor time per chunk on this machine
CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
// Each group of checks runs on a thread of its own and writes here; the groups are printed in their written order.
var output = new ThreadLocal<List<string>>(() => []);
void Say(string line) => output.Value!.Add(line);
void Check(bool ok, string label) => Say($"{(ok ? "PASS" : "FAIL")} {label}");

const double far = WorldSpec.EarthHalfSize - 5000; // 5 km inside the edge of an Earth-sized world
(double X, double Z)[] centres = [(0, 0), (1_000_000, -1_000_000), (far, far), (-far, 12_345_678)];

if (args is ["--rivers", var count])
{
    var total = new RiverSurvey();
    for (ulong seed = 1; seed <= ulong.Parse(count); seed++)
        foreach (var (x, z) in new[] { centres[0], centres[2] })
        {
            var one = RiverSurvey.Of(Make(seed), x, z, 14);
            total.Add(one);
            foreach (var fault in one.Faults) Console.WriteLine(fault);
        }
    Console.WriteLine($"ALL {total}");
    return 0;
}
if (args is ["--walk", var worlds])
{
    var good = 0;
    for (ulong seed = 1; seed <= ulong.Parse(worlds); seed++)
    {
        var (reached, stops, land) = Reach(Make(seed));
        if (reached == stops) good++;
        else Console.WriteLine($"seed {seed}: {reached} of {stops} trail stops reached, {land:P0} of the land");
    }
    Console.WriteLine($"every trail stop within 1 km of the start is reached on foot in {good} of {worlds} worlds");
    return 0;
}
if (args is ["--cost"])
{
    Cost();
    return 0;
}

// Equal on Linux and Windows CI and on any machine. A different value means the land changed: raise GeneratorVersion.
(ulong Seed, string Hash)[] golden = [(1, "5505E93895034D0D"), (2, "24BE66FA44532096"), (20261228, "2C29FC600D3D7103")];
List<Action> groups =
[
    .. golden.Select<(ulong Seed, string Hash), Action>(g => () => Golden(g.Seed, g.Hash)), AnyOrder,
    .. centres.Select<(double X, double Z), Action>(c => () => Surface(c.X, c.Z)), Layout,
    Changes, Water, () => Places(centres[0].X, centres[0].Z), () => Places(centres[2].X, centres[2].Z), HandMade,
    .. Enumerable.Range(1, 4).Select<int, Action>(seed => () => OnFoot((ulong)seed)), Limits,
];
var lines = RunAll(groups);
lines.ForEach(Console.WriteLine);
int passed = lines.Count(l => l.StartsWith("PASS")), failed = lines.Count(l => l.StartsWith("FAIL"));
Console.WriteLine($"RESULT {passed}/{passed + failed} checks passed");
return failed == 0 ? 0 : 1;

// As many groups at a time as there are processors. A group that throws counts as one failed check.
List<string> RunAll(List<Action> all)
{
    var said = new List<string>[all.Count];
    var next = -1;
    var threads = Enumerable.Range(0, Math.Min(Environment.ProcessorCount, all.Count)).Select(_ => new Thread(() =>
    {
        CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
        for (int i; (i = Interlocked.Increment(ref next)) < all.Count;)
        {
            output.Value = said[i] = [];
            try
            {
                all[i]();
            }
            catch (Exception e)
            {
                Check(false, $"group {i} threw {e}");
            }
        }
    })).ToList();
    threads.ForEach(t => t.Start());
    threads.ForEach(t => t.Join());
    return said.SelectMany(s => s).ToList();
}

static World Make(ulong seed) => new(new WorldSpec(seed, WorldSpec.EarthHalfSize, Station.Site));

// The chunk of a level that holds the ground at a place.
static ChunkId ChunkAt(World world, double x, double z, int level)
{
    double size = ChunkId.Cells << level;
    return new((int)Math.Floor(x / size), (int)Math.Floor(world.Height(x, z) / size), (int)Math.Floor(z / size), level);
}

static byte[] Bytes(ChunkMesh mesh)
{
    using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
    hash.AppendData(MemoryMarshal.AsBytes<float>(mesh.Positions));
    hash.AppendData(MemoryMarshal.AsBytes<float>(mesh.Normals));
    hash.AppendData(mesh.Materials);
    hash.AppendData(MemoryMarshal.AsBytes<int>(mesh.Indices));
    hash.AppendData(MemoryMarshal.AsBytes<float>(mesh.WaterPositions));
    hash.AppendData(MemoryMarshal.AsBytes<int>(mesh.WaterIndices));
    return hash.GetHashAndReset();
}

// One number for a world: meshes of all levels, scattered things, landmarks and place queries around all four centres.
string Fingerprint(World world)
{
    using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
    foreach (var (cx, cz) in centres)
    {
        for (var i = 0; i < 6; i++)
        {
            double x = cx + i * 331 - 700, z = cz + i * 197 - 400;
            hash.AppendData(Bytes(world.Mesh(new ChunkRequest(ChunkAt(world, x, z, i), i % 2 == 0 ? 0 : ChunkLayout.Bit(1, 0, 0)), Edits.None, default)));
            Text(world.At(x, z));
        }
        var tile = ChunkAt(world, cx + 300, cz, 0);
        foreach (var thing in world.Scatter(tile.X, tile.Z)) Text(thing);
        foreach (var mark in world.Landmarks(cx - 600, cz - 600, cx + 600, cz + 600)) Text(mark);
    }
    return Convert.ToHexString(hash.GetHashAndReset())[..16];

    // Records print every number with all its digits.
    void Text<T>(T value) => hash.AppendData(System.Text.Encoding.UTF8.GetBytes($"{value}"));
}

void Golden(ulong seed, string expected)
{
    var actual = Fingerprint(Make(seed));
    Check(actual == expected, $"golden fingerprint of seed {seed} ({actual})");
}

void AnyOrder()
{
    ChunkRequest[] requests = [.. ChunkLayout.Around(400, 60, -300, 500).Where((_, i) => i % 5 == 0)];
    var forward = Make(7);
    var hashes = requests.Select(r => Bytes(forward.Mesh(r, Edits.None, default))).ToArray();
    var backward = Make(7);
    var reversed = requests.Reverse().Select(r => Bytes(backward.Mesh(r, Edits.None, default))).Reverse().ToArray();
    Check(hashes.Zip(reversed).All(p => p.First.SequenceEqual(p.Second)), $"{requests.Length} chunks are equal when made in the opposite order by a new world");
    var shared = Make(7);
    var parallel = new byte[requests.Length][];
    Parallel.For(0, requests.Length, new ParallelOptions { MaxDegreeOfParallelism = 8 }, i => parallel[i] = Bytes(shared.Mesh(requests[i], Edits.None, default)));
    Check(hashes.Zip(parallel).All(p => p.First.SequenceEqual(p.Second)), "the same chunks are equal when made by eight threads at once");
    Check(Make(8).Height(500, 500) != forward.Height(500, 500), "another seed gives other land");
}

void Surface(double x, double z)
{
    var world = Make(3);
    // The viewer stands near a chunk corner, so detail levels meet at faces, edges and corners.
    var (open, triangles) = Seams.OpenEdges(world, x + 517, world.Height(x + 517, z + 260) + 2, z + 260, 100, Edits.None);
    Check(open == 0 && triangles > 50_000, $"no crack in {triangles} triangles of all six detail levels around {x:0},{z:0} ({open} open edges)");
    Check(Enumerable.Range(0, 4).Sum(level => Seams.UnequalBorders(world, ChunkAt(world, x + 900, z - 500, level))) == 0,
        $"neighbours share position, normal and materials on their border around {x:0},{z:0}");
}

void Layout()
{
    var requests = ChunkLayout.Around(-77, 30, 1234, 1500);
    double volume = requests.Sum(r => Math.Pow(r.Id.Size, 3));
    var size = Math.Pow(ChunkId.Cells << ChunkId.MaxLevel, 3);
    Check(requests.Distinct().Count() == requests.Count && volume % size == 0 && requests.Count(r => r.Id.Level == 0) > 50, $"{requests.Count} chunks fill the space around a viewer exactly once");

    var smooth = Make(4);
    var steps = 0;
    for (var i = 0; i < 20_000; i++)
        if (Math.Abs(smooth.Height(i * 0.25, 77) - smooth.Height(i * 0.25 + 0.01, 77)) > 0.25) steps++;
    Check(steps == 0, "the ground has no jump along 5 km");
    var weights = Enumerable.Range(0, 2000).Select(i => smooth.At(i * 41.0 - 40_000, i * 29.0).Regions).ToList();
    Check(weights.All(w => Math.Abs(w.Hills + w.Swamp + w.Ridge + w.Glass - 1) < 1e-9 && Math.Min(Math.Min(w.Hills, w.Swamp), Math.Min(w.Ridge, w.Glass)) > -1e-9)
        && weights.Select(w => w.Strongest).Distinct().Count() == 4, "region weights add up to 1 and all four regions appear");
}

void Changes()
{
    var world = Make(5);
    // A shaft and a side passage through the corner where eight chunks meet, then a raised step beside it.
    var corner = ChunkAt(world, 430, -270, 0);
    var top = new Cell(corner.X * 32, (int)Math.Floor(world.Height(corner.X * 32 + 0.5, corner.Z * 32 + 0.5)), corner.Z * 32);
    var edits = Edits.None;
    for (var d = 0; d < 9; d++) edits = edits.With(world, top with { Y = top.Y - d }, false);
    for (var d = 1; d < 6; d++) edits = edits.With(world, new Cell(top.X - d, top.Y - 8, top.Z), false);
    edits = edits.With(world, new Cell(top.X + 3, top.Y + 1, top.Z), true);
    var cells = edits.All.Select(e => e.Key).ToList();
    Check(cells.Count >= 14 && !edits.IsSolid(world, top with { Y = top.Y - 5 }) && edits.IsSolid(world, new Cell(top.X + 3, top.Y + 1, top.Z)), "dug cells are empty and filled cells are solid");

    foreach (var level in new[] { 0, 1, 3 })
    {
        var touched = cells.SelectMany(c => Edits.Touched(c, level)).ToHashSet();
        var middle = Edits.Touched(cells[0], level).First();
        int changed = 0, stray = 0;
        for (var n = 0; n < 125; n++)
        {
            var request = new ChunkRequest(new(middle.X + n % 5 - 2, middle.Y + n / 5 % 5 - 2, middle.Z + n / 25 - 2, level), 0);
            if (Bytes(world.Mesh(request, Edits.None, default)).SequenceEqual(Bytes(world.Mesh(request, edits, default)))) continue;
            changed++;
            if (!touched.Contains(request.Id)) stray++;
        }
        Check(stray == 0 && (changed > 0 || level == 3), $"digging changes {changed} of 125 chunks at level {level}, all of them predicted");
    }
    var inside = Edits.Touched(new Cell(corner.X * 32 + 16, corner.Y * 32 + 16, corner.Z * 32 + 16), 0).ToList();
    Check(inside.Count == 1 && inside[0] == corner, "a cell in the middle of a chunk touches only that chunk");
    var (open, _) = Seams.OpenEdges(world, top.X, top.Y, top.Z, 100, edits);
    Check(open == 0, $"no crack after digging across chunk corners ({open} open edges)");
    Check(!world.Mesh(new ChunkRequest(corner with { Y = corner.Y - 20 }, 0), Edits.None.With(world, new Cell(corner.X * 32 + 9, (corner.Y - 20) * 32 + 9, corner.Z * 32 + 9), false), default).IsEmpty, "a cell can be dug in deep solid ground");

    var restored = cells.Aggregate(edits, (e, c) => e.With(world, c, world.IsSolid(c)));
    Check(!restored.All.Any(), "putting every cell back leaves nothing to save");

    // Saved changes go through the existing terrain port and come back equal.
    var window = new WorldWindow(world, corner.X * 32 + 4, top.Y - 16, corner.Z * 32 + 4);
    var port = new DeltaTerrain(window);
    var ours = Edits.None;
    for (var y = 4; y < 14; y++)
    {
        var cell = new TerrainCell(10, y, 12);
        var solid = !port.IsSolid(cell);
        port.Edit(cell, solid);
        ours = ours.With(world, window.InWorld(cell), solid);
    }
    var loaded = new DeltaTerrain(window);
    var accepted = loaded.ImportJson(port.ExportJson()).Accepted;
    var back = loaded.Export().Edits.Aggregate(Edits.None, (e, d) => e.With(world, window.InWorld(d.Cell), d.Solid));
    Check(accepted && port.EditCount == 10 && back.All.ToHashSet().SetEquals(ours.All), "changes survive the terrain delta format with the generated land as its baseline");
}

void Water()
{
    var total = new RiverSurvey();
    var places = Enumerable.Range(1, 6).SelectMany(seed => (seed <= 2 ? centres : centres[..1]).Select(c => ((ulong)seed, c.X, c.Z)));
    foreach (var one in places.AsParallel().AsOrdered().Select(p => RiverSurvey.Of(Make(p.Item1), p.X, p.Z, 9)).ToList()) total.Add(one);
    Say($"     {total}");
    foreach (var fault in total.Faults.Take(10)) Say($"     {fault}");
    Check(total.Pieces > 1000 && total.Uphill == 0, "no piece of a river flows uphill");
    Check(total.SuddenEnds == 0, "every river runs on into another river or standing water");
    Check(total.BorderDifferences == 0, "neighbouring tiles know exactly the same water");
    Check(total.DryBeds == 0, "the finished ground has water in the middle of every river");
    // Not zero: a crater can press two waters of different level together (see the README).
    Check(total.Rises * 1000 <= total.Samples, $"the finished water surface rises downstream in at most 1 of 1000 places ({total.Rises} of {total.Samples})");
}

void Places(double cx, double cz)
{
    var world = Make(6);
    var first = ChunkAt(world, cx + 320, cz - 640, 0);
    var things = new List<(ThingKind Kind, double X, double Y, double Z)>();
    for (var n = 0; n < 144; n++)
        foreach (var t in world.Scatter(first.X + n % 12, first.Z + n / 12))
            things.Add((t.Kind, (first.X + n % 12) * 32.0 + t.X, t.Y, (first.Z + n / 12) * 32.0 + t.Z));
    var close = things.GroupBy(t => t.Kind).Sum(kind =>
    {
        var list = kind.OrderBy(t => t.X).ToList();
        var bad = 0;
        for (var i = 0; i < list.Count; i++)
            for (var j = i + 1; j < list.Count && list[j].X - list[i].X < World.Spacing(kind.Key); j++)
                if (Noise.Length(list[i].X - list[j].X, list[i].Z - list[j].Z) < World.Spacing(kind.Key) - 0.001) bad++;
        return bad;
    });
    Check(things.Count > 500 && close == 0, $"{things.Count} things keep their distance across tiles around {cx:0},{cz:0}");
    Check(things.All(t => Math.Abs(world.Ground(t.X, t.Z) - t.Y) < 0.05), "everything stands on the ground");
    var marks = world.Landmarks(cx - 5000, cz - 5000, cx + 5000, cz + 5000);
    var parts = Enumerable.Range(0, 16).SelectMany(n => world.Landmarks(cx - 5000 + n % 4 * 2500, cz - 5000 + n / 4 * 2500, cx - 2500 + n % 4 * 2500, cz - 2500 + n / 4 * 2500));
    Check(marks.Count > 200 && marks.All(a => marks.All(b => a == b || Noise.Length(a.X - b.X, a.Z - b.Z) >= World.LandmarkSpacing))
        && parts.ToHashSet().SetEquals(marks), $"{marks.Count} landmarks keep their distance and do not depend on the box asked for");
}

void HandMade()
{
    // The reserved place: exactly its own relief, dry, empty, no cave under it, and a rim that blends.
    var good = true;
    for (ulong seed = 1; seed <= 12; seed++)
    {
        var world = Make(seed);
        var site = Station.Site;
        var level = world.Height(0, 0) - site.Relief[site.Relief.Length / 2];
        for (var x = -20; x <= 20; x += 5)
            for (var z = -20; z <= 20; z += 5)
            {
                var place = world.At(x, z);
                good &= Math.Abs(place.Height - level - site.ReliefAt(x, z)) < 1e-9 && place.Water is null && world.Density(x, place.Height - 3, z) > 2.9;
            }
        good &= world.Scatter(0, 0).All(t => Noise.Length(t.X, t.Z) > site.Radius);
    }
    Check(good, "the hand-made place is exact, dry and solid in 12 worlds");
}

// The trail stops within 1 km of the start and those of the opening lands: how many are reached on foot.
static (int Reached, int Stops, double Land) Reach(World world)
{
    var stops = world.OpeningLands().Select(l => world.TrailStopNear(l.X, l.Z)).ToHashSet();
    for (var x = -1000; x <= 1000; x += 200)
        for (var z = -1000; z <= 1000; z += 200)
            if (world.TrailStopNear(x, z) is var stop && Noise.Length(stop.X, stop.Z) < 1000) stops.Add(stop);
    var (reached, land) = Walk.Reach(world, 1400, [.. stops]);
    return (reached, stops.Count, land);
}

void OnFoot(ulong seed)
{
    var world = Make(seed);
    var lands = world.OpeningLands();
    var (reached, stops, land) = Reach(world);
    Check(reached == stops && stops > 10, $"seed {seed}: all {stops} trail stops near the start and in the opening lands are reached on foot ({land:P0} of the land is)");
    Check(lands.All(l => world.At(l.X, l.Z).Regions.Strongest == l.Region), $"seed {seed}: the opening lands are where they should be");
}

void Limits()
{
    var cancelled = new CancellationToken(true);
    var stopped = false;
    try
    {
        Make(1).Mesh(new ChunkRequest(new(0, 0, 0, 0), 0), Edits.None, cancelled);
    }
    catch (OperationCanceledException)
    {
        stopped = true;
    }
    Check(stopped, "a cancelled request stops");

    var computed = 0;
    var cache = new BoundedCache<int, int>(100, key =>
    {
        Interlocked.Increment(ref computed);
        return key * 3;
    });
    var largest = 0;
    Parallel.For(0, 100_000, i =>
    {
        if (cache.Get(i / 7) != i / 7 * 3) throw new InvalidOperationException("wrong cached value");
        if (i % 97 == 0) InterlockedMax(ref largest, cache.Count);
    });
    Check(largest <= 200 + Environment.ProcessorCount * 2 && computed < 60_000, "a cache holds at most twice its capacity and still helps");

    var refused = false;
    try
    {
        _ = new World(new WorldSpec(1, 1e12));
    }
    catch (ArgumentOutOfRangeException)
    {
        refused = true;
    }
    var spec = new WorldSpec(1, 5000);
    Check(refused && spec.Contains(5000, -5000) && !spec.Contains(5001, 0), "the world size is explicit and has a limit");
}

static void InterlockedMax(ref int target, int value)
{
    int seen;
    while (value > (seen = Volatile.Read(ref target)) && Interlocked.CompareExchange(ref target, value, seen) != seen) { }
}

static void Cost()
{
    var world = Make(9);
    var requests = ChunkLayout.Around(300, 40, 300, 1500);
    foreach (var pass in new[] { "first visit", "columns and trails cached" })
    {
        var before = Process.GetCurrentProcess().TotalProcessorTime;
        var meshes = requests.Select(r => (r.Id.Level, Mesh: world.Mesh(r, Edits.None, default))).ToList();
        var spent = Process.GetCurrentProcess().TotalProcessorTime - before;
        var filled = meshes.Count(m => !m.Mesh.IsEmpty);
        Console.WriteLine($"{pass}: {spent.TotalMilliseconds / filled:0.0} ms processor time per chunk with a surface ({filled} of {requests.Count}, {meshes.Sum(m => m.Mesh.Indices.Length / 3)} triangles)");
    }
}
