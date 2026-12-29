namespace MAO.CharacterLab.Model;

public enum MarkKind { Tattoo, Scar }

/// <summary>A tattoo or scar: which picture, where on the body, how large, how turned and how old. All values are bytes.</summary>
public readonly record struct Mark(MarkKind Kind, int Design, int Place, int Along, int Around, int Size, int Turn, int Ink, int Fade)
{
    public static readonly string[] Places =
    [
        "left upper arm", "right upper arm", "left forearm", "right forearm", "left hand", "right hand", "body", "neck", "face",
        "left thigh", "right thigh", "left shin", "right shin",
    ];
    public static readonly string[] Inks = ["black", "blue black", "brown red", "deep green"];
}

/// <summary>A pen line of the player's own tattoo picture: a width and points on a 0 to 255 square.</summary>
public sealed record PenLine(int Width, (int X, int Y)[] Points);

/// <summary>
/// The whole description of one character: plain numbers, no picture, no file name, no player name. It says nothing about
/// what a character can do. Values are checked on every change; reading and writing is in RecordFormat.
/// </summary>
public sealed class CharacterRecord
{
    public const int MaxMarks = 8, MaxLines = 24, MaxLinePoints = 160;

    private readonly byte[] _values = [.. Schema.Fields.Select(f => (byte)f.Default)];
    private readonly List<Mark> _marks = [];
    private readonly List<PenLine> _drawing = [];

    public IReadOnlyList<Mark> Marks => _marks;
    public IReadOnlyList<PenLine> Drawing => _drawing;

    public int this[string key]
    {
        get => _values[Schema.Index(key)];
        set => Set(Schema.Index(key), value);
    }

    public int Get(int field) => _values[field];

    public void Set(int field, int value)
    {
        Field f = Schema.Fields[field];
        if (value < 0 || value > f.Max) throw new RecordException($"value {value} of '{f.Key}' is outside 0 to {f.Max}");
        _values[field] = (byte)value;
    }

    /// <summary>A slider as -1 to 1 around the average body.</summary>
    public float Centred(string key) => (this[key] - Schema.Middle) / (float)Schema.Middle;

    /// <summary>The value of the right side: its own entry says how far it is from the left one.</summary>
    public int RightOf(Field left) => Math.Clamp(this[left.Key] + this[left.Right!] - Schema.Middle, 0, Schema.SliderMax);

    /// <summary>Sets one side of a pair and leaves the other where it is, as far as the entries reach.</summary>
    public void SetSide(Field left, bool right, int value)
    {
        int other = right ? this[left.Key] : RightOf(left);
        if (!right) this[left.Key] = value;
        this[left.Right!] = Math.Clamp((right ? value - other : other - value) + Schema.Middle, 0, Schema.SliderMax);
    }

    /// <summary>A slider as 0 to 1.</summary>
    public float Unit(string key) => this[key] / (float)Schema.SliderMax;

    public void AddMark(Mark mark)
    {
        if (_marks.Count == MaxMarks) throw new RecordException($"more than {MaxMarks} marks");
        Check(mark);
        _marks.Add(mark);
    }

    public void ReplaceMark(int index, Mark mark)
    {
        Check(mark);
        _marks[index] = mark;
    }

    public void RemoveMark(int index) => _marks.RemoveAt(index);

    public void SetDrawing(IEnumerable<PenLine> lines)
    {
        List<PenLine> next = [.. lines];
        if (next.Count > MaxLines) throw new RecordException($"the drawing has more than {MaxLines} lines");
        if (next.Sum(l => l.Points.Length) > MaxLinePoints) throw new RecordException($"the drawing has more than {MaxLinePoints} points");
        foreach (PenLine line in next)
        {
            if (line.Width is < 1 or > 40) throw new RecordException($"pen width {line.Width} is outside 1 to 40");
            if (line.Points.Length < 1) throw new RecordException("a pen line has no points");
            if (line.Points.Any(p => p.X is < 0 or > 255 || p.Y is < 0 or > 255)) throw new RecordException("a pen point is outside the drawing");
        }
        _drawing.Clear();
        _drawing.AddRange(next);
    }

    public CharacterRecord Copy()
    {
        var copy = new CharacterRecord();
        _values.CopyTo(copy._values, 0);
        copy._marks.AddRange(_marks);
        copy._drawing.AddRange(_drawing);
        return copy;
    }

    public bool SameAs(CharacterRecord other) => RecordFormat.ToCode(this) == RecordFormat.ToCode(other);

    private static void Check(Mark m)
    {
        static void Range(string what, int value, int max)
        {
            if (value < 0 || value > max) throw new RecordException($"{what} {value} of a mark is outside 0 to {max}");
        }
        if (!Enum.IsDefined(m.Kind)) throw new RecordException($"unknown kind of mark {(int)m.Kind}");
        Range("design", m.Design, (m.Kind == MarkKind.Tattoo ? Designs.Tattoos.Count : Designs.Scars.Count) - 1);
        Range("place", m.Place, Mark.Places.Length - 1);
        Range("position", m.Along, Schema.SliderMax);
        Range("position", m.Around, Schema.SliderMax);
        Range("size", m.Size, Schema.SliderMax);
        Range("turn", m.Turn, Schema.SliderMax);
        Range("ink", m.Ink, Mark.Inks.Length - 1);
        Range("fade", m.Fade, Schema.SliderMax);
    }
}

/// <summary>A record that cannot be accepted; the message says which part and why.</summary>
public sealed class RecordException(string message) : Exception(message);
