using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// What the hands and the trunk do for a spell, a tool or a thing, over whatever the legs are doing. Like Poses.cs, but each takes the pose
/// it is played over and changes only what it needs, so he can cast while he runs.
/// </summary>
public static class Acts
{
    private static readonly Vector3 Up = Vector3.Up, Ahead = Vector3.Back;

    /// <summary>One open hand thrown out at the target, the whole trunk behind it and the other arm drawn back. at is 0 drawn in, 1 out, over 1 a little too far.</summary>
    public static Figure Heat(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        f.Hips += new Vector3(4 * at, 12 * at, 0);
        f.Chest += new Vector3(4 * at, 22 * at - 14 * (1 - at), 0);
        f.Shift += new Vector3(0, -0.10f * at, 0.13f * at - 0.03f * (1 - at));
        f.RightArm = Pointing(aim, 0.52f + 0.36f * at, 0.04f);
        (f.RightArm.Forward, f.RightArm.Raise) = (14 * at, 5);
        f.LeftArm = Arm.Mix(under.LeftArm, DrawnBack, 0.85f);
        return f;
    }

    /// <summary>Both palms, with the weight of the body behind them.</summary>
    public static Figure Push(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        f.Chest += new Vector3(-8 + 20 * at, 0, 0);
        f.Hips += new Vector3(10 * at, 0, 0);
        f.Shift += new Vector3(0, -0.14f * at, 0.17f * at - 0.05f * (1 - at));
        f.SetArms(Pointing(aim, 0.46f + 0.40f * at, -0.10f));
        f.LeftArm.Forward = f.RightArm.Forward = 14 * at;
        return f;
    }

    /// <summary>Heat and push in one cast: one palm over the other, turned like a wheel as they go out.</summary>
    public static Figure Both(in Figure under, Vector3 aim, float at)
    {
        Figure f = Push(under, aim, at);
        f.Chest += new Vector3(0, 14 * at - 10 * (1 - at), 0);
        Vector3 apart = Up * (0.10f + 0.10f * (1 - at));
        f.RightArm.Hand += apart;
        f.LeftArm.Hand -= apart;
        f.LeftArm.Fingers = -f.LeftArm.Fingers;
        f.RightArm.Raise += 6;
        return f;
    }

    /// <summary>A cast that does not come: the hand starts out, jerks back as if stung and is shaken off, the head draws in. at runs 0..1.</summary>
    public static Figure Refused(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        float back = Turns.Ease(0.10f, 0.26f, at), shake = Mathf.Sin((at - 0.24f) * 34) * Turns.Ease(0.24f, 0.32f, at) * Turns.Ease(0.95f, 0.55f, at);
        float eased = back * (1 - 0.6f * Turns.Ease(0.4f, 1, at));
        f.Hips += new Vector3(-4 * eased, -4 * eased, 0);
        f.Chest += new Vector3(-13 * eased, 10 - 34 * eased + 4 * shake, 4 * eased);
        f.Shift += new Vector3(0, -0.05f * eased, -0.07f * eased);
        f.Head += new Vector3(14 * back, 0, 5 * back);
        f.RightArm = Arm.Mix(Pointing(aim, 0.66f, 0.04f), Stung, back);
        f.RightArm.Hand += new Vector3(0.11f * shake, -0.10f * Turns.Ease(0.3f, 0.7f, at) + 0.04f * shake, 0);
        f.RightArm.Fingers += new Vector3(0.9f * shake, -0.5f * Turns.Ease(0.3f, 0.5f, at), 0);
        f.LeftArm = Arm.Mix(under.LeftArm, Guard, 0.7f);
        return f;
    }

    /// <summary>Taking something up: down on bent knees with one hand out to it, then up with it to the chest. at runs 0..1.</summary>
    public static Figure PickUp(in Figure under, Vector3 aim, float at)
    {
        Figure f = under;
        float down = Turns.Ease(0, 0.34f, at) * Turns.Ease(0.82f, 0.46f, at), got = Turns.Ease(0.36f, 0.46f, at), up = Turns.Ease(0.46f, 0.80f, at);
        f.Shift += new Vector3(0, -0.47f * down, -0.05f * down);
        f.Hips += new Vector3(36 * down, 10 * down, 0);
        f.Chest += new Vector3(28 * down, 16 * down, 0);
        f.Head += new Vector3(14 * down + 10 * up, 0, 0);
        Vector3 there = new Vector3(aim.X * 0.4f, -0.93f, 0.34f), near = new(0.02f, -0.42f, 0.40f);
        f.RightArm = new Arm
        {
            Hand = there.Lerp(near, up), Elbow = new Vector3(0.7f, -0.5f, -0.5f), Fingers = new Vector3(-0.1f, -0.7f, 0.7f).Lerp(new Vector3(-0.4f, 0.2f, 1), up),
            Palm = new Vector3(-0.4f, -0.6f, -0.4f).Lerp(new Vector3(-0.3f, 1, 0), up), Held = 1, Level = 1 - up, Curl = 0.3f + 1.7f * got, Spread = 0.6f * (1 - got), Forward = 12 * down,
        };
        f.LeftArm = Arm.Mix(under.LeftArm, Guard, 0.8f * down);
        return f;
    }

    /// <summary>A hand held out over the thing that is looked at, feeling its warmth, and the head bent to it.</summary>
    public static Figure Closely(in Figure under, Vector3 aim)
    {
        Figure f = under;
        f.Hips += new Vector3(7, 0, 0);
        f.Chest += new Vector3(9, 8, 0);
        f.Head += new Vector3(6, 0, -5);
        f.RightArm = Pointing(aim, 0.52f, 0.04f);
        f.RightArm.Hand += Up * -0.10f;
        f.RightArm.Elbow = new Vector3(0.35f, -1, -0.5f);
        f.RightArm.Fingers = aim + Up * 0.10f;
        f.RightArm.Palm = (Up * -1 + aim * 0.35f).Normalized();
        (f.RightArm.Curl, f.RightArm.Spread) = (0.8f, 0.4f);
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

    /// <summary>
    /// The same work with a spade in the hands. The right hand holds the shaft near the blade, the left its end. steep: degrees the blade
    /// points down.
    /// </summary>
    public static Figure Spade(in Figure under, float at, bool fill)
    {
        Figure f = under;
        float down, steep;
        Vector3 hand;
        if (fill)
        {
            // earth is tipped off the blade, then its back pats the place twice
            float pat = Turns.Ease(0.5f, 0.6f, at) * Turns.Ease(0.7f, 0.62f, at) + Turns.Ease(0.76f, 0.86f, at) * Turns.Ease(1, 0.9f, at);
            down = 0.55f * Turns.Ease(0, 0.4f, at) + 0.35f * pat;
            steep = 8 + 34 * Turns.Ease(0.05f, 0.4f, at) - 6 * pat;
            hand = new Vector3(0, -0.60f, 0.62f) + new Vector3(0, -0.14f, 0.04f) * pat;
        }
        else
        {
            float bite = Turns.Ease(0, 0.24f, at), lift = Turns.Ease(0.40f, 0.80f, at);
            down = bite - 0.8f * lift;
            steep = 34 + 24 * bite - 62 * lift;
            hand = new Vector3(0, -0.66f, 0.42f).Lerp(new Vector3(-0.08f, -0.80f, 0.64f), bite).Lerp(new Vector3(0.02f, -0.52f, 0.62f), lift);
        }
        f.Hips += new Vector3(20 * down, 0, 0);
        f.Chest += new Vector3(16 * down, 0, 0);
        f.Head += new Vector3(-8 * down, 0, 0);
        f.Shift += new Vector3(0, -0.14f * down, 0.02f * down);
        f.RightArm = OnShaft(hand, steep);
        Vector3 end = hand - Blade(steep) * 0.62f;
        f.LeftArm = OnShaft(end with { X = -BetweenShoulders - end.X }, steep);
        return f;
    }

    /// <summary>In arm lengths.</summary>
    private const float BetweenShoulders = 0.6f;

    private static Vector3 Blade(float steep) => new(0, -Mathf.Sin(Mathf.DegToRad(steep)), Mathf.Cos(Mathf.DegToRad(steep)));

    /// <summary>A fist round a shaft that points forward and down: the thumb lies towards the blade.</summary>
    private static Arm OnShaft(Vector3 hand, float steep) => new()
    {
        Hand = hand, Elbow = new Vector3(0.6f, -0.4f, -1), Fingers = new Vector3(0, -Mathf.Cos(Mathf.DegToRad(steep)), -Mathf.Sin(Mathf.DegToRad(steep))), Palm = new Vector3(-1, 0, 0),
        Held = 1, Level = 1, Curl = 2.4f,
    };

    /// <summary>The other arm while one works: bent and ready, not forgotten.</summary>
    private static readonly Arm Guard = new()
    {
        Hand = new Vector3(0.20f, -0.52f, 0.34f), Elbow = new Vector3(0.5f, -0.4f, -1), Fingers = new Vector3(-0.35f, -0.15f, 1), Palm = new Vector3(-0.6f, -0.8f, 0),
        Held = 0.8f, Curl = 0.9f,
    };

    /// <summary>The other arm behind a throw: elbow far back, fist at the ribs.</summary>
    private static readonly Arm DrawnBack = new()
    {
        Hand = new Vector3(0.24f, -0.46f, -0.10f), Elbow = new Vector3(0.35f, 0.1f, -1), Fingers = new Vector3(-0.1f, 0.1f, 1), Palm = new Vector3(-0.6f, 0.8f, 0),
        Held = 0.8f, Curl = 2.2f, Forward = -10,
    };

    /// <summary>A stung hand, held close.</summary>
    private static readonly Arm Stung = new()
    {
        Hand = new Vector3(0.10f, -0.38f, 0.32f), Elbow = new Vector3(0.7f, -0.7f, -0.6f), Fingers = new Vector3(-0.2f, 0.1f, 1), Palm = new Vector3(-0.3f, -1, 0),
        Held = 1, Curl = 0.5f, Spread = 0.8f, Raise = 9,
    };

    /// <summary>A hand held out along the aim, palm to the target, fingers up.</summary>
    private static Arm Pointing(Vector3 aim, float far, float aside) => new()
    {
        Hand = aim * far + new Vector3(aside, 0, 0), Elbow = new Vector3(0.55f, -1, -0.2f), Palm = aim, Fingers = (Up - aim * aim.Dot(Up) + Ahead * 0.05f).Normalized() - aim * 0.12f,
        Held = 1, Level = 1, Curl = 0.25f, Spread = 0.8f,
    };
}
