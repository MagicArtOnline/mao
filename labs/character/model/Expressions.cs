namespace MAO.CharacterLab.Model;

/// <summary>What a face shows. Only for the moment: it is not part of a character's record.</summary>
public enum Mood { Calm, Happy, Laughing, Sad, Angry, Surprised, Afraid, Disgusted, Thinking }

/// <summary>What a face can do, in words, built from the source's single muscle groups. A name without a side stands for both.</summary>
public static class Expressions
{
    /// <summary>The look a face has when nothing happens. A real face at rest is not the blank average of the source.</summary>
    public static IEnumerable<(string Name, float Share)> Resting(CharacterRecord r)
    {
        float mouth = r.Centred("rest_mouth"), brow = r.Centred("rest_brow"), lids = r.Centred("rest_lids");
        return BothSides(
        [
            ("mouthSmile", 0.06f + 0.24f * Math.Max(0, mouth)),
            ("mouthFrown", 0.38f * Math.Max(0, -mouth)),
            ("cheekSquint", 0.12f * Math.Max(0, mouth)),
            ("mouthPress", 0.06f + 0.12f * Math.Max(0, -mouth)),
            ("browDown", 0.03f + 0.50f * Math.Max(0, -brow)),
            ("browInnerUp", 0.35f * Math.Max(0, brow)),
            ("browOuterUp", 0.25f * Math.Max(0, brow)),
            ("eyeBlink", 0.26f * Math.Max(0, -lids)),
            ("eyeSquint", 0.05f + 0.16f * Math.Max(0, -lids)),
            ("eyeWide", 0.45f * Math.Max(0, lids)),
        ]);
    }

    private static readonly (string, float)[][] Moods =
    [
        [],
        [("mouthSmile", 0.62f), ("cheekSquint", 0.40f), ("eyeSquint", 0.30f), ("cheekRaiser", 0.35f), ("browOuterUp", 0.12f), ("mouthDimple", 0.15f)],
        [("mouthSmile", 0.85f), ("cheekSquint", 0.65f), ("eyeSquint", 0.45f), ("cheekRaiser", 0.6f), ("jawOpen", 0.24f), ("mouthUpperUp", 0.28f), ("browOuterUp", 0.2f)],
        [("mouthFrown", 0.55f), ("browInnerUp", 0.75f), ("mouthShrugLower", 0.25f), ("eyeSquint", 0.15f), ("eyeBlink", 0.14f), ("mouthPress", 0.2f)],
        [("browDown", 0.85f), ("eyeSquint", 0.35f), ("noseSneer", 0.35f), ("mouthPress", 0.5f), ("mouthFrown", 0.25f), ("jawForward", 0.2f)],
        [("browInnerUp", 0.8f), ("browOuterUp", 0.85f), ("eyeWide", 0.75f), ("jawOpen", 0.32f), ("mouthFunnel", 0.15f)],
        [("browInnerUp", 0.95f), ("browDown", 0.25f), ("browOuterUp", 0.3f), ("eyeWide", 0.8f), ("mouthStretch", 0.55f), ("jawOpen", 0.14f), ("mouthLowerDown", 0.2f)],
        [("noseSneer", 0.8f), ("browDown", 0.5f), ("mouthUpperUp", 0.4f), ("eyeSquint", 0.4f), ("mouthFrown", 0.3f), ("mouthShrugLower", 0.3f)],
        [("browDown_L", 0.35f), ("browOuterUp_R", 0.4f), ("browInnerUp_R", 0.15f), ("mouthPress", 0.35f), ("mouthLeft", 0.22f), ("eyeSquint", 0.2f)],
    ];

    public static IEnumerable<(string Name, float Share)> Of(Mood mood) => BothSides(Moods[(int)mood]);

    /// <summary>The source keeps left and right apart for most groups.</summary>
    private static readonly HashSet<string> OneSided = ["jawOpen", "jawForward", "jawLeft", "jawRight", "mouthClose", "mouthFunnel", "mouthPucker", "mouthLeft", "mouthRight", "mouthRollLower", "mouthRollUpper", "mouthShrugLower", "mouthShrugUpper"];

    public static IEnumerable<(string Name, float Share)> BothSides(IEnumerable<(string Name, float Share)> groups)
    {
        foreach ((string name, float share) in groups)
        {
            if (OneSided.Contains(name) || name.EndsWith("_L") || name.EndsWith("_R")) yield return (name, share);
            else
            {
                yield return (name + "_L", share);
                yield return (name + "_R", share);
            }
        }
    }
}
