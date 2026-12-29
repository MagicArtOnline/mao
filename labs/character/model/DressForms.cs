using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// The bodies clothes are made on (tools/dressing). A person's clothes are a mix of those made on the most similar forms, so every garment
/// brings its own folds for a thin, a full and a strong body. Forms are only added at the end: the baked clothes name them by place.
/// </summary>
public static class DressForms
{
    public static readonly IReadOnlyList<(string Name, string Changes)> All =
    [
        ("feminine", "body_type:15 torso_weight:90 arm_weight:90 leg_weight:90"),
        ("masculine", "body_type:185 torso_weight:90 arm_weight:90 leg_weight:90"),
        ("thin", "body_type:90 torso_weight:10 arm_weight:10 leg_weight:10 torso_muscle:50 arm_muscle:50 leg_muscle:50"),
        ("feminine full", "body_type:15 torso_weight:190 arm_weight:180 leg_weight:185 bust:140 belly:120"),
        ("masculine full", "body_type:185 torso_weight:190 arm_weight:180 leg_weight:180 belly:150"),
        ("strong", "body_type:190 torso_muscle:190 arm_muscle:185 leg_muscle:180 torso_weight:80 arm_weight:80 leg_weight:80"),
    ];

    /// <summary>All forms have about this height, in metres.</summary>
    public const float Height = 1.72f;

    /// <summary>How sharply the most similar forms win.</summary>
    private const float Sharpness = 5.5f;

    public static CharacterRecord Record(int form)
    {
        var record = new CharacterRecord();
        foreach (string pair in All[form].Changes.Split(' ')) record[pair.Split(':')[0]] = int.Parse(pair.Split(':')[1], System.Globalization.CultureInfo.InvariantCulture);
        return record;
    }

    /// <summary>What two bodies are compared by: half widths and depths of the cloth surface at set places, as shares of the height.</summary>
    public static float[] Measure(BodyData body, ShapedBody shaped)
    {
        // height on the average body, and whether width (0) or the depth in front (1) or behind (-1) is taken
        (float Y, int Way)[] places = [(0.44f, 0), (0.42f, 1), (0.36f, 0), (0.36f, 1), (0.28f, 1), (0.20f, 0), (0.20f, 1), (0.12f, 1), (0.02f, 0), (0.0f, -1), (-0.16f, 0), (-0.50f, -1)];
        var plan = new BodyPlan(body);
        var most = new float[places.Length + 1];
        Array.Fill(most, float.MinValue);
        Vector3 pelvis = shaped.Points[body.Joint("pelvis")];
        for (int i = body.ClothFirst; i < body.ClothFirst + body.ClothCount; i++)
        {
            Vector3 home = body.Reference[i];
            float arm = plan.Arm(home);
            if (arm > 0.12f && arm < 0.17f) most[^1] = Math.Max(most[^1], (shaped.Points[i] - plan.ArmAxis(home) - (shaped.Points[body.Joint("upperarm_l")] - plan.Shoulder)).Z);
            if (arm > 0) continue;
            for (int k = 0; k < places.Length; k++)
                if (Math.Abs(home.Y - places[k].Y) < 0.02f) most[k] = Math.Max(most[k], places[k].Way == 0 ? shaped.Points[i].X : places[k].Way * (shaped.Points[i].Z - pelvis.Z));
        }
        return [.. most.Select(v => v / shaped.Height)];
    }

    /// <summary>The share of each form in the clothes of a body with these measures; together 1.</summary>
    public static float[] Shares(float[] measure, IReadOnlyList<float[]> forms)
    {
        float[] far = [.. forms.Select(f => MathF.Sqrt(f.Zip(measure, (a, b) => (a - b) * (a - b)).Sum()))];
        float near = far.Min() + 0.004f;
        float[] share = [.. far.Select(d => MathF.Pow(near / (d + 0.004f), Sharpness))];
        float sum = share.Sum();
        return [.. share.Select(s => s / sum)];
    }
}
