using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// Made-up faces to start from. Each is a random mix of the measured differences between people, so it hangs together like a
/// grown face and is nobody's likeness. A number stands for the same face for ever: change nothing here, only add at the end.
/// </summary>
public static class Faces
{
    private const int Modes = 60;
    /// <summary>How far a mix may go from the average in one direction, in standard deviations.</summary>
    private const float Most = 2.1f;

    private static readonly uint[] Seeds = [.. Enumerable.Range(1, 32).Select(i => (uint)i)];

    public static int Count => Seeds.Length;

    /// <summary>The options of a face entry: none, then the numbers.</summary>
    public static string[] Names(string none) => [none, .. Enumerable.Range(1, Count).Select(i => i.ToString(System.Globalization.CultureInfo.InvariantCulture))];

    private static readonly Dictionary<int, (Vector3[], Vector4[])> Known = [];

    /// <summary>The moves of a face, 1 to Count, and those of its two eyeballs.</summary>
    public static (Vector3[] Moves, Vector4[] Eyes) Of(FaceData data, int number)
    {
        lock (Known)
        {
            if (Known.TryGetValue(number, out var known)) return known;
            Vector3[] moves = data.FaceOf(Mix(Seeds[number - 1]), out Vector4[] eyes);
            return Known[number] = (moves, eyes);
        }
    }

    private static float[] Mix(uint seed)
    {
        ulong state = seed * 0x9E3779B97F4A7C15UL + 0x632BE59BD9B4E019UL;
        double Next()
        {
            state += 0x9E3779B97F4A7C15UL;
            ulong z = state;
            z = (z ^ z >> 30) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ z >> 27) * 0x94D049BB133111EBUL;
            return ((z ^ z >> 31) >> 11) / 9007199254740992.0;
        }
        var mix = new float[Modes];
        for (int m = 0; m < Modes; m++)
            mix[m] = Math.Clamp((float)(Math.Sqrt(-2 * Math.Log(1 - Next())) * Math.Cos(Math.Tau * Next())), -Most, Most);
        return mix;
    }
}
