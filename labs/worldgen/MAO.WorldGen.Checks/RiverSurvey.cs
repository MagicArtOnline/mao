using MAO.WorldGen;

/// <summary>Follows all water in a square of land and counts what must never happen, over as many worlds as asked.</summary>
internal sealed class RiverSurvey
{
    public int Pieces, Rivers, Lakes;
    /// <summary>Pieces whose end is higher than their start.</summary>
    public int Uphill;
    /// <summary>Pieces that end neither in another piece nor in standing water.</summary>
    public int SuddenEnds;
    /// <summary>Pieces that two neighbouring tiles do not both know, or know differently.</summary>
    public int BorderDifferences;
    /// <summary>Places in the middle of a river where the finished ground has no water.</summary>
    public int DryBeds;
    /// <summary>Places where the water surface stands above the ground a few metres past the bank.</summary>
    public int Perched;
    /// <summary>Places where the finished water surface stands more than 2 cm higher than a few metres upstream.</summary>
    public int Rises;
    public int Samples;
    /// <summary>The largest rise of the finished water surface between two samples going downstream, in metres.</summary>
    public double LargestRise;

    /// <summary>Where each fault is (world position), for a closer look.</summary>
    public List<string> Faults { get; } = [];

    private const double Tile = 128;

    public static RiverSurvey Of(World world, double centreX, double centreZ, int tilesAround)
    {
        var survey = new RiverSurvey();
        int cx = (int)Math.Floor(centreX / Tile), cz = (int)Math.Floor(centreZ / Tile);
        var tiles = new Dictionary<(int, int), HashSet<Strip>>();
        for (var i = -tilesAround; i <= tilesAround; i++)
            for (var j = -tilesAround; j <= tilesAround; j++)
                tiles[(cx + i, cz + j)] = [.. world.Rivers.StripsNear((cx + i + 0.5) * Tile, (cz + j + 0.5) * Tile)];

        foreach (var ((i, j), strips) in tiles)
            foreach (var (ni, nj) in new[] { (i + 1, j), (i, j + 1), (i + 1, j + 1), (i + 1, j - 1) })
                if (tiles.TryGetValue((ni, nj), out var others))
                    survey.BorderDifferences += Missing(strips, others, ni, nj) + Missing(others, strips, i, j);

        var all = tiles.Values.SelectMany(s => s).ToHashSet();
        var standing = all.Where(s => s.A == s.B).ToList();
        var starts = all.Where(s => s.A != s.B).Select(s => s.A).ToHashSet();
        double minX = (cx - tilesAround) * Tile, minZ = (cz - tilesAround) * Tile, side = (2 * tilesAround + 1) * Tile;
        foreach (var piece in all.Where(s => s.A != s.B))
        {
            survey.Pieces++;
            if (piece.B.Level > piece.A.Level)
            {
                survey.Uphill++;
                survey.Fault(FormattableString.Invariant($"uphill by {piece.B.Level - piece.A.Level}"), world, piece.B.X, piece.B.Z);
            }
            var inside = piece.B.X > minX && piece.B.X < minX + side && piece.B.Z > minZ && piece.B.Z < minZ + side;
            if (inside && !starts.Contains(piece.B) && !standing.Any(s => Noise.Length(s.A.X - piece.B.X, s.A.Z - piece.B.Z) <= s.A.Half))
            {
                survey.SuddenEnds++;
                survey.Fault("sudden end", world, piece.B.X, piece.B.Z);
            }
            survey.Walk(world, piece);
        }
        survey.Lakes = standing.Count(s => s.Depth > 4);
        var ends = all.Where(s => s.A != s.B).Select(s => s.B).ToHashSet();
        survey.Rivers = starts.Count(p => !ends.Contains(p));
        return survey;
    }

    private static int Missing(HashSet<Strip> strips, HashSet<Strip> others, int tileX, int tileZ) => strips.Count(s =>
        !others.Contains(s) && s.Touches(tileX * Tile, tileZ * Tile, (tileX + 1) * Tile, (tileZ + 1) * Tile, MAO.WorldGen.Rivers.Reach));

    /// <summary>Checks the finished ground under one piece at a few places, going downstream.</summary>
    private void Walk(World world, Strip piece)
    {
        var before = double.PositiveInfinity;
        double dx = piece.B.X - piece.A.X, dz = piece.B.Z - piece.A.Z, length = Noise.Length(dx, dz);
        for (var k = 0; k < 3; k++)
        {
            double t = k / 3.0, x = piece.A.X + dx * t, z = piece.A.Z + dz * t;
            var (wx, wz) = world.RegionMap.Unbend(x, z);
            if (world.Spec.Sites.Any(s => Noise.Length(wx - s.X, wz - s.Z) < s.Radius + s.Blend)) continue;
            Samples++;
            var column = world.ColumnAt(wx, wz);
            if (!column.IsWet)
            {
                DryBeds++;
                Fault($"dry bed, trail {column.Trail:0.00}, water {column.Water - column.Height:0.00}", world, x, z);
                continue;
            }
            LargestRise = Math.Max(LargestRise, column.Water - before);
            if (column.Water - before > 0.02)
            {
                Rises++;
                Fault($"rise {column.Water - before:0.00}, levels {piece.A.Level:0.0} to {piece.B.Level:0.0}", world, x, z);
            }
            before = column.Water;
            var side = (Noise.Lerp(piece.A.Half, piece.B.Half, t) + 6) / length;
            foreach (var turn in new[] { -side, side })
            {
                var (bx, bz) = world.RegionMap.Unbend(x - dz * turn, z + dx * turn);
                var bank = world.ColumnAt(bx, bz);
                if (bank.IsWet || bank.Height >= column.Water - 0.05) continue;
                Perched++;
                Fault($"low bank, trail {bank.Trail:0.00}, {bank.Height - column.Water:0.00}", world, x - dz * turn, z + dx * turn);
            }
        }
    }

    private void Fault(string what, World world, double x, double z)
    {
        var (wx, wz) = world.RegionMap.Unbend(x, z);
        Faults.Add(FormattableString.Invariant($"seed {world.Spec.Seed} at {wx:0},{wz:0}: {what}"));
    }

    public void Add(RiverSurvey other)
    {
        Pieces += other.Pieces;
        Rivers += other.Rivers;
        Lakes += other.Lakes;
        Uphill += other.Uphill;
        SuddenEnds += other.SuddenEnds;
        BorderDifferences += other.BorderDifferences;
        DryBeds += other.DryBeds;
        Perched += other.Perched;
        Rises += other.Rises;
        Samples += other.Samples;
        LargestRise = Math.Max(LargestRise, other.LargestRise);
        Faults.AddRange(other.Faults);
    }

    public override string ToString() => FormattableString.Invariant(
        $"{Pieces} pieces, {Rivers} sources, {Lakes} lakes; uphill {Uphill}, sudden ends {SuddenEnds}, border differences {BorderDifferences}, dry beds {DryBeds}, low banks {Perched} and surface rises {Rises} of {Samples} samples, largest rise {LargestRise:0.00} m");
}
