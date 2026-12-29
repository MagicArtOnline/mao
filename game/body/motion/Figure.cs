using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// One arm of a pose. Places and directions are written for either side alike: x points away from the body, y up, z forward.
/// </summary>
public struct Arm
{
    /// <summary>The wrist, from the shoulder, in arm lengths.</summary>
    public Vector3 Hand;
    /// <summary>The way the elbow points.</summary>
    public Vector3 Elbow;
    /// <summary>Where fingers and palm point; counts as far as Held says. At 0 the hand simply continues the forearm.</summary>
    public Vector3 Fingers, Palm;
    public float Held;
    /// <summary>0: Hand, Elbow, Fingers and Palm turn with the chest. 1: they keep the axes of the whole figure, as an aimed hand must.</summary>
    public float Level;
    /// <summary>0 open, 1 a loose hanging hand, 2.5 closed; and how far the fingers stand apart, 0..1.</summary>
    public float Curl, Spread;
    /// <summary>Degrees the shoulder goes up and forward.</summary>
    public float Raise, Forward;

    public static Arm Mix(in Arm a, in Arm b, float t)
    {
        (Vector3 fingers, Vector3 palm) = Turns.Between((a.Fingers, a.Palm), (b.Fingers, b.Palm), t);
        return new Arm
        {
            Hand = a.Hand.Lerp(b.Hand, t), Elbow = Turns.Swing(a.Elbow, b.Elbow, t), Fingers = fingers, Palm = palm,
            Held = Mathf.Lerp(a.Held, b.Held, t), Level = Mathf.Lerp(a.Level, b.Level, t), Curl = Mathf.Lerp(a.Curl, b.Curl, t),
            Spread = Mathf.Lerp(a.Spread, b.Spread, t), Raise = Mathf.Lerp(a.Raise, b.Raise, t), Forward = Mathf.Lerp(a.Forward, b.Forward, t),
        };
    }
}

/// <summary>One leg of a pose; x points away from the body.</summary>
public struct Leg
{
    /// <summary>The ankle, from where it is when the body stands straight, in leg lengths, in the axes of the figure.</summary>
    public Vector3 Foot;
    /// <summary>The way the knee points.</summary>
    public Vector3 Knee;
    /// <summary>The foot's own turn in degrees: heel up, toes outward, inner edge up; and how far the toes bend back while the heel is up.</summary>
    public float Pitch, Yaw, Roll, Toes;
    /// <summary>What the sole stands on.</summary>
    public Vector3 Ground;

    public static Leg Mix(in Leg a, in Leg b, float t) => new()
    {
        Foot = a.Foot.Lerp(b.Foot, t), Knee = Turns.Swing(a.Knee, b.Knee, t), Ground = a.Ground.Lerp(b.Ground, t),
        Pitch = Mathf.Lerp(a.Pitch, b.Pitch, t), Yaw = Mathf.Lerp(a.Yaw, b.Yaw, t), Roll = Mathf.Lerp(a.Roll, b.Roll, t), Toes = Mathf.Lerp(a.Toes, b.Toes, t),
    };
}

/// <summary>
/// A whole pose as a few plain wishes: where hips, hands and feet are and how the trunk bends. Poses are mixed here, before any joint is
/// worked out, so a mix of two good poses is a good pose. Rig.cs turns it into bones, for any body. Turns are degrees about x (forward),
/// y (to the left) and z (left side up); the figure looks along +z.
/// </summary>
public struct Figure
{
    /// <summary>The hips from where they stand, in leg lengths.</summary>
    public Vector3 Shift;
    /// <summary>Hips and head turn in the axes of the figure, the chest from the hips.</summary>
    public Vector3 Hips, Chest, Head;
    /// <summary>The eyes from the head.</summary>
    public Vector3 Eyes;
    public Arm LeftArm, RightArm;
    public Leg LeftLeg, RightLeg;

    public static Figure Mix(in Figure a, in Figure b, float t)
    {
        if (t <= 0) return a;
        if (t >= 1) return b;
        return new Figure
        {
            Shift = a.Shift.Lerp(b.Shift, t), Hips = a.Hips.Lerp(b.Hips, t), Chest = a.Chest.Lerp(b.Chest, t), Head = a.Head.Lerp(b.Head, t),
            Eyes = a.Eyes.Lerp(b.Eyes, t),
            LeftArm = Arm.Mix(a.LeftArm, b.LeftArm, t), RightArm = Arm.Mix(a.RightArm, b.RightArm, t),
            LeftLeg = Leg.Mix(a.LeftLeg, b.LeftLeg, t), RightLeg = Leg.Mix(a.RightLeg, b.RightLeg, t),
        };
    }

    public void SetArms(in Arm arm) => (LeftArm, RightArm) = (arm, arm);

    public void SetLegs(in Leg leg) => (LeftLeg, RightLeg) = (leg, leg);

    /// <summary>The same pose with left and right exchanged.</summary>
    public readonly Figure Mirrored() => new()
    {
        Shift = Shift with { X = -Shift.X }, Hips = Turned(Hips), Chest = Turned(Chest), Head = Turned(Head), Eyes = Turned(Eyes),
        LeftArm = RightArm, RightArm = LeftArm, LeftLeg = RightLeg, RightLeg = LeftLeg,
    };

    private static Vector3 Turned(Vector3 degrees) => new(degrees.X, -degrees.Y, -degrees.Z);
}
