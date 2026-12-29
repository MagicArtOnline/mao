using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// Every pose that is held or played, each a function that returns a Figure. Numbers are body measures (see Figure.cs) and were set by eye
/// on pictures; change them freely, nothing else depends on them. Walking and running are in Gait.cs, because feet know the ground.
/// </summary>
public static class Poses
{
    private static readonly Vector3 Up = Vector3.Up, Ahead = Vector3.Back;

    private static Leg Straight => new() { Knee = new Vector3(0.15f, 0, 1), Yaw = 8, Ground = Up };

    /// <summary>An arm that hangs by its own weight. hang is how far the clothes and the build keep it from the body.</summary>
    public static Arm Hanging(float hang) => new()
    {
        Hand = new Vector3(hang, -0.93f, 0.05f), Elbow = new Vector3(0.35f, 0, -1), Fingers = new Vector3(-0.05f, -1, 0.12f), Palm = new Vector3(-1, 0, -0.25f),
        Held = 0.8f, Curl = 1,
    };

    /// <summary>Standing at ease: weight on one leg and slowly changing, the breath in chest and shoulders.</summary>
    public static Figure Idle(float hang, float time, float breath)
    {
        float sway = Mathf.Sin(time * 0.42f), drift = Mathf.Sin(time * 0.27f + 1);
        var f = new Figure
        {
            Shift = new Vector3(0.022f * sway, -0.012f + 0.003f * breath, 0),
            Hips = new Vector3(0, 2 * drift, -1.6f * sway),
            Chest = new Vector3(1.5f - 1.8f * breath, -2.5f * drift, 2.2f * sway),
            Head = new Vector3(0, 1.5f * drift, 0),
        };
        Arm arm = Hanging(hang);
        arm.Raise = 1.6f * breath;
        arm.Hand += new Vector3(0.012f * breath, 0.008f * breath, 0.012f * drift);
        f.SetArms(arm);
        f.RightArm.Hand.Z += 0.03f;
        f.SetLegs(Straight);
        return f;
    }

    /// <summary>Off the ground and rising: one knee drives up, the arms follow.</summary>
    public static Figure Rising(float hang)
    {
        var f = new Figure { Hips = new Vector3(6, 0, 0), Chest = new Vector3(-4, 6, 0), Head = new Vector3(-4, 0, 0) };
        Arm arm = Hanging(hang);
        arm.Hand = new Vector3(0.42f, -0.62f, 0.34f);
        arm.Elbow = new Vector3(0.7f, -0.3f, -0.8f);
        arm.Held = 0.2f;
        arm.Raise = 7;
        f.SetArms(arm);
        f.LeftArm.Hand = new Vector3(0.50f, -0.62f, -0.12f);
        Leg lead = Straight, trail = Straight;
        (lead.Foot, lead.Pitch) = (new Vector3(0.02f, 0.40f, 0.12f), 22);
        (trail.Foot, trail.Pitch, trail.Toes) = (new Vector3(0, 0.06f, -0.26f), 52, 12);
        (f.LeftLeg, f.RightLeg) = (lead, trail);
        return f;
    }

    /// <summary>Coming down: arms out for balance, legs under the body and already a little bent for the ground.</summary>
    public static Figure Falling(float hang, float time)
    {
        float wave = Mathf.Sin(time * 5);
        var f = new Figure { Hips = new Vector3(4, 0, 0), Chest = new Vector3(5, 0, 0), Head = new Vector3(12, 0, 0) };
        Arm arm = Hanging(hang);
        arm.Hand = new Vector3(0.72f, -0.36f + 0.03f * wave, 0.14f);
        arm.Elbow = new Vector3(0.2f, -0.7f, -0.8f);
        (arm.Fingers, arm.Palm, arm.Held) = (new Vector3(0.8f, -0.1f, 0.5f), new Vector3(0, -1, 0.1f), 0.7f);
        (arm.Raise, arm.Curl, arm.Spread) = (10, 0.5f, 0.6f);
        f.SetArms(arm);
        f.LeftArm.Hand.Y -= 0.06f * wave;
        Leg leg = Straight;
        (leg.Foot, leg.Pitch) = (new Vector3(0.05f, 0.15f, 0.08f), 14);
        f.SetLegs(leg);
        f.RightLeg.Foot = new Vector3(0.05f, 0.10f, -0.08f);
        f.RightLeg.Pitch = 26;
        return f;
    }

    /// <summary>Hanging in the air by nothing but magic: loose, upright, the feet pointing down.</summary>
    public static Figure Hover(float hang, float time, float breath)
    {
        float bob = Mathf.Sin(time * 1.5f), slow = Mathf.Sin(time * 0.8f);
        var f = new Figure
        {
            Shift = new Vector3(0, 0.03f + 0.022f * bob, 0), Hips = new Vector3(-3, 0, 0), Chest = new Vector3(4 - 1.5f * breath, 2 * slow, 0),
            Head = new Vector3(2, 0, 0),
        };
        Arm arm = Hanging(hang);
        arm.Hand = new Vector3(0.44f, -0.74f - 0.02f * bob, 0.14f);
        arm.Elbow = new Vector3(0.6f, -0.1f, -0.9f);
        (arm.Fingers, arm.Palm, arm.Held) = (new Vector3(0.35f, -0.65f, 0.6f), new Vector3(-0.15f, -1, -0.3f), 0.8f);
        (arm.Curl, arm.Spread, arm.Raise) = (0.5f, 0.5f, 3);
        f.SetArms(arm);
        Leg straight = Straight, bent = Straight;
        (straight.Foot, straight.Pitch, straight.Yaw) = (new Vector3(-0.02f, 0.04f - 0.01f * slow, 0), 42, 4);
        (bent.Foot, bent.Pitch, bent.Yaw) = (new Vector3(0.01f, 0.24f + 0.015f * slow, -0.12f), 58, 10);
        bent.Knee = new Vector3(0.25f, 0, 1);
        (f.LeftLeg, f.RightLeg) = (straight, bent);
        return f;
    }

    /// <summary>Flying somewhere. The whole figure is tilted by Motion.cs; here it is long and narrow, arms back along the body.</summary>
    public static Figure Glide(float hang, float time)
    {
        float wave = Mathf.Sin(time * 3.1f);
        var f = new Figure { Hips = new Vector3(4, 0, 0), Chest = new Vector3(-12, 0, 0) };
        Arm arm = Hanging(hang);
        arm.Hand = new Vector3(0.36f, -0.88f, -0.20f + 0.012f * wave);
        arm.Elbow = new Vector3(0.8f, 0, -0.6f);
        (arm.Fingers, arm.Palm, arm.Held) = (new Vector3(0.18f, -1, -0.1f), new Vector3(-0.5f, 0, 1), 0.8f);
        (arm.Curl, arm.Spread) = (0.35f, 0.25f);
        f.SetArms(arm);
        Leg leg = Straight;
        (leg.Foot, leg.Pitch, leg.Yaw) = (new Vector3(-0.05f, 0.02f, -0.12f + 0.015f * wave), 68, 3);
        f.SetLegs(leg);
        f.RightLeg.Foot = new Vector3(-0.03f, 0.10f, -0.24f - 0.015f * wave);
        f.RightLeg.Pitch = 76;
        return f;
    }

    /// <summary>Cross-legged on the ground, hands open on the knees; breath 0..1 lifts chest, shoulders and hands.</summary>
    public static Figure Seated(float hipHeight, float legLength, float breath)
    {
        var f = new Figure
        {
            Shift = new Vector3(0, -(hipHeight - 0.13f) / legLength + 0.004f * breath, -0.06f),
            Hips = new Vector3(-4, 0, 0), Chest = new Vector3(6 - 5.5f * breath, 0, 0), Head = new Vector3(7 - 4 * breath, 0, 0),
        };
        var arm = new Arm
        {
            Hand = new Vector3(0.36f, -0.70f + 0.012f * breath, 0.42f), Elbow = new Vector3(0.75f, -0.5f, -0.6f),
            Fingers = new Vector3(0.25f, 0.05f, 1), Palm = new Vector3(-0.15f, 1, -0.05f), Held = 1, Level = 0.6f, Curl = 0.9f, Spread = 0.2f, Raise = 4 * breath,
        };
        f.SetArms(arm);
        var leg = new Leg { Foot = new Vector3(-0.20f, 0.0f, 0.27f), Knee = new Vector3(1, 0.30f, 0.35f), Pitch = 30, Yaw = 62, Roll = 38, Ground = Up };
        f.SetLegs(leg);
        f.RightLeg.Foot = new Vector3(-0.16f, 0.0f, 0.45f);
        return f;
    }

    // ------------------------------------------------------------------ what the upper body does over any of the above

    /// <summary>One open hand towards the target. at is 0 while the arm is drawn in, 1 when it is out.</summary>
    public static Figure Heat(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        f.Chest += new Vector3(3 * at, 16 * at - 6 * (1 - at), 0);
        f.Shift += new Vector3(0, -0.02f * at, 0.03f * at);
        f.RightArm = Pointing(aim, 0.52f + 0.36f * at, 0.04f);
        (f.RightArm.Forward, f.RightArm.Raise) = (12 * at, 5);
        f.LeftArm = Arm.Mix(under.LeftArm, Guard, 0.55f);
        return f;
    }

    /// <summary>Both palms, with the weight of the body behind them.</summary>
    public static Figure Push(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        f.Chest += new Vector3(-5 + 13 * at, 0, 0);
        f.Hips += new Vector3(5 * at, 0, 0);
        f.Shift += new Vector3(0, -0.05f * at, 0.07f * at - 0.03f * (1 - at));
        f.SetArms(Pointing(aim, 0.46f + 0.40f * at, -0.10f));
        f.LeftArm.Forward = f.RightArm.Forward = 14 * at;
        return f;
    }

    /// <summary>A hand held out over the thing that is looked at, feeling its warmth, and the head bent to it.</summary>
    public static Figure Closely(in Figure under, Vector3 aim)
    {
        Figure f = under;
        f.Hips += new Vector3(7, 0, 0);
        f.Chest += new Vector3(9, 8, 0);
        f.Head += new Vector3(6, 0, -5);
        f.RightArm = Pointing(aim, 0.66f, 0.02f);
        f.RightArm.Fingers = aim + Up * 0.25f;
        f.RightArm.Palm = (Up * -1 + aim * 0.35f).Normalized();
        (f.RightArm.Curl, f.RightArm.Spread) = (0.6f, 0.5f);
        f.LeftArm = Arm.Mix(under.LeftArm, Guard, 0.35f);
        return f;
    }

    /// <summary>Digging by hand and magic: down into the ground, then up and out with an open palm. at runs 0..1 through it.</summary>
    public static Figure Scoop(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        float down = Turns.Ease(0, 0.3f, at) * Turns.Ease(0.85f, 0.4f, at), up = Turns.Ease(0.35f, 0.7f, at);
        f.Hips += new Vector3(12 * down, 0, 0);
        f.Chest += new Vector3(16 * down - 4 * up, 18 * down - 10 * up, 0);
        f.Shift += new Vector3(0, -0.10f * down, 0.02f * down);
        Vector3 low = aim * 0.62f + new Vector3(0, -0.42f, 0), high = aim * 0.55f + new Vector3(0.12f, 0.12f, 0);
        f.RightArm = Pointing(aim, 0.7f, 0);
        f.RightArm.Hand = low.Lerp(high, up);
        f.RightArm.Palm = new Vector3(-0.2f, -0.2f, 0.9f).Lerp(new Vector3(-0.1f, 1, 0.1f), up);
        f.RightArm.Fingers = new Vector3(0, -0.8f, 0.6f).Lerp(new Vector3(0.1f, 0.35f, 1), up);
        f.RightArm.Curl = 1.1f;
        f.LeftArm = Arm.Mix(under.LeftArm, Guard, 0.6f);
        return f;
    }

    /// <summary>Putting ground back: both palms from the chest down onto the place.</summary>
    public static Figure Press(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        float down = Turns.Ease(0.1f, 0.5f, at);
        f.Hips += new Vector3(9 * down, 0, 0);
        f.Chest += new Vector3(12 * down, 0, 0);
        f.Shift += new Vector3(0, -0.09f * down, 0.02f * down);
        Arm arm = Pointing(aim, 0.6f, -0.08f);
        arm.Hand = new Vector3(-0.08f, 0.05f, 0.5f).Lerp(aim * 0.62f + new Vector3(-0.05f, -0.35f, 0), down);
        (arm.Palm, arm.Fingers) = (new Vector3(0, -1, 0.35f), new Vector3(-0.1f, 0.25f, 1));
        f.SetArms(arm);
        return f;
    }

    /// <summary>The other arm while one works: bent and ready, not forgotten.</summary>
    private static readonly Arm Guard = new()
    {
        Hand = new Vector3(0.20f, -0.52f, 0.34f), Elbow = new Vector3(0.5f, -0.4f, -1), Fingers = new Vector3(-0.35f, -0.15f, 1), Palm = new Vector3(-0.6f, -0.8f, 0),
        Held = 0.8f, Curl = 0.9f,
    };

    /// <summary>A hand held out along the aim, palm to the target, fingers up.</summary>
    private static Arm Pointing(Vector3 aim, float far, float aside) => new()
    {
        Hand = aim * far + new Vector3(aside, 0, 0), Elbow = new Vector3(0.55f, -1, -0.2f), Palm = aim, Fingers = (Up - aim * aim.Dot(Up) + Ahead * 0.05f).Normalized() - aim * 0.12f,
        Held = 1, Level = 1, Curl = 0.25f, Spread = 0.8f,
    };
}
