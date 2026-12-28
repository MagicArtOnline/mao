using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace MAO.Terrain
{
    /// <summary>
    /// Reference implementation of the Terrain port: a baseline plus our own delta list. No meshes, no chunks, no
    /// engine. Deterministic: same baseline + same accepted edits gives the same export, byte for byte.
    /// Bounds and foundation are guarded here because engine plugins do not guard them.
    /// </summary>
    public sealed class DeltaTerrain : ITerrain
    {
        public const int MaxBoxVolume = 512;

        private readonly ITerrainBaseline _baseline;
        private readonly ITerrainRayProvider? _engineRays;
        // Present only when solidity differs from the baseline; this is what Export() writes.
        private Dictionary<Cell, bool> _edits = new Dictionary<Cell, bool>();

        /// <param name="engineRays">Optional adapter ray provider (physics). Without one, a grid walk over this model answers.</param>
        public DeltaTerrain(ITerrainBaseline baseline, ITerrainRayProvider? engineRays = null)
        {
            _baseline = baseline;
            _engineRays = engineRays;
        }

        public ITerrainBaseline Baseline => _baseline;
        public int EditCount => _edits.Count;
        /// <summary>Incremented on every accepted mutation; adapters use it to know when to re-sync.</summary>
        public long Revision { get; private set; }

        public bool Contains(Cell c) =>
            c.X >= 0 && c.Y >= 0 && c.Z >= 0 && c.X < _baseline.SizeX && c.Y < _baseline.SizeY && c.Z < _baseline.SizeZ;

        public bool IsSolid(Cell cell)
        {
            if (!Contains(cell)) return false;
            return _edits.TryGetValue(cell, out var v) ? v : _baseline.IsSolid(cell);
        }

        public EditStatus Validate(Cell cell, bool solid)
        {
            if (!Contains(cell)) return EditStatus.OutsideSite;
            if (cell.Y < _baseline.LockedLayers) return EditStatus.FoundationLocked;
            if (IsSolid(cell) == solid) return EditStatus.NoChange;
            return EditStatus.Ok;
        }

        public EditResult Edit(Cell cell, bool solid)
        {
            var status = Validate(cell, solid);
            if (status != EditStatus.Ok) return new EditResult(status);
            Set(cell, solid);
            Revision++;
            return new EditResult(EditStatus.Ok, new[] { cell });
        }

        /// <summary>Atomic: either every cell of the box is in range and editable, or nothing is touched.</summary>
        public EditResult EditBox(Cell min, Cell max, bool solid)
        {
            if (min.X > max.X || min.Y > max.Y || min.Z > max.Z) return new EditResult(EditStatus.InvalidVolume);
            if (!Contains(min) || !Contains(max)) return new EditResult(EditStatus.OutsideSite);
            long volume = (long)(max.X - min.X + 1) * (max.Y - min.Y + 1) * (max.Z - min.Z + 1);
            if (volume > MaxBoxVolume) return new EditResult(EditStatus.VolumeTooLarge);
            if (min.Y < _baseline.LockedLayers) return new EditResult(EditStatus.FoundationLocked);
            var changed = new List<Cell>();
            for (var x = min.X; x <= max.X; x++)
                for (var y = min.Y; y <= max.Y; y++)
                    for (var z = min.Z; z <= max.Z; z++)
                    {
                        var c = new Cell(x, y, z);
                        if (IsSolid(c) != solid) changed.Add(c);
                    }
            if (changed.Count == 0) return new EditResult(EditStatus.NoChange);
            foreach (var c in changed) Set(c, solid);
            Revision++;
            return new EditResult(EditStatus.Ok, changed);
        }

        private void Set(Cell cell, bool solid)
        {
            if (solid == _baseline.IsSolid(cell)) _edits.Remove(cell);
            else _edits[cell] = solid;
        }

        public RayHit? Raycast(Vec3 from, Vec3 to) =>
            _engineRays != null ? _engineRays.Raycast(from, to) : GridRay.Cast(IsSolid, from, to, _baseline.SizeX, _baseline.SizeY, _baseline.SizeZ);

        public TerrainDelta Export()
        {
            var list = new List<DeltaEdit>(_edits.Count);
            foreach (var kv in _edits) list.Add(new DeltaEdit(kv.Key, kv.Value));
            list.Sort((a, b) => a.Cell.CompareTo(b.Cell));
            return new TerrainDelta(TerrainDelta.CurrentVersion, _baseline.Id, list);
        }

        /// <summary>Canonical wire format: fixed key order, edits ascending by (x,y,z), no whitespace.</summary>
        public string ExportJson() => ToJson(Export());

        /// <summary>The chunk's edits in the same wire format as <see cref="ExportJson"/> (same header, only the edits that fall in the chunk).</summary>
        public string ExportChunkJson(ChunkKey key, int chunkSize) => ToJson(ExportChunk(key, chunkSize));

        private static string ToJson(TerrainDelta d)
        {
            var sb = new StringBuilder();
            sb.Append("{\"version\":").Append(d.Version.ToString(CultureInfo.InvariantCulture));
            sb.Append(",\"baseline\":\"");
            AppendEscaped(sb, d.Baseline);
            sb.Append('"');
            sb.Append(",\"edits\":[");
            for (var i = 0; i < d.Edits.Count; i++)
            {
                var e = d.Edits[i];
                if (i > 0) sb.Append(',');
                sb.Append('[').Append(e.Cell.X.ToString(CultureInfo.InvariantCulture)).Append(',')
                  .Append(e.Cell.Y.ToString(CultureInfo.InvariantCulture)).Append(',')
                  .Append(e.Cell.Z.ToString(CultureInfo.InvariantCulture)).Append(',')
                  .Append(e.Solid ? "true" : "false").Append(']');
            }
            return sb.Append("]}").ToString();
        }

        /// <summary>JSON string escaping: quote, backslash and every control character (below U+0020) so the text always parses back.</summary>
        private static void AppendEscaped(StringBuilder sb, string text)
        {
            foreach (var c in text)
            {
                if (c == '\\') sb.Append("\\\\");
                else if (c == '"') sb.Append("\\\"");
                else if (c < ' ') sb.Append("\\u").Append(((int)c).ToString("x4", CultureInfo.InvariantCulture));
                else sb.Append(c);
            }
        }

        public TerrainDelta ExportChunk(ChunkKey key, int chunkSize)
        {
            var list = new List<DeltaEdit>();
            foreach (var kv in _edits)
                if (ChunkKey.Of(kv.Key, chunkSize).Equals(key)) list.Add(new DeltaEdit(kv.Key, kv.Value));
            list.Sort((a, b) => a.Cell.CompareTo(b.Cell));
            return new TerrainDelta(TerrainDelta.CurrentVersion, _baseline.Id, list);
        }

        public IReadOnlyList<ChunkKey> EditedChunks(int chunkSize)
        {
            var keys = new HashSet<ChunkKey>();
            foreach (var cell in _edits.Keys) keys.Add(ChunkKey.Of(cell, chunkSize));
            var list = new List<ChunkKey>(keys);
            list.Sort();
            return list;
        }

        /// <summary>The distinct chunks that hold any of the cells, ascending. What a view refreshes after <see cref="EditResult.Changed"/> or <see cref="ImportResult.Changed"/>.</summary>
        public static IReadOnlyList<ChunkKey> ChunksOf(IEnumerable<Cell> cells, int chunkSize)
        {
            var keys = new HashSet<ChunkKey>();
            foreach (var cell in cells) keys.Add(ChunkKey.Of(cell, chunkSize));
            var list = new List<ChunkKey>(keys);
            list.Sort();
            return list;
        }

        public ImportResult Import(TerrainDelta delta)
        {
            if (delta == null || delta.Edits == null || delta.Baseline == null) return new ImportResult(ImportStatus.Malformed, "no delta");
            var raw = new List<RawEdit>(delta.Edits.Count);
            foreach (var e in delta.Edits) raw.Add(new RawEdit(true, e.Cell.X, e.Cell.Y, e.Cell.Z, e.Solid));
            return ImportCore(delta.Version, delta.Baseline, raw);
        }

        public ImportResult ImportJson(string json)
        {
            if (json == null) return new ImportResult(ImportStatus.Malformed, "no text");
            // Length first: nothing valid is longer than its edit cap allows, so a larger text is never parsed.
            if (json.Length > MaxTextLength()) return new ImportResult(ImportStatus.TooManyEdits, "text longer than any valid delta");
            if (!MiniJson.TryParse(json, out var root) || !(root is Dictionary<string, object?> obj))
                return new ImportResult(ImportStatus.Malformed, "not a JSON object");
            obj.TryGetValue("version", out var version);
            obj.TryGetValue("baseline", out var baseline);
            obj.TryGetValue("edits", out var edits);
            long? v = AsInteger(version);
            if (v == null) return new ImportResult(ImportStatus.VersionMismatch, "version missing or not an integer");
            if (!(baseline is string b)) return new ImportResult(ImportStatus.BaselineMismatch, "baseline missing or not a string");
            // Version and baseline are judged before the edit list is even looked at.
            var early = CheckHeader(v.Value, b);
            if (early != null) return early;
            if (!(edits is List<object?> list)) return new ImportResult(ImportStatus.Malformed, "edits is not an array");
            if (list.Count > MaxEdits()) return new ImportResult(ImportStatus.TooManyEdits, "more edits than editable cells");
            var raw = new List<RawEdit>(list.Count);
            foreach (var item in list)
            {
                if (item is List<object?> t && t.Count == 4 && t[3] is bool solid &&
                    AsInteger(t[0]) is long x && AsInteger(t[1]) is long y && AsInteger(t[2]) is long z)
                    raw.Add(new RawEdit(true, x, y, z, solid));
                else
                    raw.Add(new RawEdit(false, 0, 0, 0, false));
            }
            return ImportCore(v.Value, b, raw);
        }

        private long MaxEdits() => (long)_baseline.SizeX * Math.Max(0, _baseline.SizeY - _baseline.LockedLayers) * _baseline.SizeZ;

        /// <summary>Generous bound on the text of a valid delta: 96 characters per possible edit (whitespace included) plus the header.</summary>
        private long MaxTextLength()
        {
            var edits = MaxEdits();
            var text = (_baseline.Id?.Length ?? 0) * 6L + 4096 + (edits > (long.MaxValue - 4096) / 96 ? long.MaxValue / 2 : edits * 96);
            return Math.Min(text, int.MaxValue);
        }

        private static long? AsInteger(object? o)
        {
            if (o is long l) return l;
            // A reader that cannot tell 7 from 7.0 (GDScript's JSON) still sends integers; accept integral doubles.
            if (o is double d && d == Math.Floor(d) && Math.Abs(d) < 1e15) return (long)d;
            return null;
        }

        private ImportResult? CheckHeader(long version, string baseline)
        {
            if (version != TerrainDelta.CurrentVersion) return new ImportResult(ImportStatus.VersionMismatch, "unsupported version");
            if (baseline != _baseline.Id) return new ImportResult(ImportStatus.BaselineMismatch, "saved against a different baseline");
            return null;
        }

        private readonly struct RawEdit
        {
            public readonly bool WellFormed; public readonly long X, Y, Z; public readonly bool Solid;
            public RawEdit(bool wf, long x, long y, long z, bool s) { WellFormed = wf; X = x; Y = y; Z = z; Solid = s; }
        }

        /// <summary>All validation happens into a scratch dictionary; the live edits are replaced only on success.</summary>
        private ImportResult ImportCore(long version, string baseline, List<RawEdit> edits)
        {
            var early = CheckHeader(version, baseline);
            if (early != null) return early;
            if (edits.Count > MaxEdits()) return new ImportResult(ImportStatus.TooManyEdits, "more edits than editable cells");
            var scratch = new Dictionary<Cell, bool>(edits.Count);
            for (var i = 0; i < edits.Count; i++)
            {
                var e = edits[i];
                if (!e.WellFormed) return new ImportResult(ImportStatus.Malformed, $"edit {i} is not [x,y,z,bool]");
                if (e.X < 0 || e.Y < 0 || e.Z < 0 || e.X >= _baseline.SizeX || e.Y >= _baseline.SizeY || e.Z >= _baseline.SizeZ)
                    return new ImportResult(ImportStatus.OutOfBounds, $"edit {i} outside the site");
                var cell = new Cell((int)e.X, (int)e.Y, (int)e.Z);
                if (cell.Y < _baseline.LockedLayers) return new ImportResult(ImportStatus.FoundationLocked, $"edit {i} in the locked foundation");
                if (e.Solid == _baseline.IsSolid(cell)) return new ImportResult(ImportStatus.RedundantEdit, $"edit {i} equals the baseline");
                if (scratch.ContainsKey(cell)) return new ImportResult(ImportStatus.DuplicateEdit, $"edit {i} repeats a cell");
                scratch[cell] = e.Solid;
            }
            // An edit exists only where the solidity differs from the baseline, so a cell changed exactly when it is an edit
            // in one state and not in the other (when it is an edit in both, both say "not the baseline", so the same value).
            var changed = new List<Cell>();
            foreach (var c in _edits.Keys) if (!scratch.ContainsKey(c)) changed.Add(c);
            foreach (var c in scratch.Keys) if (!_edits.ContainsKey(c)) changed.Add(c);
            changed.Sort();
            _edits = scratch;
            Revision++;
            return new ImportResult(ImportStatus.Ok, "", changed);
        }
    }
}
