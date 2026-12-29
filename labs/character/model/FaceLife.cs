using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// What a face does at a moment: blinking, small jumps of the eyes, lids that follow the look, a mood, speech, and tiny movement
/// that never repeats exactly. Everything follows from the time alone, so a picture of one moment can be taken again.
/// </summary>
public sealed class FaceLife(FaceData face)
{
    /// <summary>How many muscle groups may work at once. The skin material adds this many moves per point.</summary>
    public const int Most = 32;
    /// <summary>How far eyes turn at most, in radians, and how far the source's look shapes go.</summary>
    private const float MostSide = 0.60f, MostUp = 0.38f, MostDown = 0.52f, LidRange = 0.52f;
    private const float BlinkEvery = 3.7f, FixEvery = 1.15f;

    public Mood Mood { get; set; }
    public float MoodStrength { get; set; } = 1;
    /// <summary>Seconds from one mood to the next.</summary>
    private const float MoodChange = 0.45f;
    private Mood _before;
    private float _since = float.NegativeInfinity;

    /// <summary>Goes over to another mood from this moment on.</summary>
    public void Feel(Mood mood, float now) => (_before, Mood, _since) = (Mood, mood, now);

    public void Say(string text, float now) => (Speech, SpeechStart) = (new Speech(text), now);

    /// <summary>Where the eyes look, in radians to the person's left and up.</summary>
    public Vector2 Look { get; set; }
    public Speech? Speech { get; set; }
    public float SpeechStart { get; set; }
    /// <summary>Without it the face keeps still: no blinks, no eye jumps.</summary>
    public bool Idle { get; set; } = true;
    /// <summary>A fixed blink from 0 to 1, for pictures; below 0 blinks come by themselves.</summary>
    public float Blink { get; set; } = -1;
    /// <summary>Further single muscle groups, by the source's names.</summary>
    public Dictionary<string, float> Extra { get; } = [];

    /// <summary>Strength of every expression, in the order of FaceData.Expressions.</summary>
    public readonly float[] Weights = new float[face.Expressions.Length];
    /// <summary>Turn of the two eyes: to the person's left and up, in radians.</summary>
    public Vector2 LeftEye { get; private set; }
    public Vector2 RightEye { get; private set; }

    private readonly Dictionary<string, int> _index = face.Expressions.Select((name, i) => (name, i)).ToDictionary(e => e.name, e => e.i);

    private void Add(IEnumerable<(string Name, float Share)> groups, float strength)
    {
        foreach ((string name, float share) in groups) Weights[_index[name]] += share * strength;
    }

    public void Set(float time)
    {
        Array.Clear(Weights);
        float arrived = FaceMap.Smooth(0, MoodChange, time - _since);
        Add(Expressions.Of(Mood), MoodStrength * arrived);
        if (arrived < 1) Add(Expressions.Of(_before), MoodStrength * (1 - arrived));
        if (Speech is not null && time - SpeechStart > Speech.Length) Speech = null;
        if (Speech is not null) Add(Speech.At(time - SpeechStart), 1);
        Add(Extra.Select(e => (e.Key, e.Value)), 1);
        if (Speech is null && Mood is not (Mood.Laughing or Mood.Surprised or Mood.Afraid or Mood.Disgusted)) KeepShut();
        Vector2 look = Look + (Mood == Mood.Thinking ? new Vector2(0.24f, 0.16f) * MoodStrength : default);
        float blink = Math.Max(0, Blink);
        if (Idle)
        {
            look += Glance(time);
            if (Blink < 0) blink = BlinkAt(time);
            foreach ((string name, float much, float pace) in Restless)
                Weights[_index[name]] += much * Math.Max(0, Wander(time * pace, name.Length * 3.1f + name[^1]));
        }
        look = new(Math.Clamp(look.X, -MostSide, MostSide), Math.Clamp(look.Y, -MostDown, MostUp));
        // the eyes meet a little: they look at something about two metres away
        (LeftEye, RightEye) = (look - new Vector2(0.015f, 0), look + new Vector2(0.015f, 0));
        foreach ((string side, Vector2 eye, float inwards) in new[] { ("_L", LeftEye, -1f), ("_R", RightEye, 1f) })
        {
            float turn = eye.X * inwards / LidRange, high = eye.Y / LidRange;
            Weights[_index["eyeLookIn" + side]] += Math.Max(0, turn);
            Weights[_index["eyeLookOut" + side]] += Math.Max(0, -turn);
            Weights[_index["eyeLookUp" + side]] += Math.Max(0, high);
            Weights[_index["eyeLookDown" + side]] += Math.Max(0, -high);
            // a lid that is already lowered has less way to go
            int lid = _index["eyeBlink" + side];
            float lowered = Math.Clamp(0.42f * Weights[_index["eyeLookDown" + side]] + Weights[lid], 0, 1);
            Weights[lid] += blink * (1 - lowered);
            Weights[_index["eyeWide" + side]] *= 1 - blink;
        }
        for (int i = 0; i < Weights.Length; i++) Weights[i] = Math.Clamp(Weights[i], 0, 1);
    }

    /// <summary>How far each group parts the lips in the middle, in metres; below 0 it presses them together.</summary>
    private readonly float[] _parts = [.. face.Expressions.Select(name =>
    {
        Vector3[] move = face.Expression(name);
        (int up, int down) = face.LipPairs[face.LipPairs.Length / 2];
        return move[up].Y - move[down].Y;
    })];

    /// <summary>A sneer lifts the upper lip; as long as the mouth is meant to be shut, the lower one goes after it.</summary>
    private void KeepShut()
    {
        if (Extra.Count > 0) return;
        float open = 0;
        for (int i = 0; i < Weights.Length; i++) open += Weights[i] * _parts[i];
        int lift = _index["mouthShrugLower"];
        if (open > 0) Weights[lift] += open / -_parts[lift];
    }

    private static readonly (string, float, float)[] Restless =
    [
        ("browInnerUp_L", 0.07f, 0.31f), ("browInnerUp_R", 0.07f, 0.29f), ("browDown_L", 0.05f, 0.23f), ("browDown_R", 0.05f, 0.23f),
        ("mouthPress_L", 0.08f, 0.27f), ("mouthPress_R", 0.07f, 0.25f), ("mouthSmile_L", 0.05f, 0.19f), ("mouthSmile_R", 0.04f, 0.17f), ("eyeSquint_L", 0.06f, 0.37f), ("eyeSquint_R", 0.06f, 0.37f),
    ];

    private static float Chance(int i, float salt) => MathF.Abs(MathF.Sin(i * 127.1f + salt * 311.7f) * 43758.547f) % 1;

    /// <summary>A slow walk between -1 and 1.</summary>
    private static float Wander(float time, float salt)
    {
        int i = (int)MathF.Floor(time);
        return float.Lerp(2 * Chance(i, salt) - 1, 2 * Chance(i + 1, salt) - 1, FaceMap.Smooth(0, 1, time - i));
    }

    /// <summary>Lids fall quickly and rise slowly; now and then twice in a row.</summary>
    private static float BlinkAt(float time)
    {
        int slot = (int)MathF.Floor(time / BlinkEvery);
        float since = time - BlinkEvery * (slot + 0.15f + 0.6f * Chance(slot, 1));
        float One(float t) => t <= 0 ? 0 : t < 0.08f ? FaceMap.Smooth(0, 0.08f, t) : 1 - FaceMap.Smooth(0.11f, 0.30f, t);
        return Math.Max(One(since), Chance(slot, 2) > 0.82f ? One(since - 0.38f) : 0);
    }

    /// <summary>Eyes do not glide, they rest on a point and jump to the next.</summary>
    private static Vector2 Glance(float time)
    {
        Vector2 Point(int i) => new((Chance(i, 3) - 0.5f) * (Chance(i, 5) > 0.75f ? 0.26f : 0.07f), (Chance(i, 4) - 0.5f) * (Chance(i, 5) > 0.75f ? 0.12f : 0.045f));
        int slot = (int)MathF.Floor(time / FixEvery);
        float start = 0.8f * Chance(slot, 6), t = time / FixEvery - slot;
        return Vector2.Lerp(Point(slot - 1), Point(slot), FaceMap.Smooth(start, start + 0.045f, t));
    }
}
