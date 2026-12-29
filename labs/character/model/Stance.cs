namespace MAO.CharacterLab.Model;

/// <summary>How one arm hangs: metres to the side and forward for every metre down, how far the elbow bends, how the forearm rolls and the
/// wrist drops (degrees), and how closed the hand is (1 = at rest).</summary>
public readonly record struct ArmHang(float Out, float Forward, float Elbow, float Roll, float Wrist, float Curl);

/// <summary>
/// A relaxed way of standing with the weight on one leg, written for the weight on the left one. Angles are degrees, lengths are shares of the
/// leg, so that it fits every body. "Free" is the leg that only rests.
/// </summary>
public sealed record Stance(string Name, bool WeightRight, float Shift, float List, float Twist, float ChestList, float ChestTwist, float HeadTurn, float HeadTilt,
    float FootApart, float FreeForward, float FreeOut, float FreeYaw, float BearYaw, ArmHang Bear, ArmHang Free)
{
    public static readonly IReadOnlyList<Stance> All =
    [
        new("at ease", false, 0.052f, 3.6f, 4, -2.6f, -3, -7, 1.5f, 0.115f, 0.10f, 0.035f, 17, 5,
            new(0.02f, -0.05f, 11, 22, 6, 0.72f), new(0.05f, -0.02f, 17, 30, 8, 0.9f)),
        new("half a step", true, 0.040f, 2.6f, 9, -1.8f, -5, 9, -2.0f, 0.100f, 0.20f, 0.005f, 9, 7,
            new(0.03f, -0.10f, 14, 18, 5, 0.86f), new(0.03f, 0.04f, 22, 34, 10, 0.76f)),
        new("feet apart", false, 0.026f, 1.6f, -3, -0.9f, 1, 5, 1.0f, 0.165f, 0.03f, 0.030f, 20, 13,
            new(0.05f, -0.03f, 14, 34, 9, 1.08f), new(0.04f, -0.07f, 9, 24, 5, 0.83f)),
    ];

    /// <summary>How the dress forms stand while their clothes are made: even, so that the clothes suit every stance,
    /// and with room between arm and side.</summary>
    public static readonly Stance Fitting = new("fitting", false, 0.008f, 0.8f, 0, -0.6f, 0, 0, 0, 0.130f, 0.02f, 0.01f, 9, 8,
        new(0.24f, 0.00f, 12, 18, 6, 0.8f), new(0.24f, 0.00f, 14, 18, 6, 0.8f));
}
