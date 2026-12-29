using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>The shaped body of one character, standing on the ground in the rest pose.</summary>
public sealed class ShapedBody
{
    public required Vector3[] Points { get; init; }
    public required float Height { get; init; }
    /// <summary>Centre (x, y, z) and radius of the left and the right eyeball.</summary>
    public required Vector4[] Eyes { get; init; }
    /// <summary>Which wishes were softened to keep the body believable; empty when nothing was.</summary>
    public required IReadOnlyList<string> Softened { get; init; }
}

/// <summary>
/// Turns a record into shape weights. The record keeps what the player asked for; the limits here keep combinations
/// believable: limbs may differ from the torso only so far, and many strong face choices share a common budget.
/// </summary>
public static class Shaper
{
    /// <summary>How far the choices of one page of the face, and of the whole face, may go together before all are eased.</summary>
    private const float PartBudget = 1.9f, FaceBudget = 4.2f;
    private const float LimbWeightGap = 0.3f, LimbMuscleGap = 0.42f;
    /// <summary>How much of the source's strongest and fullest builds the end of a slider takes.</summary>
    private const float FullMuscle = 1.7f, FullWeight = 1.0f;

    private static readonly string[] Uneven = ["skew_brow", "skew_eye", "skew_nose", "skew_mouth", "skew_jaw", "skew_cheek", "skew_ear"];

    public static ShapedBody Build(BodyData body, CharacterRecord record)
    {
        var softened = new List<string>();
        List<BodyData.Weight> weights = Weights(record, softened);
        Vector3[] at = body.Shape(weights);
        // the drawn head stands a little higher or lower than the old one that carries it
        float crown = Top(body, FaceShaper.Build(body, record, at).Points) - Extent(body, at).Top;
        (float floor, float top) = Extent(body, at);

        // height last: the tall and short shapes are linear, so the share that gives the wished height follows directly
        float target = Schema.Metres(record["height"]) - crown;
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
        float part = Math.Abs(change) < 1e-4f ? 0 : Math.Clamp((target - (top - floor)) / change, 0, 1.6f);
        (at, Vector4[] eyes) = FaceShaper.Build(body, record, body.Shape(Grown(part)));
        (floor, _) = Extent(body, at);
        for (int i = 0; i < at.Length; i++) at[i].Y -= floor;
        for (int e = 0; e < eyes.Length; e++) eyes[e].Y -= floor;
        return new ShapedBody { Points = at, Eyes = eyes, Height = Top(body, at), Softened = softened };
    }

    private static float Top(BodyData body, Vector3[] at) => body.SkinPoints.Max(i => at[i].Y);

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
        Dictionary<string, float> wishes = Wishes(r, softened);
        float Given(string key) => wishes[key];
        float male = r.Unit("body_type"), old = r.Unit("age");
        float torsoMuscle = r.Unit("torso_muscle"), torsoWeight = r.Unit("torso_weight");

        float Near(string key, string label, float centre, float gap)
        {
            float wish = r.Unit(key), kept = Math.Clamp(wish, centre - gap, centre + gap);
            if (Math.Abs(wish - kept) > 0.01f) softened.Add($"{label} kept closer to the torso");
            return kept;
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
        // single parts add their own wish to that of the whole limb
        float Own(string key, float limb, float reach) => Math.Clamp(limb + reach * Given(key), -1.5f, 1.5f);
        float[] strong = [.. muscle.Select(v => 2 * v - 1)], heavy = [.. weight.Select(v => 2 * v - 1)];
        // the shoulder belongs to the torso and to the arm, so its shape is given to both alike
        float shoulder = Own("shoulder_muscle", 0.5f * (strong[0] + strong[1]), 0.8f);
        Region("muscle.shoulder", 0.95f * shoulder, 0.95f * shoulder, 0);
        float upperArm = Own("upperarm_muscle", strong[1], 0.8f), chest = Own("chest_muscle", strong[0], 1), back = Own("back_muscle", strong[0], 0.9f);
        float thigh = Own("thigh_muscle", strong[2], 1), upperFat = Own("upperarm_weight", heavy[1], 1.1f), thighFat = Own("thigh_weight", heavy[2], 0.9f);
        Region("muscle.upperarm", 1.1f * upperArm, 1.1f * upperArm, 0);
        Region("muscle.forearm", 0, 0.9f * Own("forearm_muscle", strong[1], 1), 0);
        Region("muscle.chest", 0.6f * chest, 0.6f * chest, 0);
        Region("muscle.back", 0.8f * back, 0.8f * back, 0);
        Region("muscle.thigh", 0.7f * thigh, 0, 0.7f * thigh);
        Region("muscle.calf", 0, 0, 0.8f * Own("calf_muscle", strong[2], 0.8f));
        Region("fat.upperarm", 0.5f * upperFat, 0.5f * upperFat, 0);
        Region("fat.forearm", 0, 0.4f * Own("forearm_weight", heavy[1], 1.1f), 0);
        Region("fat.thigh", 0.4f * thighFat, 0, 0.4f * thighFat);
        Region("fat.calf", 0, 0, 0.5f * Own("calf_weight", heavy[2], 1));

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

        float belly = Given("belly");
        if (belly > 0 && torsoWeight < 0.3f) { belly *= torsoWeight / 0.3f; softened.Add("belly kept in line with the thin torso"); }
        Both("belly", belly * 0.8f);
        Both("head_fat", 0.45f * Math.Clamp(2 * weight[0] - 1, -0.5f, 1));
        float bust = Given("bust") * 0.62f * (1 - 0.8f * male);
        all.Add(new(bust < 0 ? "bust.min" : "bust.max", Math.Abs(bust)));

        void Go(Pull pull, float ease)
        {
            float left = Given(pull.Key), right = Schema.Fields[Schema.Index(pull.Key)].Right is { } other ? Given(other) : left;
            foreach ((string shape, float share) in pull.Shapes)
            {
                float Of(float wish) => wish * ease * (wish < 0 ? pull.Less : pull.More) * share;
                if (shape.EndsWith(".*")) { Side(shape[..^2], 'l', Of(left)); Side(shape[..^2], 'r', Of(right)); }
                else Both(shape, 0.5f * (Of(left) + Of(right)));
            }
        }
        void Side(string shape, char side, float value)
        {
            if (value != 0) all.Add(new($"{shape}.{side}{(value < 0 ? '-' : '+')}", Math.Abs(value)));
        }

        foreach (Pull pull in Pulls.Body) Go(pull, 1);
        // many strong choices on one page of the face, or on all of it, are eased together
        static float Strength(IEnumerable<float> wishes) => MathF.Sqrt(wishes.Sum(v => v * v));
        var pages = Pulls.Face.GroupBy(p => Schema.Fields[Schema.Index(p.Key)].Group).ToDictionary(g => g.Key, g => (Pulls: g.ToList(), Force: Strength(g.Select(p => Given(p.Key)))));
        float together = Strength(pages.Values.Select(p => Math.Min(p.Force, PartBudget)));
        foreach ((string page, (List<Pull> pulls, float force)) in pages)
        {
            float ease = Math.Min(1, PartBudget / Math.Max(force, 0.01f)) * Math.Min(1, FaceBudget / Math.Max(together, 0.01f));
            if (ease < 0.97f) softened.Add($"{page.ToLowerInvariant()}: many strong choices, all eased a little");
            foreach (Pull pull in pulls) Go(pull, ease);
        }
        // the same small set of differences for the same choice; every face has some
        int kind = r["uneven_kind"];
        float skew = r.Unit("uneven") * 0.55f;
        for (int i = 0; i < Uneven.Length; i++) Both(Uneven[i], skew * MathF.Sin(1.7f + kind * 2.3f + i * (1.9f + kind * 0.37f)));
        return all;
    }

    /// <summary>All centred wishes from -1 to 1, right sides worked out, with those that would meet in one place held apart.</summary>
    private static Dictionary<string, float> Wishes(CharacterRecord r, List<string> softened)
    {
        var wish = new Dictionary<string, float>();
        foreach (Field f in Schema.Fields.Where(f => f.Kind == FieldKind.Slider && !f.IsRight))
        {
            wish[f.Key] = r.Centred(f.Key);
            if (f.Right is { } right) wish[right] = (r.RightOf(f) - Schema.Middle) / (float)Schema.Middle;
        }
        var held = new List<string>();
        foreach (Clash c in Pulls.Clashes)
            foreach (bool side in new[] { false, true })
            {
                string Of(string key) => side && wish.ContainsKey(key + "_right") ? key + "_right" : key;
                (string one, string other) = (Of(c.One), Of(c.Other));
                if (side && one == c.One && other == c.Other) continue;
                float a = wish[one] * c.OneWay, b = wish[other] * c.OtherWay;
                if (a <= 0 || b <= 0 || a + b <= c.Most) continue;
                wish[one] *= c.Most / (a + b);
                wish[other] *= c.Most / (a + b);
                held.Add($"{Label(c.One)} and {Label(c.Other)} share one place");
            }
        softened.AddRange(held.Distinct());
        return wish;
        static string Label(string key) => Schema.Fields[Schema.Index(key)].Label.ToLowerInvariant();
    }
}
