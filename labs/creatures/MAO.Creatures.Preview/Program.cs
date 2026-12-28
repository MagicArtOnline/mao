using MAO.Creatures;

// Writes the four preview pictures. Usage: dotnet run -c Release -- OUT_DIR [seed]
if (args.Length < 1) { Console.WriteLine("usage: OUT_DIR [seed]"); return 2; }
Directory.CreateDirectory(args[0]);
var seed = args.Length > 1 ? long.Parse(args[1]) : 2;

var paper = Ink.Hex(0xFFFFFF);
var text = Ink.Hex(0x191919);
var faint = Ink.Hex(0x666666);
var grid = Ink.Hex(0xE4E4E4);
Ink[] colour = [Ink.Hex(0xF47230), Ink.Hex(0x257DE0)]; // one per species, the same in every picture
Ink[] dark = [Ink.Hex(0x9A3C0A), Ink.Hex(0x0E3D7E)];

Suitability();
PopulationOverDays();
Tracks();
ColdSpotMaps();
return 0;

(FakeWorld Land, CreatureWorld World) WholeMap()
{
    var land = new FakeWorld(seed);
    var world = new CreatureWorld(seed, land);
    for (var x = 0; x < land.RegionsPerSide; x++) for (var z = 0; z < land.RegionsPerSide; z++) world.Touch(new RegionId(x, z));
    return (land, world);
}

void RunDays(CreatureWorld world, double days) { for (var i = 0; i < (int)Math.Round(days * Lab.StepsPerDay); i++) world.RunStep(); }

int Count(CreatureWorld world, Species s) => world.Creatures.Keys.Count(id => id.Species == s.Kind);

// One dot per individual, in rows around the home of its group.
void DrawHomes(Picture p, CreatureWorld world, Species s, double left, double top, double perPixel, double radius)
{
    foreach (var region in world.Regions.Values)
        for (var g = 0; g < Lab.HomesPerRegion; g++)
        {
            var home = region.Homes[(int)s.Kind][g];
            var n = world.Creatures.Values.Count(c => c.Id.Species == s.Kind && c.Home == region.Id && c.Group == g);
            for (var i = 0; i < n; i++)
                p.RimmedDot(left + home.X / perPixel + (i % 3 - Math.Min(n - 1, 2) / 2.0) * (2 * radius + 2), top + home.Z / perPixel + i / 3 * (2 * radius + 2), radius, colour[(int)s.Kind], paper);
        }
}

void Suitability()
{
    var (land, world) = WholeMap();
    const int side = 640, gap = 40, top = 90;
    var p = new Picture(3 * gap + 2 * side, top + side + 90, paper);
    foreach (var s in Species.All)
    {
        var left = gap + (int)s.Kind * (side + gap);
        var scale = land.RegionSize * land.RegionsPerSide / side;
        for (var y = 0; y < side; y++)
            for (var x = 0; x < side; x++)
            {
                var fit = s.Suitability(land.Sample(x * scale, y * scale, s.DayActive ? 0.5 : 0));
                p.Set(left + x, top + y, Ink.Mix(Ink.Hex(0xF4F4F4), Ink.Mix(paper, colour[(int)s.Kind], 0.75), fit));
            }
        for (var i = 1; i < land.RegionsPerSide; i++)
        {
            var at = i * land.RegionSize / scale;
            for (var j = 0; j < side; j++) { p.Set((int)(left + at), top + j, paper); p.Set(left + j, (int)(top + at), paper); }
        }
        foreach (var r in world.Regions.Values)
            foreach (var h in r.Homes[(int)s.Kind]) if (r.Capacity[(int)s.Kind] > 0) p.Dot(left + h.X / scale, top + h.Z / scale, 3, dark[(int)s.Kind]);
        p.Text(left, 24, $"{s.Kind}: how well the land suits it", text);
        p.Text(left, 54, s.DayActive ? "at noon. dots: homes. squares: regions, 96 m" : "at midnight. dots: homes. squares: regions, 96 m", faint, 2);
        for (var x = 0; x < 200; x++) p.Box(left + x, top + side + 24, left + x + 1, top + side + 38, Ink.Mix(Ink.Hex(0xF4F4F4), Ink.Mix(paper, colour[(int)s.Kind], 0.75), x / 199.0));
        p.Text(left, top + side + 48, "0", faint, 2);
        p.Text(left + 192, top + side + 48, "1", faint, 2);
    }
    p.Save(Path.Combine(args[0], "1-suitability.png"));
}

void PopulationOverDays()
{
    const int days = 160, lossDay = 60, left = 90, top = 100, wide = 1100, high = 420;
    var (_, world) = WholeMap();
    var counts = new List<int[]>();
    var most = 0;
    for (var day = 0; day <= days; day++)
    {
        if (day == lossDay)
        {
            // Two of three Swellhops are lost to hunting: a player visits every herd.
            var player = 0;
            foreach (var home in world.Regions.Values.ToList())
            {
                world.Arrive(new PlayerView(player, new Vec3((home.Id.X + 0.5) * 96, 0, (home.Id.Z + 0.5) * 96), 0));
                foreach (var c in world.Placed.Where(c => c.Home == home.Id && c.Id.Species == SpeciesKind.Swellhop && c.Id.Index % 3 != 0).ToList()) world.Kill(c.Id);
            }
            world.RemovePlayer(player);
        }
        counts.Add([.. Species.All.Select(s => Count(world, s))]);
        most = Math.Max(most, counts[^1].Max());
        RunDays(world, 1);
        world.TakeEvents();
    }
    var capacity = Species.All.Select(s => world.Regions.Values.Sum(r => r.Capacity[(int)s.Kind])).ToArray();
    var ceiling = (Math.Max(most, capacity.Max()) / 50 + 1) * 50;
    double X(double day) => left + day / days * wide;
    double Y(double n) => top + high - n / ceiling * high;

    var p = new Picture(left + wide + 190, top + high + 70, paper);
    p.Text(left, 24, "Creatures alive on 64 regions, by world day", text);
    p.Text(left, 54, $"dashed: what the land can feed. day {lossDay}: two of three Swellhops are hunted", faint, 2);
    for (var n = 0; n <= ceiling; n += 50) { p.Line(left, Y(n), left + wide, Y(n), 1, grid); p.Text(left - 40, Y(n) - 5, $"{n,3}", faint, 2); }
    for (var day = 0; day <= days; day += 20) p.Text(X(day) - 8, top + high + 14, $"{day}", faint, 2);
    p.Text(left + wide / 2 - 16, top + high + 40, "day", faint, 2);
    foreach (var s in Species.All)
    {
        var k = (int)s.Kind;
        for (var x = left; x < left + wide; x += 14) p.Line(x, Y(capacity[k]), x + 6, Y(capacity[k]), 1, faint);
        for (var day = 1; day <= days; day++) p.Line(X(day - 1), Y(counts[day - 1][k]), X(day), Y(counts[day][k]), 2, colour[k]);
        p.RimmedDot(X(days), Y(counts[days][k]), 4, colour[k], paper);
        p.Text(X(days) + 14, Y(counts[days][k]) - 5, $"{s.Kind} {counts[days][k]}", text, 2);
    }
    p.Save(Path.Combine(args[0], "2-population.png"));
}

void Tracks()
{
    const int side = 860, left = 40, top = 90;
    const double shown = 240; // metres
    var land = new FakeWorld(seed);
    var world = new CreatureWorld(seed, land);
    RunDays(world, 0.3);
    // Stand where both species live close together; at midday walk up to one creature and back.
    var both = Enumerable.Range(0, 64).Select(i => new RegionId(i % 8, i / 8)).Where(r => r.X is > 1 and < 6 && r.Z is > 1 and < 6)
        .MaxBy(r => { world.Touch(r); return world.Regions[r].Capacity.Min(); });
    var centre = new Vec3((both.X + 0.5) * 96, 0, (both.Z + 0.5) * 96);
    var player = new PlayerView(1, centre, Noise: 0.2);
    world.Arrive(player);
    var followed = Species.All.SelectMany(s => world.Placed.Where(c => c.Id.Species == s.Kind && c.Position.X > centre.X - 80 && c.Position.X < centre.X + 80 && c.Position.Z > centre.Z - 80 && c.Position.Z < centre.Z + 80)
        .OrderBy(c => c.Group).ThenBy(c => c.Id).DistinctBy(c => (c.Home, c.Group)).Take(3)).ToList();
    var tracks = followed.ToDictionary(c => c.Id, _ => new List<Vec3>());
    var hops = new List<Vec3>();
    var walked = new List<Vec3>();
    var visit = world.Step + (int)(0.2 * Lab.StepsPerDay);
    for (var i = 0; i < Lab.StepsPerDay; i++)
    {
        if (world.Step > visit && world.Step < visit + 400)
        {
            var to = followed[0].Position - player.Position;
            var distance = Math.Sqrt(to.X * to.X + to.Z * to.Z);
            if (distance > 0.5) player = player with { Position = player.Position + to * (0.2 / distance), Noise = 0.7 };
            if (i % 10 == 0) walked.Add(player.Position);
        }
        else player = player with { Noise = 0.1 };
        world.SetPlayer(player);
        world.RunStep();
        foreach (var e in world.TakeEvents()) if (e.Kind == EventKind.Act && tracks.ContainsKey(e.Who)) hops.Add(e.Where);
        if (i % 10 == 0) foreach (var c in followed) if (c.Placed) tracks[c.Id].Add(c.Position);
    }

    var p = new Picture(left * 2 + side, top + side + 80, paper);
    double Px(double v, double middle, double start) => start + (v - middle + shown / 2) / shown * side;
    for (var y = 0; y < side; y++)
        for (var x = 0; x < side; x++)
        {
            double wx = centre.X + (x / (double)side - 0.5) * shown, wz = centre.Z + (y / (double)side - 0.5) * shown;
            var light = 0.93 + 0.5 * (land.Height(wx + 1, wz + 1) - land.Height(wx, wz));
            var contour = Math.Floor(land.Height(wx, wz) / 2) != Math.Floor(land.Height(wx + 0.3, wz + 0.3) / 2);
            p.Set(left + x, top + y, Ink.Mix(Ink.Hex(0xB8B8B8), Ink.Hex(0xF6F6F6), light - (contour ? 0.25 : 0)));
        }
    for (var i = 1; i < walked.Count; i++)
        if (i % 4 < 2) p.Line(Px(walked[i - 1].X, centre.X, left), Px(walked[i - 1].Z, centre.Z, top), Px(walked[i].X, centre.X, left), Px(walked[i].Z, centre.Z, top), 2, text);
    foreach (var c in followed)
    {
        var t = tracks[c.Id];
        for (var i = 1; i < t.Count; i++) p.Line(Px(t[i - 1].X, centre.X, left), Px(t[i - 1].Z, centre.Z, top), Px(t[i].X, centre.X, left), Px(t[i].Z, centre.Z, top), 2, colour[(int)c.Id.Species]);
    }
    foreach (var h in hops) p.Ring(Px(h.X, centre.X, left), Px(h.Z, centre.Z, top), 7, 2, dark[0]);
    for (var i = 0; i < followed.Count; i++)
    {
        var end = tracks[followed[i].Id][^1];
        double x = Px(end.X, centre.X, left), y = Px(end.Z, centre.Z, top);
        p.RimmedDot(x, y, 5, colour[(int)followed[i].Id.Species], paper);
        p.Box(x + 9, y - 9, x + 23, y + 9, paper);
        p.Text(x + 12, y - 6, $"{(char)('A' + i)}", text);
    }
    // Cut off what left the map.
    p.Box(0, 0, p.Width, top, paper); p.Box(0, top + side, p.Width, p.Height, paper);
    p.Box(0, 0, left, p.Height, paper); p.Box(left + side, 0, p.Width, p.Height, paper);
    p.Text(left, 24, "One world day of six individuals", text);
    p.Text(left, 54, $"{shown:F0} m across, contours every 2 m, letters mark where each one ends", faint, 2);
    var keyY = top + side + 30;
    p.Line(left, keyY, left + 30, keyY, 3, colour[0]); p.Text(left + 40, keyY - 5, "Swellhop", text, 2);
    p.Line(left + 160, keyY, left + 190, keyY, 3, colour[1]); p.Text(left + 200, keyY - 5, "Dimlure", text, 2);
    p.Ring(left + 330, keyY, 7, 2, dark[0]); p.Text(left + 346, keyY - 5, "hopped away", text, 2);
    p.Line(left + 490, keyY, left + 500, keyY, 2, text); p.Line(left + 508, keyY, left + 518, keyY, 2, text); p.Text(left + 528, keyY - 5, "player walks up to A", text, 2);
    p.Save(Path.Combine(args[0], "3-tracks.png"));
}

void ColdSpotMaps()
{
    const int side = 420, gap = 30, top = 100;
    var (land, world) = WholeMap();
    RunDays(world, 20);
    var middle = 3.5 * land.RegionSize;
    var spot = new ColdSpot(middle, middle, 260, 21, 41, Drain: 24, ManaGain: 0.7);
    world.StartColdSpot(spot);
    var p = new Picture(4 * gap + 3 * side, 2 * (top + side) + 40, paper);
    var scale = land.RegionSize * land.RegionsPerSide / side;
    var moments = new[] { ("day 20: before", 0.0), ("day 39: cold spot", 19.0), ("day 100: long after", 61.0) };
    for (var m = 0; m < moments.Length; m++)
    {
        RunDays(world, moments[m].Item2);
        foreach (var s in Species.All)
        {
            var left = gap + m * (side + gap);
            var up = top + (int)s.Kind * (top + side - 20);
            for (var y = 0; y < side; y++)
                for (var x = 0; x < side; x++)
                {
                    var day = Math.Floor(world.Days) + (s.DayActive ? 0.5 : 0);
                    var here = land.Sample(x * scale, y * scale, day);
                    var strength = m == 1 ? spot.Strength(x * scale, y * scale, day) : 0;
                    here = here with { Warmth = here.Warmth - spot.Drain * strength, Mana = Math.Min(1, here.Mana + spot.ManaGain * strength) };
                    p.Set(left + x, up + y, Ink.Mix(Ink.Hex(0xEDEDED), Ink.Mix(paper, colour[(int)s.Kind], 0.35), s.Suitability(here)));
                }
            if (m == 1) p.Ring(left + spot.X / scale, up + spot.Z / scale, spot.Radius / scale, 2, text);
            DrawHomes(p, world, s, left, up, scale, 3);
            p.Text(left, up - 24, $"{s.Kind}: {Count(world, s)}, {Inside(s)} in the circle", faint, 2);
            if (s.DayActive) p.Text(left, 24, moments[m].Item1, text);
        }
        Console.WriteLine($"{moments[m].Item1}: in the circle {Inside(Species.Swellhop)} swellhops, {Inside(Species.Dimlure)} dimlures");
    }
    p.Save(Path.Combine(args[0], "4-cold-spot.png"));

    int Inside(Species s) => world.Creatures.Values.Count(c =>
    {
        if (c.Id.Species != s.Kind) return false;
        var h = world.Regions[c.Home].Homes[(int)s.Kind][c.Group];
        return (h.X - spot.X) * (h.X - spot.X) + (h.Z - spot.Z) * (h.Z - spot.Z) < spot.Radius * spot.Radius;
    });
}
