using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// How deep the furrows of a face are: a part the years leave, and a part that comes and goes with the muscles. X forehead,
/// Y frown, Z beside the eyes, W smile, as the channels of data/textures/head_lines.png.
/// </summary>
public sealed class Wrinkles
{
    /// <summary>Which muscle groups fold the skin where, and how much of the full depth.</summary>
    private static readonly (string Group, Vector4 Lines, float Nose)[] Folds =
    [
        ("browInnerUp", new(0.55f, 0, 0, 0), 0),
        ("browOuterUp", new(0.60f, 0, 0, 0), 0),
        ("browDown", new(0, 0.85f, 0.10f, 0), 0.15f),
        ("noseSneer", new(0, 0.35f, 0.10f, 0.35f), 0.95f),
        ("eyeSquint", new(0, 0, 0.55f, 0), 0),
        ("eyeBlink", new(0, 0, 0.15f, 0), 0),
        ("cheekSquint", new(0, 0, 0.55f, 0.15f), 0.10f),
        ("cheekRaiser", new(0, 0, 0.45f, 0.10f), 0),
        ("mouthSmile", new(0, 0, 0.15f, 0.70f), 0),
        ("mouthDimple", new(0, 0, 0, 0.30f), 0),
        ("mouthUpperUp", new(0, 0, 0, 0.45f), 0.15f),
        ("mouthStretch", new(0, 0, 0, 0.45f), 0),
        ("mouthFrown", new(0, 0, 0, 0.30f), 0),
    ];

    private readonly List<(int Group, bool Left, Vector4 Lines, float Nose)> _folds = [];

    public Wrinkles(string[] groups)
    {
        foreach ((string group, Vector4 lines, float nose) in Folds)
            foreach (bool left in new[] { true, false })
                if (Array.IndexOf(groups, group + (left ? "_L" : "_R")) is >= 0 and var index) _folds.Add((index, left, lines, nose));
    }

    /// <summary>What is there at rest.</summary>
    public static Vector4 OfAge(CharacterRecord r)
    {
        float age = r.Unit("age"), much = r.Unit("lines") * (0.12f + 1.7f * age * age);
        return new Vector4(0.80f, 0.42f, 0.80f, 0.70f) * much;
    }

    /// <summary>Old and lined skin folds deeper than young skin.</summary>
    public static float Give(CharacterRecord r) => 0.45f + 0.35f * r.Unit("lines") + 0.35f * r.Unit("age");

    /// <summary>What the working muscles add on each half of the face, and beside the nose (left, right).</summary>
    public (Vector4 Left, Vector4 Right, Vector2 Nose) Of(float[] weights)
    {
        Vector4 left = default, right = default;
        Vector2 nose = default;
        foreach ((int group, bool isLeft, Vector4 lines, float beside) in _folds)
        {
            float much = weights[group];
            if (isLeft) (left, nose.X) = (left + much * lines, nose.X + much * beside);
            else (right, nose.Y) = (right + much * lines, nose.Y + much * beside);
        }
        return (Vector4.Min(left, Vector4.One), Vector4.Min(right, Vector4.One), Vector2.Min(nose, Vector2.One));
    }
}
