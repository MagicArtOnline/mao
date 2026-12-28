using MAO.Terrain;

/// <summary>
/// Import reports the changed set; a chunk key and a per-chunk export are pure views on the same delta list (issue 38).
/// Nothing here chooses a chunk size, a mesh or an engine: the size is always an argument.
/// </summary>
public static class ChangedSetChecks
{
    static TerrainDelta RandomDelta(Random r, ITerrainBaseline b, int edits)
    {
        var t = new DeltaTerrain(b);
        for (var i = 0; i < edits; i++)
            t.Edit(new Cell(r.Next(b.SizeX), b.LockedLayers + r.Next(b.SizeY - b.LockedLayers), r.Next(b.SizeZ)), r.Next(2) == 0);
        return t.Export();
    }

    static string Join(IEnumerable<DeltaEdit> edits) => string.Join(";", edits.Select(e => $"{e.Cell.X},{e.Cell.Y},{e.Cell.Z},{e.Solid}"));

    public static void Run(Action<bool, string> check)
    {
        var baseline = new FieldLabBaseline();
        var r = new Random(4242);

        // Import A then B: Changed is exactly the cells whose solidity differs, found by brute force over the whole site.
        int pairs = 300, wrong = 0, notXor = 0, notAscending = 0, mirrorWrong = 0, bumped = 0;
        for (var n = 0; n < pairs; n++)
        {
            var a = RandomDelta(r, baseline, r.Next(0, 60));
            var b = RandomDelta(r, baseline, r.Next(0, 60));
            var t = new DeltaTerrain(baseline);
            t.Import(a);
            var before = new bool[baseline.SizeX, baseline.SizeY, baseline.SizeZ];
            for (var x = 0; x < baseline.SizeX; x++) for (var y = 0; y < baseline.SizeY; y++) for (var z = 0; z < baseline.SizeZ; z++) before[x, y, z] = t.IsSolid(new Cell(x, y, z));
            var rev = t.Revision;
            var res = t.Import(b);
            if (!res.Accepted || t.Revision != rev + 1) bumped++;
            var brute = new List<Cell>();
            for (var x = 0; x < baseline.SizeX; x++) for (var y = 0; y < baseline.SizeY; y++) for (var z = 0; z < baseline.SizeZ; z++)
                if (before[x, y, z] != t.IsSolid(new Cell(x, y, z))) brute.Add(new Cell(x, y, z));
            if (!res.Changed.SequenceEqual(brute)) wrong++;
            var xor = new HashSet<Cell>(a.Edits.Select(e => e.Cell));
            xor.SymmetricExceptWith(b.Edits.Select(e => e.Cell));
            if (!new HashSet<Cell>(res.Changed).SetEquals(xor)) notXor++;
            for (var i = 1; i < res.Changed.Count; i++) if (res.Changed[i - 1].CompareTo(res.Changed[i]) >= 0) notAscending++;
            // An adapter that applies exactly Changed ends in the imported state.
            var mirror = new DeltaTerrain(baseline);
            mirror.Import(a);
            var view = new Dictionary<Cell, bool>();
            foreach (var c in res.Changed) view[c] = t.IsSolid(c);
            foreach (var kv in view) if (kv.Value == before[kv.Key.X, kv.Key.Y, kv.Key.Z]) mirrorWrong++;
        }
        check(wrong == 0, $"Import A then B reports exactly the cells whose solidity differs (brute force over the site, {pairs} random pairs)");
        check(notXor == 0, "the changed set equals the cells in A xor B");
        check(notAscending == 0, "the changed set is strictly ascending (x,y,z)");
        check(mirrorWrong == 0 && bumped == 0, "every reported cell really flipped, and an accepted import bumps the revision once");

        var same = new DeltaTerrain(baseline);
        same.Edit(new Cell(7, 2, 8), false);
        var again = same.ImportJson(same.ExportJson());
        check(again.Accepted && again.Changed.Count == 0, "importing the state already held changes no cell");
        var fresh = new DeltaTerrain(baseline);
        var viaJson = fresh.ImportJson(same.ExportJson());
        check(viaJson.Changed.Count == 1 && viaJson.Changed[0].Equals(new Cell(7, 2, 8)), "ImportJson reports the changed set too");
        var refused = same.ImportJson("{\"version\":1,\"baseline\":\"field-lab-v1\",\"edits\":[[0,0,0,false]]}");
        check(!refused.Accepted && refused.Changed.Count == 0 && same.EditCount == 1, "a refused import reports no changed cell and leaves the state alone");

        // ChunkKey: floor division, long arithmetic, no overflow.
        check(ChunkKey.Of(new Cell(0, 0, 0), 8).Equals(new ChunkKey(0, 0, 0)) && ChunkKey.Of(new Cell(7, 7, 7), 8).Equals(new ChunkKey(0, 0, 0)) && ChunkKey.Of(new Cell(8, 8, 8), 8).Equals(new ChunkKey(1, 1, 1)),
            "ChunkKey: cells 0..7 are chunk 0, cell 8 starts chunk 1");
        check(ChunkKey.Of(new Cell(-1, -8, -9), 8).Equals(new ChunkKey(-1, -1, -2)), "ChunkKey: negative cells floor (-1 and -8 are chunk -1, -9 is chunk -2)");
        check(ChunkKey.Of(new Cell(int.MinValue, int.MaxValue, -1), int.MaxValue).Equals(new ChunkKey(-2, 1, -1)) && ChunkKey.Of(new Cell(int.MinValue, 0, 0), 1).X == int.MinValue,
            "ChunkKey: int.MinValue and a chunk size of int.MaxValue do not overflow");
        var threw = 0;
        foreach (var bad in new[] { 0, -1, int.MinValue }) { try { ChunkKey.Of(new Cell(1, 1, 1), bad); } catch (ArgumentOutOfRangeException) { threw++; } }
        check(threw == 3, "ChunkKey: a chunk size of zero or less is refused");
        var viaBrute = true;
        foreach (var size in new[] { 1, 3, 5, 8, 16, 100 })
            for (var x = -20; x <= 20; x++)
            {
                var k = ChunkKey.Of(new Cell(x, 0, 0), size).X;
                if (k != (long)Math.Floor(x / (double)size)) viaBrute = false;
            }
        check(viaBrute, "ChunkKey agrees with Math.Floor(x / size) for sizes 1,3,5,8,16,100 over -20..20");

        // Per-chunk exports concatenate to the canonical export, for several sizes.
        int concatWrong = 0, orderWrong = 0, emptyChunk = 0, headerWrong = 0;
        for (var n = 0; n < 60; n++)
        {
            var t = new DeltaTerrain(baseline);
            t.Import(RandomDelta(r, baseline, r.Next(0, 120)));
            var canonical = t.Export();
            foreach (var size in new[] { 1, 3, 8, 16, 1000 })
            {
                var keys = t.EditedChunks(size);
                for (var i = 1; i < keys.Count; i++) if (keys[i - 1].CompareTo(keys[i]) >= 0) orderWrong++;
                var all = new List<DeltaEdit>();
                foreach (var k in keys)
                {
                    var part = t.ExportChunk(k, size);
                    if (part.Edits.Count == 0) emptyChunk++;
                    if (part.Version != canonical.Version || part.Baseline != canonical.Baseline) headerWrong++;
                    if (part.Edits.Any(e => !ChunkKey.Of(e.Cell, size).Equals(k))) concatWrong++;
                    all.AddRange(part.Edits);
                }
                all.Sort((p, q) => p.Cell.CompareTo(q.Cell));
                if (Join(all) != Join(canonical.Edits)) concatWrong++;
            }
        }
        check(concatWrong == 0, "per-chunk exports, merged, equal the canonical export (sizes 1,3,8,16,1000; every edit in the chunk it is keyed to)");
        check(orderWrong == 0 && emptyChunk == 0 && headerWrong == 0, "EditedChunks is ascending, lists no empty chunk, and a chunk export keeps the version and baseline");
        var none = new DeltaTerrain(baseline);
        check(none.EditedChunks(8).Count == 0 && none.ExportChunk(new ChunkKey(0, 0, 0), 8).Edits.Count == 0, "an unedited terrain has no edited chunk and an empty chunk export");

        // The chunks a view must refresh after a change.
        var dig = new DeltaTerrain(baseline);
        var changed = dig.EditBox(new Cell(6, 2, 6), new Cell(9, 2, 9), false).Changed;
        var chunks = DeltaTerrain.ChunksOf(changed, 8);
        check(chunks.Count == 4 && chunks[0].Equals(new ChunkKey(0, 0, 0)) && chunks[3].Equals(new ChunkKey(1, 0, 1)), "ChunksOf: a box across the 8-cell seam touches four chunks, ascending");
        check(DeltaTerrain.ChunksOf(new Cell[0], 8).Count == 0, "ChunksOf: no cell, no chunk");
        var imp = new DeltaTerrain(baseline).Import(dig.Export());
        check(DeltaTerrain.ChunksOf(imp.Changed, 8).SequenceEqual(chunks), "ChunksOf the import's changed set equals ChunksOf the edit's changed set");
    }

    /// <summary>Optional timing (not asserted): import of a large synthetic delta. `dotnet run ... -- --bench`.</summary>
    public static void Bench()
    {
        var site = new Synthetic("bench", 1000, 8, 1000, 1);
        var edits = new List<DeltaEdit>();
        for (var x = 0; x < 1000; x++) for (var z = 0; z < 1000 && edits.Count < 1_000_000; z++) edits.Add(new DeltaEdit(new Cell(x, 1, z), true));
        var a = new TerrainDelta(1, "bench", edits);
        var t = new DeltaTerrain(site);
        var sw = System.Diagnostics.Stopwatch.StartNew();
        var res = t.Import(a);
        var first = sw.ElapsedMilliseconds;
        sw.Restart();
        var res2 = t.Import(new TerrainDelta(1, "bench", edits.Take(500_000).ToList()));
        Console.WriteLine($"BENCH import of {edits.Count} edits into empty: {first} ms (changed {res.Changed.Count}); then 500000 of them: {sw.ElapsedMilliseconds} ms (changed {res2.Changed.Count})");
    }

    sealed class Synthetic : ITerrainBaseline
    {
        public string Id { get; } public int SizeX { get; } public int SizeY { get; } public int SizeZ { get; } public int LockedLayers { get; }
        public Synthetic(string id, int x, int y, int z, int locked) { Id = id; SizeX = x; SizeY = y; SizeZ = z; LockedLayers = locked; }
        public bool IsSolid(Cell c) => false;
    }
}
