using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Landmarks and measures on the average body, in metres. Garment cuts and skin masks are written with these.</summary>
public sealed class BodyPlan
{
    /// <summary>Just above the place where the legs part: below it a shirt or coat is a tube of its own.</summary>
    public const float TubeStart = 0.030f;
    public const float Waist = 0.118f, Knee = -0.369f, Ankle = -0.745f, Floor = -0.817f;

    public readonly Vector3 Shoulder, Elbow, Wrist;
    public readonly float UpperArm, ForeArm;

    public BodyPlan(BodyData body)
    {
        Shoulder = body.Reference[body.Joint("upperarm_l")];
        Elbow = body.Reference[body.Joint("lowerarm_l")];
        Wrist = body.Reference[body.Joint("hand_l")];
        UpperArm = Vector3.Distance(Shoulder, Elbow);
        ForeArm = Vector3.Distance(Elbow, Wrist);
    }

    public float ArmLength => UpperArm + ForeArm;

    /// <summary>Metres along the arm from the shoulder joint; negative on the torso side.</summary>
    public float Arm(Vector3 p)
    {
        p.X = Math.Abs(p.X);
        Vector3 upper = (Elbow - Shoulder) / UpperArm, fore = (Wrist - Elbow) / ForeArm;
        float a = Vector3.Dot(p - Shoulder, upper), b = Vector3.Dot(p - Elbow, fore);
        // the torso below the armpit is not part of the arm, however far down it lies
        float beside = p.X - (0.155f + 0.44f * Math.Max(0, 0.48f - p.Y));
        if (beside < 0) return Math.Clamp(Math.Min(a, -0.001f + 0.5f * beside), -0.2f, -0.001f);
        return b > 0 ? UpperArm + b : Math.Min(a, UpperArm);
    }

    /// <summary>Metres outside the neck opening; negative inside it.</summary>
    public static float Neck(Vector3 p, float size) =>
        p.Y < 0.44f ? 0.1f : MathF.Sqrt(1.2f * p.X * p.X + 0.8f * (p.Y - 0.580f) * (p.Y - 0.580f) + (p.Z > 0.012f ? 0.72f : 1.1f) * (p.Z - 0.012f) * (p.Z - 0.012f)) - size;

    /// <summary>The line around which the torso, an arm or a leg is measured.</summary>
    public Vector3 ArmAxis(Vector3 p)
    {
        float side = Math.Sign(p.X);
        var mirrored = new Vector3(Math.Abs(p.X), p.Y, p.Z);
        Vector3 upper = (Elbow - Shoulder) / UpperArm, fore = (Wrist - Elbow) / ForeArm;
        float b = Vector3.Dot(mirrored - Elbow, fore);
        Vector3 at = b > 0 ? Elbow + fore * b : Shoulder + upper * Vector3.Dot(mirrored - Shoulder, upper);
        return at with { X = at.X * side };
    }
}
