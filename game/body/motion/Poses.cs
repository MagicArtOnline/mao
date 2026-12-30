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
        Hand = new Vector3(hang, -0.955f, 0.05f), Elbow = new Vector3(0.18f, 0, -1), Fingers = new Vector3(-0.05f, -1, 0.12f), Palm = new Vector3(-1, 0, -0.25f),
        Held = 0.8f, Curl = 1.3f,
    };

    /// <summary>Standing at ease: the weight on the left leg, the hip out over it, the right leg free; the breath runs up through chest, shoulders and hands.</summary>
    public static Figure Idle(float hang, float time, float breath)
    {
        float sway = Mathf.Sin(time * 0.62f), drift = Mathf.Sin(time * 0.37f + 1);
        var f = new Figure
        {
            Shift = new Vector3(0.050f + 0.014f * sway, 0.004f * breath, -0.012f),
            Hips = new Vector3(-2, -5 + 1.5f * drift, 3.4f + 0.8f * sway),
            Chest = new Vector3(-1 - 3.4f * breath, 7 - 2.5f * drift, -5.4f - 1.4f * sway),
            Head = new Vector3(-1 - 1.2f * breath, 1.5f * drift, 1.5f),
        };
        Arm arm = Hanging(hang);
        arm.Raise = 3.2f * breath;
        arm.Hand += new Vector3(0.02f * breath, 0.016f * breath, 0.014f * drift);
        f.SetArms(arm);
        f.RightArm.Hand += new Vector3(0.03f, 0.035f, 0.06f);
        f.LeftArm.Hand.Z -= 0.02f;
        f.SetLegs(Straight);
        return f;
    }

    /// <summary>A rare moment of standing: he turns up a palm, opens the hand and closes it, as if to see what is left in it. at runs 0..1.</summary>
    public static Figure LookAtHand(in Figure under, float at)
    {
        Figure f = under;
        float close = Turns.Ease(0.36f, 0.46f, at) * Turns.Ease(0.66f, 0.56f, at) + Turns.Ease(0.78f, 0.86f, at);
        f.Head += new Vector3(24, -13, -5);
        f.Chest += new Vector3(4, -5, 0);
        f.RightArm = new Arm
        {
            Hand = new Vector3(0.0f, -0.36f + 0.02f * close, 0.50f), Elbow = new Vector3(0.45f, -1, -0.3f), Fingers = new Vector3(-0.35f, 0.42f, 0.9f), Palm = new Vector3(-0.1f, 0.9f, -0.45f),
            Held = 1, Curl = 0.35f + 2.1f * close, Spread = 0.55f * (1 - close), Raise = 2,
        };
        return f;
    }

    /// <summary>The other one: a hand goes to the shoulder, the shoulder rolls and the neck stretches away from it. at runs 0..1.</summary>
    public static Figure RollShoulder(in Figure under, float at)
    {
        Figure f = under;
        float roll = Mathf.Sin(Mathf.Tau * 1.5f * Turns.Ease(0.2f, 0.85f, at));
        f.Chest += new Vector3(-4 - 3 * roll, 6 * roll, 2);
        f.Head += new Vector3(4 - 6 * roll, -12, -13);
        f.RightArm = new Arm
        {
            Hand = new Vector3(-0.42f, 0.02f, 0.24f), Elbow = new Vector3(0.35f, -0.7f, 0.7f), Fingers = new Vector3(-0.8f, 0.45f, -0.35f), Palm = new Vector3(-0.2f, -0.75f, -0.6f),
            Held = 1, Curl = 0.9f, Spread = 0.2f, Raise = 6, Forward = 12,
        };
        f.LeftArm.Raise += 10 + 9 * roll;
        f.LeftArm.Forward += 8 * Mathf.Cos(Mathf.Tau * 1.5f * at);
        return f;
    }

    /// <summary>What an arm does with a thing in its hand: a lantern is held up to give light, a tool is carried at the thigh, its head forward and low. swing: the arm's share of the walk.</summary>
    public static Arm Holding(bool lantern, float swing) => lantern
        ? new Arm
        {
            Hand = new Vector3(0.26f, -0.20f + 0.02f * swing, 0.56f + 0.03f * swing), Elbow = new Vector3(0.5f, -1, -0.2f), Fingers = new Vector3(-0.35f, -0.1f, 1), Palm = new Vector3(-0.5f, -0.9f, 0),
            Held = 1, Level = 0.5f, Curl = 2.5f, Raise = 4,
        }
        : new Arm
        {
            Hand = new Vector3(0.22f, -0.90f, 0.12f + 0.20f * swing), Elbow = new Vector3(0.5f, -0.1f, -1), Fingers = new Vector3(0, -0.95f, -0.32f), Palm = new Vector3(-1, 0, 0),
            Held = 0.9f, Curl = 2.4f,
        };

    /// <summary>Off the ground and rising: the left knee drives up and the right arm with it, the other leg stretches back. run 0..1: how fast it goes.</summary>
    public static Figure Rising(float hang, float run)
    {
        var f = new Figure { Hips = new Vector3(2 + 8 * run, 10 * run, 0), Chest = new Vector3(-9, -16 - 8 * run, 0), Head = new Vector3(-6, 0, 0) };
        Arm up = Hanging(hang), back = Hanging(hang);
        (up.Hand, up.Elbow, up.Fingers, up.Palm) = (new Vector3(0.30f, 0.02f, 0.60f), new Vector3(0.6f, -1, 0), new Vector3(-0.1f, 0.8f, 0.6f), new Vector3(-1, 0, 0.2f));
        (up.Held, up.Raise, up.Curl) = (0.6f, 14, 1.2f);
        (back.Hand, back.Elbow, back.Held, back.Raise, back.Curl) = (new Vector3(0.52f, -0.55f, -0.42f), new Vector3(0.5f, 0.2f, -1), 0.2f, 6, 1.2f);
        (f.RightArm, f.LeftArm) = (up, back);
        Leg lead = Straight, trail = Straight;
        (lead.Foot, lead.Pitch) = (new Vector3(0.02f, 0.40f + 0.08f * run, 0.10f + 0.18f * run), 18);
        (trail.Foot, trail.Pitch, trail.Toes) = (new Vector3(0, 0.05f + 0.07f * run, -0.16f - 0.36f * run), 58, 14);
        (f.LeftLeg, f.RightLeg) = (lead, trail);
        return f;
    }

    /// <summary>The top of a jump: gathered, weightless, both knees up and the arms open.</summary>
    public static Figure Floating(float hang, float run)
    {
        var f = new Figure { Shift = new Vector3(0, 0.04f, 0), Hips = new Vector3(9, 6 * run, 0), Chest = new Vector3(5, -8, 0), Head = new Vector3(2, 0, 0) };
        Arm arm = Hanging(hang);
        (arm.Hand, arm.Elbow) = (new Vector3(0.74f, -0.22f, 0.16f), new Vector3(0.2f, -0.8f, -0.7f));
        (arm.Fingers, arm.Palm, arm.Held) = (new Vector3(0.8f, 0.05f, 0.5f), new Vector3(0, -1, 0.1f), 0.6f);
        (arm.Raise, arm.Curl, arm.Spread) = (12, 0.6f, 0.5f);
        f.SetArms(arm);
        f.LeftArm.Hand = new Vector3(0.66f, -0.38f, -0.26f);
        Leg lead = Straight, trail = Straight;
        (lead.Foot, lead.Pitch) = (new Vector3(0.05f, 0.38f, 0.16f + 0.08f * run), 20);
        (trail.Foot, trail.Pitch) = (new Vector3(0.05f, 0.30f, -0.22f - 0.12f * run), 62);
        (f.LeftLeg, f.RightLeg) = (lead, trail);
        return f;
    }

    /// <summary>Coming down: arms high for balance, one leg reaching for the ground. far 0..1: a long fall, the body spread against the wind.</summary>
    public static Figure Falling(float hang, float time, float far)
    {
        float wave = Mathf.Sin(time * 11), slow = Mathf.Sin(time * 6.1f);
        var f = new Figure
        {
            Hips = new Vector3(7 + 16 * far, 0, 3 * slow * far), Chest = new Vector3(2 - 12 * far, 6 + 4 * slow * far, 0), Head = new Vector3(14, 0, 0),
        };
        Arm arm = Hanging(hang);
        (arm.Hand, arm.Elbow) = (new Vector3(0.72f, -0.02f + 0.16f * far + 0.035f * wave, 0.06f - 0.20f * far), new Vector3(0.2f, -0.8f, -0.6f));
        (arm.Fingers, arm.Palm, arm.Held) = (new Vector3(0.7f, 0.5f, 0.2f), new Vector3(0.1f, -0.8f, 0.6f), 0.6f);
        (arm.Raise, arm.Curl, arm.Spread) = (18, 0.5f, 0.7f);
        f.SetArms(arm);
        f.LeftArm.Hand += new Vector3(0, -0.16f - 0.07f * wave, -0.10f);
        Leg reach = Straight, back = Straight;
        (reach.Foot, reach.Pitch) = (new Vector3(0.05f + 0.10f * far, 0.12f + 0.10f * far, 0.13f), 4 + 20 * far);
        (back.Foot, back.Pitch) = (new Vector3(0.06f + 0.12f * far, 0.24f + 0.03f * slow * far, -0.20f - 0.12f * far), 46);
        (f.LeftLeg, f.RightLeg) = (reach, back);
        return f;
    }

    /// <summary>A hard landing taken low: hips far down, one hand on the ground, the other arm thrown back. The feet stay where they are.</summary>
    public static Figure Crouched(in Figure under)
    {
        Figure f = under;
        (f.Shift, f.Hips, f.Chest, f.Head) = (new Vector3(0, -0.50f, -0.10f), new Vector3(34, 12, 0), new Vector3(20, 14, 0), new Vector3(16, 0, 0));
        f.RightArm = new Arm
        {
            Hand = new Vector3(0.04f, -0.92f, 0.30f), Elbow = new Vector3(0.8f, 0.1f, -0.5f), Fingers = new Vector3(-0.1f, -0.75f, 0.7f), Palm = new Vector3(0, -0.6f, -0.8f),
            Held = 0.9f, Level = 1, Curl = 0.4f, Spread = 0.9f, Forward = 14,
        };
        f.LeftArm = new Arm { Hand = new Vector3(0.62f, -0.16f, -0.52f), Elbow = new Vector3(0.4f, 0.6f, -0.6f), Held = 0, Level = 0.7f, Curl = 1.4f, Raise = 6 };
        return f;
    }

    /// <summary>Half way between standing and sitting: low over crossing legs, the hands ready for the ground.</summary>
    public static Figure Lowering(float hipHeight, float legLength)
    {
        var f = new Figure { Shift = new Vector3(0, -0.52f, -0.12f), Hips = new Vector3(30, 0, 0), Chest = new Vector3(14, 0, 0), Head = new Vector3(14, 0, 0) };
        f.SetArms(new Arm
        {
            Hand = new Vector3(0.30f, -0.62f, 0.42f), Elbow = new Vector3(0.8f, -0.3f, -0.6f), Fingers = new Vector3(-0.1f, -0.4f, 1), Palm = new Vector3(-0.3f, -1, 0),
            Held = 0.8f, Level = 0.6f, Curl = 0.8f,
        });
        f.LeftLeg = new Leg { Foot = new Vector3(-0.12f, 0.01f, 0.04f), Knee = new Vector3(0.7f, 0, 0.8f), Pitch = 22, Yaw = 34, Ground = Up };
        f.RightLeg = new Leg { Foot = new Vector3(-0.16f, 0.02f, 0.30f), Knee = new Vector3(0.8f, 0, 0.7f), Pitch = 6, Yaw = 40, Roll = 10, Ground = Up };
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
        arm.Hand = new Vector3(0.30f, -0.84f - 0.02f * bob, 0.12f);
        arm.Elbow = new Vector3(0.35f, -0.1f, -1);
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
        var leg = new Leg { Foot = new Vector3(-0.20f, 0.015f, 0.27f), Knee = new Vector3(1, 0.30f, 0.35f), Pitch = 30, Yaw = 62, Roll = 38, Ground = Up };
        f.SetLegs(leg);
        f.RightLeg.Foot = new Vector3(-0.16f, 0.0f, 0.45f);
        return f;
    }
}
