using System.Text.Json;
using System.Text.Json.Nodes;

namespace MAO.CharacterLab.Model;

/// <summary>
/// The two written forms of a record: readable JSON (mao.lab.character/2) and a short text code for sharing (MAOC2.).
/// Both name their version and hold only what differs from the average person. Anything unknown or out of range is refused with
/// a reason; nothing is guessed. The first version (RecordV1) is still read, never written.
/// </summary>
public static class RecordFormat
{
    public const string Name = "mao.lab.character/2";
    public const string CodePrefix = "MAOC", CodeStart = "MAOC2.";
    public const int MaxText = 20_000;

    public static string ToJson(CharacterRecord record)
    {
        var values = new JsonObject();
        for (int i = 0; i < Schema.Fields.Count; i++) if (record.Get(i) != Schema.Fields[i].Default) values[Schema.Fields[i].Key] = record.Get(i);
        var marks = new JsonArray();
        foreach (Mark m in record.Marks)
            marks.Add(new JsonArray((int)m.Kind, m.Design, m.Place, m.Along, m.Around, m.Size, m.Turn, m.Ink, m.Fade));
        var drawing = new JsonArray();
        foreach (PenLine line in record.Drawing)
        {
            var row = new JsonArray { line.Width };
            foreach ((int x, int y) in line.Points) { row.Add(x); row.Add(y); }
            drawing.Add(row);
        }
        return new JsonObject { ["format"] = Name, ["values"] = values, ["marks"] = marks, ["drawing"] = drawing }.ToJsonString();
    }

    public static CharacterRecord FromJson(string text)
    {
        if (text.Length > MaxText) throw new RecordException("the text is too long to be a character");
        JsonNode? node;
        try { node = JsonNode.Parse(text); }
        catch (JsonException) { throw new RecordException("this is not valid JSON"); }
        if (node is not JsonObject root) throw new RecordException("a character must be a JSON object");
        string format = root["format"] is JsonValue f && f.TryGetValue(out string? s) ? s : "";
        bool old = format == RecordV1.Name;
        if (format != Name && !old) throw new RecordException(format == "" ? "the format name is missing" : $"unknown format '{format}'; this build reads '{Name}'");
        try
        {
            foreach ((string key, _) in root)
                if (key is not ("format" or "values" or "marks" or "drawing")) throw new RecordException($"unknown part '{key}'");
            var record = new CharacterRecord();
            JsonObject values = root["values"] as JsonObject ?? throw new RecordException("the values are missing");
            if (old && RecordV1.Entries.FirstOrDefault(e => !values.ContainsKey(e.Key)).Key is { } missing) throw new RecordException($"value '{missing}' is missing");
            foreach ((string key, JsonNode? given) in values)
            {
                int entry = old ? Enumerable.Range(0, RecordV1.Entries.Count).FirstOrDefault(i => RecordV1.Entries[i].Key == key, -1) : Schema.Has(key) ? Schema.Index(key) : -1;
                if (entry < 0) throw new RecordException($"unknown value '{key}'");
                int value = Whole(given, key);
                if (old) RecordV1.Put(record, entry, value);
                else record.Set(entry, value);
            }
            foreach (JsonNode? row in root["marks"] as JsonArray ?? throw new RecordException("the marks are missing"))
            {
                int[] v = Row(row, "a mark");
                if (v.Length != 9) throw new RecordException("a mark must have 9 numbers");
                record.AddMark(new Mark((MarkKind)v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]));
            }
            var lines = new List<PenLine>();
            foreach (JsonNode? row in root["drawing"] as JsonArray ?? throw new RecordException("the drawing is missing"))
            {
                int[] v = Row(row, "a pen line");
                if (v.Length < 3 || v.Length % 2 == 0) throw new RecordException("a pen line must be a width and pairs of numbers");
                lines.Add(new PenLine(v[0], [.. Enumerable.Range(0, v.Length / 2).Select(i => (v[1 + 2 * i], v[2 + 2 * i]))]));
            }
            record.SetDrawing(lines);
            return record;
        }
        catch (ArgumentException) { throw new RecordException("a name appears twice"); }
    }

    private static int Whole(JsonNode? node, string what) =>
        node is JsonValue v && v.GetValueKind() == JsonValueKind.Number && v.TryGetValue(out int i) ? i : throw new RecordException($"'{what}' must be a whole number");

    private static int[] Row(JsonNode? node, string what) =>
        node is JsonArray row ? [.. row.Select(n => Whole(n, what))] : throw new RecordException($"{what} must be a list of numbers");

    public static string ToCode(CharacterRecord record)
    {
        var bytes = new List<byte>();
        WriteValues(record, bytes);
        bytes.Add((byte)record.Marks.Count);
        foreach (Mark m in record.Marks)
            bytes.AddRange([(byte)m.Kind, (byte)m.Design, (byte)m.Place, (byte)m.Along, (byte)m.Around, (byte)m.Size, (byte)m.Turn, (byte)m.Ink, (byte)m.Fade]);
        bytes.Add((byte)record.Drawing.Count);
        foreach (PenLine line in record.Drawing)
        {
            bytes.AddRange([(byte)line.Width, (byte)line.Points.Length]);
            foreach ((int x, int y) in line.Points) { bytes.Add((byte)x); bytes.Add((byte)y); }
        }
        ushort sum = Checksum(bytes);
        bytes.AddRange([(byte)(sum >> 8), (byte)sum]);
        return CodeStart + Convert.ToBase64String([.. bytes]).TrimEnd('=').Replace('+', '-').Replace('/', '_');
    }

    public static CharacterRecord FromCode(string text)
    {
        text = text.Trim();
        if (text.Length > MaxText) throw new RecordException("the text is too long to be a character code");
        bool old = text.StartsWith(RecordV1.CodeStart, StringComparison.Ordinal);
        if (!old && !text.StartsWith(CodeStart, StringComparison.Ordinal))
        {
            int dot = text.IndexOf('.');
            throw new RecordException(text.StartsWith(CodePrefix, StringComparison.Ordinal) && dot is > 0 and < 12
                ? $"unknown code version '{text[..dot]}'; this build reads '{RecordV1.CodeStart[..^1]}' and '{CodeStart[..^1]}'"
                : "this is not a character code");
        }
        byte[] bytes;
        string body = text[CodeStart.Length..].Replace('-', '+').Replace('_', '/');
        try { bytes = Convert.FromBase64String(body.PadRight((body.Length + 3) / 4 * 4, '=')); }
        catch (FormatException) { throw new RecordException("the code has characters that do not belong in it"); }
        if (bytes.Length < 2 || Checksum(bytes[..^2]) != (bytes[^2] << 8 | bytes[^1])) throw new RecordException("the code is damaged or incomplete");
        int at = 0, end = bytes.Length - 2;
        int Next() => at < end ? bytes[at++] : throw new RecordException("the code ends too early");
        var record = new CharacterRecord();
        if (old) for (int i = 0; i < RecordV1.Entries.Count; i++) RecordV1.Put(record, i, Next());
        else ReadValues(record, Next);
        int marks = Next();
        for (int i = 0; i < marks; i++) record.AddMark(new Mark((MarkKind)Next(), Next(), Next(), Next(), Next(), Next(), Next(), Next(), Next()));
        int lineCount = Next();
        var lines = new List<PenLine>();
        for (int i = 0; i < lineCount; i++)
        {
            int width = Next();
            var points = new (int, int)[Next()];
            for (int p = 0; p < points.Length; p++) points[p] = (Next(), Next());
            lines.Add(new PenLine(width, points));
        }
        record.SetDrawing(lines);
        return at == end ? record : throw new RecordException("the code has extra data at its end");
    }

    // Values that differ from the default, in the order of their numbers, as runs of neighbours. One byte holds how many numbers
    // are passed over (high half, 0 to 14) and how many values follow (low half, 1 to 15). High half 15 passes over 15 more
    // than the byte after it says. A zero byte ends the list.
    private static readonly int[] ByNumber = [.. Enumerable.Range(0, Schema.Fields.Count).OrderBy(i => Schema.Fields[i].Id)];
    private static readonly Dictionary<int, int> OfNumber = ByNumber.ToDictionary(i => Schema.Fields[i].Id);

    private static void WriteValues(CharacterRecord record, List<byte> bytes)
    {
        int next = 1; // the number after the last one written
        int[] changed = [.. ByNumber.Where(i => record.Get(i) != Schema.Fields[i].Default)];
        for (int at = 0; at < changed.Length;)
        {
            int first = Schema.Fields[changed[at]].Id, count = 1;
            while (at + count < changed.Length && count < 15 && Schema.Fields[changed[at + count]].Id == first + count) count++;
            int gap = first - next;
            for (; gap > 270; gap -= 270) bytes.AddRange([0xF0, 255]);
            if (gap < 15) bytes.Add((byte)(gap << 4 | count));
            else bytes.AddRange([(byte)(0xF0 | count), (byte)(gap - 15)]);
            for (int k = 0; k < count; k++) bytes.Add((byte)record.Get(changed[at + k]));
            next = first + count;
            at += count;
        }
        bytes.Add(0);
    }

    private static void ReadValues(CharacterRecord record, Func<int> next)
    {
        int number = 1;
        for (int step = next(); step != 0; step = next())
        {
            number += step >> 4;
            if (step >> 4 == 15) number += next();
            for (int k = 0; k < (step & 15); k++, number++)
            {
                if (!OfNumber.TryGetValue(number, out int field)) throw new RecordException($"the code holds an entry this build does not know ({number}); it may come from a newer one");
                record.Set(field, next());
            }
        }
    }

    /// <summary>CRC-16/CCITT: finds typing and copying mistakes. It is no protection against a changed code.</summary>
    private static ushort Checksum(IReadOnlyList<byte> bytes)
    {
        ushort crc = 0xFFFF;
        foreach (byte b in bytes)
        {
            crc ^= (ushort)(b << 8);
            for (int i = 0; i < 8; i++) crc = (ushort)((crc & 0x8000) != 0 ? crc << 1 ^ 0x1021 : crc << 1);
        }
        return crc;
    }
}
