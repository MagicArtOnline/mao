namespace MAO.CharacterLab.Model;

/// <summary>Mouth shapes for spoken text, guessed from its letters. Good enough for a talking face; not tied to a recorded voice.</summary>
public sealed class Speech
{
    /// <summary>Length of one sound in seconds, and of the pause at a sign.</summary>
    private const float Sound = 0.085f, Pause = 0.28f, Vowel = 1.35f;

    private static readonly Dictionary<string, (string, float)[]> Shapes = new()
    {
        ["rest"] = [],
        ["a"] = [("jawOpen", 0.42f), ("mouthLowerDown", 0.20f), ("mouthUpperUp", 0.10f)],
        ["e"] = [("jawOpen", 0.22f), ("mouthStretch", 0.25f), ("mouthLowerDown", 0.25f), ("mouthSmile", 0.12f), ("mouthUpperUp", 0.10f)],
        ["i"] = [("jawOpen", 0.12f), ("mouthSmile", 0.28f), ("mouthLowerDown", 0.28f), ("mouthStretch", 0.18f), ("mouthUpperUp", 0.12f)],
        ["o"] = [("jawOpen", 0.30f), ("mouthFunnel", 0.55f), ("mouthPucker", 0.20f)],
        ["u"] = [("jawOpen", 0.12f), ("mouthPucker", 0.65f), ("mouthFunnel", 0.25f)],
        ["m"] = [("mouthPress", 0.35f), ("mouthRollLower", 0.18f), ("mouthRollUpper", 0.14f)],
        ["f"] = [("mouthRollLower", 0.42f), ("mouthUpperUp", 0.22f), ("jawOpen", 0.06f)],
        ["s"] = [("jawOpen", 0.05f), ("mouthStretch", 0.22f), ("mouthLowerDown", 0.30f), ("mouthUpperUp", 0.18f)],
        ["sh"] = [("jawOpen", 0.08f), ("mouthFunnel", 0.60f), ("mouthLowerDown", 0.10f)],
        ["l"] = [("jawOpen", 0.18f), ("mouthLowerDown", 0.18f), ("mouthUpperUp", 0.08f)],
    };

    private readonly List<(float From, string Shape, float Strength)> _sounds = [];
    public float Length { get; }

    public Speech(string text)
    {
        text = text.ToLowerInvariant();
        float at = 0;
        for (int i = 0; i < text.Length; i++)
        {
            string two = i + 1 < text.Length ? text.Substring(i, 2) : "";
            (string? shape, int letters) = two switch
            {
                "sh" or "ch" => ("sh", 2), "th" => ("l", 2), "ph" => ("f", 2), "oo" or "ou" => ("u", 2), "ee" or "ea" => ("i", 2),
                _ => (text[i] switch
                {
                    'a' => "a", 'e' => "e", 'i' or 'y' => "i", 'o' => "o", 'u' or 'w' or 'q' => "u", 'm' or 'b' or 'p' => "m", 'f' or 'v' => "f",
                    's' or 'z' or 'x' or 'c' => "s", 'j' => "sh", 'l' or 'n' or 'd' or 't' or 'r' or 'k' or 'g' or 'h' => "l", '.' or ',' or '!' or '?' or ';' => "rest", _ => null,
                }, 1),
            };
            if (shape is null) continue;
            // stress comes and goes, so that the jaw does not beat like a machine
            _sounds.Add((at, shape, 0.80f + 0.35f * MathF.Abs(MathF.Sin(i * 0.9f + text.Length))));
            at += shape == "rest" ? Pause : Sound * ("aeiou".Contains(shape) ? Vowel : 1);
            i += letters - 1;
        }
        _sounds.Add((at, "rest", 1));
        Length = at + 0.15f;
    }

    /// <summary>The mouth at a moment: a sound begins before it is heard and fades into the next.</summary>
    public IEnumerable<(string Name, float Share)> At(float time)
    {
        for (int i = 0; i < _sounds.Count; i++)
        {
            float from = _sounds[i].From, to = i + 1 < _sounds.Count ? _sounds[i + 1].From : float.MaxValue;
            float share = FaceMap.Smooth(from - 0.07f, from + 0.03f, time) * (1 - FaceMap.Smooth(to - 0.07f, to + 0.03f, time));
            if (share <= 0.001f) continue;
            foreach ((string name, float much) in Expressions.BothSides(Shapes[_sounds[i].Shape])) yield return (name, much * share * _sounds[i].Strength);
        }
    }
}
