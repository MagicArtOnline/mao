namespace MAO.CharacterLab.Model;

/// <summary>A picture made of pen lines on a 0 to 255 square. Built-in pictures and the player's own use the same form.</summary>
public sealed record Design(string Name, IReadOnlyList<PenLine> Lines);

/// <summary>
/// The built-in tattoo and scar pictures, all drawn here from simple curves. Plants, weather and measuring marks: no
/// script, no symbol of a real group or belief. Design 0 of the tattoos is the player's own drawing.
/// </summary>
public static class Designs
{
    public const int Own = 0, Size = 128;

    public static readonly IReadOnlyList<Design> Tattoos =
    [
        new("own drawing", []), Fern(), Waves(), Rings(), Branch(), Band(), Contours(), Feather(), Dots(),
    ];

    public static readonly IReadOnlyList<Design> Scars = [Slash(), Crossing(), Burn()];

    private static PenLine Line(int width, params (double X, double Y)[] points) =>
        new(width, [.. points.Select(p => (Clamp(p.X), Clamp(p.Y)))]);

    private static int Clamp(double v) => (int)Math.Clamp(Math.Round(v), 0, 255);

    private static (double X, double Y)[] Curve(int steps, Func<double, (double, double)> at) =>
        [.. Enumerable.Range(0, steps + 1).Select(i => at(i / (double)steps))];

    private static Design Fern()
    {
        static (double X, double Y) Stem(double t) => (118 + 34 * Math.Sin(t * 2.2 - 0.3), 246 - 236 * t);
        var lines = new List<PenLine> { Line(6, Curve(16, Stem)) };
        for (int i = 1; i < 15; i++)
        {
            double t = i / 15.0, reach = 78 * Math.Sin(Math.PI * Math.Pow(1 - t, 0.75)) + 8;
            (double x, double y) = Stem(t);
            foreach (int side in new[] { -1, 1 })
                lines.Add(Line(9, Curve(5, u => (x + side * reach * u, y - reach * 0.55 * Math.Pow(u, 1.5)))));
        }
        return new("fern", lines);
    }

    private static Design Waves()
    {
        var lines = new List<PenLine>();
        for (int row = 0; row < 5; row++)
        {
            double y = 50 + row * 38, inset = Math.Abs(row - 2) * 18;
            lines.Add(Line(9 - row, Curve(30, t => (14 + inset + (228 - 2 * inset) * t, y + 13 * Math.Sin(t * 15 + row * 0.9)))));
        }
        return new("waves", lines);
    }

    private static Design Rings()
    {
        var lines = new List<PenLine>();
        foreach ((double r, int w) in new[] { (112.0, 5), (96.0, 11), (62.0, 5), (20.0, 8) })
            lines.Add(Line(w, Curve(40, t => (128 + r * Math.Cos(t * Math.Tau), 128 + r * Math.Sin(t * Math.Tau)))));
        for (int i = 0; i < 24; i++)
        {
            double a = i * Math.Tau / 24, far = i % 6 == 0 ? 34 : 76;
            lines.Add(Line(i % 6 == 0 ? 7 : 4, (128 + 92 * Math.Cos(a), 128 + 92 * Math.Sin(a)), (128 + far * Math.Cos(a), 128 + far * Math.Sin(a))));
        }
        return new("dial", lines);
    }

    private static Design Branch()
    {
        var lines = new List<PenLine>();
        void Grow(double x, double y, double angle, double length, int depth)
        {
            double bend = depth % 2 == 0 ? 0.35 : -0.3;
            (double X, double Y) At(double t) => (x + length * t * Math.Cos(angle + bend * t), y - length * t * Math.Sin(angle + bend * t));
            lines.Add(Line(3 + depth * 2, Curve(6, At)));
            if (depth == 0) return;
            foreach ((double t, double turn) in new[] { (0.55, 0.75), (0.8, -0.7), (1.0, 0.12) })
                Grow(At(t).X, At(t).Y, angle + bend * t + turn, length * 0.58, depth - 1);
        }
        Grow(126, 250, 1.5, 118, 3);
        return new("branch", lines);
    }

    private static Design Band()
    {
        var lines = new List<PenLine> { Line(8, (0, 84), (255, 84)), Line(8, (0, 172), (255, 172)), Line(3, (0, 70), (255, 70)), Line(3, (0, 186), (255, 186)) };
        for (int i = 0; i < 8; i++)
        {
            double x = i * 32;
            lines.Add(Line(8, (x, 164), (x + 16, 92), (x + 32, 164)));
            lines.Add(Line(9, (x + 16, 142), (x + 16, 144)));
        }
        return new("band", lines);
    }

    private static Design Contours()
    {
        var lines = new List<PenLine>();
        for (int i = 0; i < 6; i++)
        {
            double r = 18 + i * 19;
            lines.Add(Line(i % 3 == 0 ? 8 : 4, Curve(40, t =>
            {
                double a = t * Math.Tau, wobble = 1 + 0.16 * Math.Sin(2 * a + 0.6 + i * 0.12) + 0.09 * Math.Sin(3 * a + 2);
                return (122 + i * 1.5 + r * wobble * Math.Cos(a), 130 - i + r * wobble * 0.92 * Math.Sin(a));
            })));
        }
        return new("height lines", lines);
    }

    private static Design Feather()
    {
        static (double X, double Y) Shaft(double t) => (150 - 70 * t + 40 * t * t, 250 - 236 * t);
        var lines = new List<PenLine> { Line(5, Curve(14, Shaft)) };
        for (int i = 3; i < 26; i++)
        {
            double t = i / 26.0, reach = 58 * Math.Sin(Math.PI * Math.Pow(t, 0.8)) + 4;
            (double x, double y) = Shaft(t);
            foreach (int side in new[] { -1, 1 })
            {
                double cut = (i + side * 3) % 9 == 0 ? 0.35 : 1;
                lines.Add(Line(5, Curve(4, u => (x + side * reach * cut * u, y - 30 * u * u))));
            }
        }
        return new("feather", lines);
    }

    private static Design Dots()
    {
        var lines = new List<PenLine>();
        for (int i = 0; i < 48; i++)
        {
            double r = 12 + 15.2 * Math.Sqrt(i), a = i * 2.39996;
            double x = 128 + r * Math.Cos(a), y = 128 + r * Math.Sin(a);
            lines.Add(Line(Math.Max(5, 15 - i / 5), (x, y), (x + 1, y)));
        }
        return new("seed head", lines);
    }

    private static Design Slash() => new("cut", [Line(9, Curve(10, t => (30 + 196 * t, 128 + 26 * Math.Sin(t * 2.6) - 14)))]);

    private static Design Crossing() => new("stitched cut",
    [
        Line(7, Curve(10, t => (24 + 208 * t, 128 + 14 * Math.Sin(t * 3)))),
        .. Enumerable.Range(1, 6).Select(i => Line(4, (24 + i * 30, 112 + i % 2 * 4), (30 + i * 30, 152))),
    ]);

    private static Design Burn()
    {
        var lines = new List<PenLine>();
        for (int i = 0; i < 40; i++)
        {
            double a = i * 2.39996, r = 13 * Math.Sqrt(i);
            lines.Add(Line(18 + i * 7 % 13, (128 + r * Math.Cos(a), 128 + 0.75 * r * Math.Sin(a)), (134 + r * Math.Cos(a), 130 + 0.75 * r * Math.Sin(a))));
        }
        return new("burn", lines);
    }

    /// <summary>The picture as ink coverage, Size by Size, one byte per cell, softly edged.</summary>
    public static byte[] Draw(IReadOnlyList<PenLine> lines)
    {
        var ink = new float[Size * Size];
        const float cell = 256f / Size;
        foreach (PenLine line in lines)
        {
            float half = line.Width * 0.5f;
            for (int i = 0; i < Math.Max(1, line.Points.Length - 1); i++)
            {
                (int ax, int ay) = line.Points[i];
                (int bx, int by) = line.Points[Math.Min(i + 1, line.Points.Length - 1)];
                float dx = bx - ax, dy = by - ay, length = dx * dx + dy * dy, pad = half + 2 * cell;
                int x0 = Math.Max(0, (int)((Math.Min(ax, bx) - pad) / cell)), x1 = Math.Min(Size - 1, (int)((Math.Max(ax, bx) + pad) / cell));
                int y0 = Math.Max(0, (int)((Math.Min(ay, by) - pad) / cell)), y1 = Math.Min(Size - 1, (int)((Math.Max(ay, by) + pad) / cell));
                for (int y = y0; y <= y1; y++)
                    for (int x = x0; x <= x1; x++)
                    {
                        float px = (x + 0.5f) * cell - ax, py = (y + 0.5f) * cell - ay;
                        float t = length > 0 ? Math.Clamp((px * dx + py * dy) / length, 0, 1) : 0;
                        float ex = px - dx * t, ey = py - dy * t;
                        float cover = Math.Clamp((half - MathF.Sqrt(ex * ex + ey * ey)) / cell + 0.5f, 0, 1);
                        ink[y * Size + x] = Math.Max(ink[y * Size + x], cover);
                    }
            }
        }
        return [.. ink.Select(v => (byte)(v * 255))];
    }
}
