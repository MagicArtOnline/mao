using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The shaped body of one character, standing on the ground in the rest pose.</summary>
public sealed class ShapedBody
{
    public required Vector3[] Points { get; init; }
    public required float Height { get; init; }
    /// <summary>Which wishes were softened to keep the body believable; empty when nothing was.</summary>
    public required IReadOnlyList<string> Softened { get; init; }
}

/// <summary>
/// Turns a record into shape weights. The record keeps what the player asked for; the limits here keep combinations
/// believable: limbs may differ from the torso only so far, and many strong face choices share a common budget.
/// </summary>
public static class Shaper
{
    public const float ShortestMetres = 1.55f, AverageMetres = 1.72f, TallestMetres = 1.95f;
    private const float FaceBudget = 3.0f, LimbWeightGap = 0.3f, LimbMuscleGap = 0.42f;
    /// <summary>How much of the source's strongest and fullest builds the end of a slider takes.</summary>
    private const float FullMuscle = 1.7f, FullWeight = 1.0f;

    /// <summary>Face sliders: shapes pulled by a slider and how far a full slider goes.</summary>
    private static readonly (string Key, float Less, float More, (string Shape, float Share)[] Shapes)[] Face =
    [
        ("face_width", 0.45f, 0.45f, [("head_width", 1)]),
        ("face_length", 0.45f, 0.45f, [("head_length", 1)]),
        ("brow_height", 0.7f, 0.6f, [("brow_height", 1)]),
        ("brow_angle", 0.7f, 0.7f, [("brow_angle", 1)]),
        ("brow_ridge", 0.5f, 0.7f, [("brow_ridge", 1)]),
        ("eye_size", 0.4f, 0.45f, [("eye_size", 1)]),
        ("eye_tilt", 0.55f, 0.65f, [("eye_tilt", 1)]),
        ("eye_spacing", 0.4f, 0.45f, [("eye_spacing", 1)]),
        ("eye_fold", 0.6f, 0.9f, [("eye_fold", 1)]),
        ("nose_width", 0.6f, 0.65f, [("nose_width", 1), ("nostrils", 0.5f)]),
        ("nose_length", 0.55f, 0.55f, [("nose_length", 1), ("nose_depth", 0.3f)]),
        ("nose_bridge", 0.7f, 0.75f, [("nose_bridge", 1), ("nose_curve", 0.4f)]),
        ("nose_tip", 0.55f, 0.6f, [("nose_tip", 1)]),
        ("mouth_width", 0.5f, 0.5f, [("mouth_width", 1)]),
        ("lips", 0.65f, 0.6f, [("lips", 1)]),
        ("jaw", 0.65f, 0.65f, [("jaw_width", 0.7f), ("jaw_bone", 1)]),
        ("chin", 0.6f, 0.6f, [("chin_length", 1), ("chin_forward", 0.4f)]),
        ("cheekbones", 0.7f, 0.75f, [("cheekbones", 1)]),
        ("cheeks", 0.6f, 0.65f, [("cheeks", 1), ("head_fat", 0.3f)]),
        ("ears", 0.6f, 0.6f, [("ear_size", 1)]),
        ("ears_out", 0.6f, 0.8f, [("ear_out", 1)]),
    ];

    private static readonly string[] Uneven = ["skew_brow", "skew_eye", "skew_nose", "skew_mouth", "skew_jaw", "skew_cheek", "skew_ear"];

    public static IReadOnlyList<string> ShapeNames => [.. Face.SelectMany(f => f.Shapes).SelectMany(s => new[] { s.Shape + "-", s.Shape + "+" })];

    public static ShapedBody Build(BodyData body, CharacterRecord record)
    {
        var softened = new List<string>();
        List<BodyData.Weight> weights = Weights(record, softened);
        Vector3[] at = body.Shape(weights);
        (float floor, float top) = Extent(body, at);

        // height last: the tall and short shapes are linear, so the share that gives the wished height follows directly
        float wish = record.Centred("height");
        float target = AverageMetres + (wish < 0 ? wish * (AverageMetres - ShortestMetres) : wish * (TallestMetres - AverageMetres));
        string way = target < top - floor ? "min" : "max";
        (float m, float old) = (record.Unit("body_type"), record.Unit("age"));
        List<BodyData.Weight> Grown(float share) =>
        [
            .. weights,
            new($"height.female.young.{way}", (1 - m) * (1 - old) * share), new($"height.male.young.{way}", m * (1 - old) * share),
            new($"height.female.old.{way}", (1 - m) * old * share), new($"height.male.old.{way}", m * old * share),
        ];
        (float floor1, float top1) = Extent(body, body.Shape(Grown(1)));
        float change = top1 - floor1 - (top - floor);
        float part = Math.Abs(change) < 1e-4f ? 0 : Math.Clamp((target - (top - floor)) / change, 0, 1);
        at = body.Shape(Grown(part));
        (floor, top) = Extent(body, at);
        for (int i = 0; i < at.Length; i++) at[i].Y -= floor;
        return new ShapedBody { Points = at, Height = top - floor, Softened = softened };
    }

    /// <summary>How clearly muscles are drawn on the skin of torso, arms and legs: strong ones under little fat, 0 to 1.</summary>
    public static Vector3 Definition(CharacterRecord r)
    {
        float Of(string part) => (0.10f + 0.90f * FaceMap.Smooth(0.45f, 0.95f, r.Unit(part + "_muscle"))) * FaceMap.Smooth(1.0f, 0.25f, r.Unit(part + "_weight")) * (1 - 0.35f * r.Unit("age"));
        return new Vector3(Of("torso"), Of("arm"), Of("leg"));
    }

    private static (float Floor, float Top) Extent(BodyData body, Vector3[] at)
    {
        float low = float.MaxValue, high = float.MinValue;
        for (int i = 0; i < body.SkinCount; i++) { low = Math.Min(low, at[i].Y); high = Math.Max(high, at[i].Y); }
        return (low, high);
    }

    public static List<BodyData.Weight> Weights(CharacterRecord r, List<string> softened)
    {
        var all = new List<BodyData.Weight>();
        float male = r.Unit("body_type"), old = r.Unit("age");
        float torsoMuscle = r.Unit("torso_muscle"), torsoWeight = r.Unit("torso_weight");

        float Near(string key, string label, float centre, float gap)
        {
            float wish = r.Unit(key), given = Math.Clamp(wish, centre - gap, centre + gap);
            if (Math.Abs(wish - given) > 0.01f) softened.Add($"{label} kept closer to the torso");
            return given;
        }

        float armMuscle = Near("arm_muscle", "arm muscle", torsoMuscle, LimbMuscleGap), legMuscle = Near("leg_muscle", "leg muscle", torsoMuscle, LimbMuscleGap);
        float armWeight = Near("arm_weight", "arm weight", torsoWeight, LimbWeightGap), legWeight = Near("leg_weight", "leg weight", torsoWeight, LimbWeightGap);
        // an old body holds less muscle, and the thinnest bodies stay healthy
        float Muscle(float v) => 0.06f + 0.9f * v * (1 - 0.3f * old);
        float Weight(float v) => 0.12f + 0.84f * v;
        float[] muscle = [Muscle(torsoMuscle), Muscle(armMuscle), Muscle(legMuscle), 0.5f + 0.4f * (Muscle(torsoMuscle) - 0.5f)];
        float[] weight = [Weight(torsoWeight), Weight(armWeight), Weight(legWeight), 0.5f + 0.75f * (Weight(torsoWeight) - 0.5f)];
        // Muscle and weight are added, not mixed: each slider makes the same change wherever the other one stands. (Mixing the
        // source's nine builds would couple them; there, weight hardly shows on a body with average muscle.)
        foreach ((string sex, float s) in new[] { ("female", 1 - male), ("male", male) })
            foreach ((string age, float a) in new[] { ("young", 1 - old), ("old", old) })
            {
                void Add(string build, Func<int, float> share) => all.Add(new($"build.{sex}.{age}.{build}", s * a * share(0), s * a * share(1), s * a * share(2), s * a * share(3)));
                float More(float[] of, int region) => Math.Max(0, 2 * of[region] - 1);
                float Less(float[] of, int region) => Math.Max(0, 1 - 2 * of[region]);
                float Full(int region) => More(weight, region) * (region == 3 ? 0.7f : FullWeight);
                float Thin(int region) => Less(weight, region);
                Add("min.max", Full);
                Add("min.average", region => Less(muscle, region) - Full(region) - 0.5f * Thin(region));
                Add("min.min", region => 0.5f * Thin(region));
                Add("average.min", region => 0.5f * Thin(region));
                Add("max.average", region => More(muscle, region) * (region == 3 ? 1 : FullMuscle));
            }
        // the source's own shapes for single parts carry the two ends further than its whole builds do
        void Region(string shape, float torso, float arms, float legs)
        {
            foreach (string way in new[] { "-", "+" })
            {
                float Way(float v) => Math.Max(0, way == "-" ? -v : v);
                if (Way(torso) + Way(arms) + Way(legs) > 0) all.Add(new(shape + way, Way(torso), Way(arms), Way(legs), 0));
            }
        }
        float[] strong = [.. muscle.Select(v => 2 * v - 1)], heavy = [.. weight.Select(v => 2 * v - 1)];
        // the shoulder belongs to the torso and to the arm, so its shape is given to both alike
        float shoulder = 0.5f * (strong[0] + strong[1]);
        Region("muscle.shoulder", 0.95f * shoulder, 0.95f * shoulder, 0);
        Region("muscle.upperarm", 1.1f * strong[1], 1.1f * strong[1], 0);
        Region("muscle.forearm", 0, 0.9f * strong[1], 0);
        Region("muscle.chest", 0.6f * strong[0], 0.6f * strong[0], 0);
        Region("muscle.back", 0.8f * strong[0], 0.8f * strong[0], 0);
        Region("muscle.thigh", 0.7f * strong[2], 0, 0.7f * strong[2]);
        Region("muscle.calf", 0, 0, 0.8f * strong[2]);
        Region("fat.upperarm", 0.5f * heavy[1], 0.5f * heavy[1], 0);
        Region("fat.forearm", 0, 0.4f * heavy[1], 0);
        Region("fat.thigh", 0.4f * heavy[2], 0, 0.4f * heavy[2]);
        Region("fat.calf", 0, 0, 0.5f * heavy[2]);

        // three source faces, freely mixed; the body below the neck keeps their even mix
        float[] mix = [.. new[] { "face_a", "face_b", "face_c" }.Select(k => MathF.Pow(r.Unit(k), 3))];
        float sum = mix.Sum();
        for (int i = 0; i < 3; i++)
        {
            float share = sum < 0.001f ? 1 / 3f : mix[i] / sum;
            foreach ((string sex, float s) in new[] { ("female", 1 - male), ("male", male) })
                foreach ((string age, float a) in new[] { ("young", 1 - old), ("old", old) })
                    all.Add(new($"face.{sex}.{age}.{"abc"[i]}", s * a / 3, s * a / 3, s * a / 3, s * a * share));
        }
        all.Add(new("frame.female.ideal", 0.35f * (1 - male)));
        all.Add(new("frame.male.ideal", 0.35f * male));

        void Both(string shape, float value)
        {
            if (value != 0) all.Add(new(shape + (value < 0 ? "-" : "+"), Math.Abs(value)));
        }

        Both("shoulders", r.Centred("shoulders") * 0.75f);
        Both("vshape", r.Centred("shoulders") * 0.35f);
        Both("hips", r.Centred("hips") * 0.6f);
        Both("seat", r.Centred("hips") * 0.4f);
        Both("waist", r.Centred("waist") * 0.55f);
        float belly = r.Centred("belly");
        if (belly > 0 && torsoWeight < 0.3f) { belly *= torsoWeight / 0.3f; softened.Add("belly kept in line with the thin torso"); }
        Both("belly", belly * 0.8f);
        Both("legs", r.Centred("legs") * 0.5f);
        Both("head_fat", 0.45f * Math.Clamp(2 * weight[0] - 1, -0.5f, 1));
        Both("neck", r.Centred("neck") * 0.6f);
        all.Add(new("mouth_shut+", 0.5f));
        Both("hands", r.Centred("hands") * 0.45f);
        Both("feet", r.Centred("hands") * 0.3f);
        float bust = r.Centred("bust") * (bust0(male));
        all.Add(new(bust < 0 ? "bust.min" : "bust.max", Math.Abs(bust)));
        static float bust0(float male) => 0.62f * (1 - 0.8f * male);

        float[] wishes = [.. Face.Select(f => r.Centred(f.Key))];
        float strength = MathF.Sqrt(wishes.Sum(v => v * v));
        float ease = strength > FaceBudget ? FaceBudget / strength : 1;
        if (ease < 0.97f) softened.Add("many strong face choices, all eased a little");
        for (int i = 0; i < Face.Length; i++)
        {
            (_, float less, float more, (string Shape, float Share)[] shapes) = Face[i];
            foreach ((string shape, float share) in shapes) Both(shape, wishes[i] * ease * (wishes[i] < 0 ? less : more) * share);
        }
        // the same small set of differences for the same choice; every face has some
        int kind = r["uneven_kind"];
        float skew = r.Unit("uneven") * 0.55f;
        for (int i = 0; i < Uneven.Length; i++) Both(Uneven[i], skew * MathF.Sin(1.7f + kind * 2.3f + i * (1.9f + kind * 0.37f)));
        return all;
    }
}
