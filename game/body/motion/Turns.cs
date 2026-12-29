using Godot;

namespace MAO.WorldLab.Body;

/// <summary>Small arithmetic with turns and time that all of the movement shares.</summary>
public static class Turns
{
    public static Quaternion About(Vector3 axis, float degrees) => new(axis, Mathf.DegToRad(degrees));

    /// <summary>Degrees about x, y and z as one turn; the turn about y is the outermost.</summary>
    public static Quaternion Of(Vector3 degrees) => About(Vector3.Up, degrees.Y) * About(Vector3.Right, degrees.X) * About(Vector3.Back, degrees.Z);

    /// <summary>The shortest turn that brings one direction to another.</summary>
    public static Quaternion Arc(Vector3 from, Vector3 to)
    {
        (from, to) = (from.Normalized(), to.Normalized());
        float dot = from.Dot(to);
        if (dot > 0.99999f) return Quaternion.Identity;
        if (dot < -0.99999f) return new Quaternion(Across(from), Mathf.Pi);
        Vector3 axis = from.Cross(to);
        return new Quaternion(axis.X, axis.Y, axis.Z, 1 + dot).Normalized();
    }

    /// <summary>The turn that brings one pair of directions onto another: the first exactly, the second as near as it can.</summary>
    public static Quaternion Frame(Vector3 from, Vector3 fromSide, Vector3 to, Vector3 toSide) => (Axes(to, toSide) * Axes(from, fromSide).Transposed()).GetRotationQuaternion();

    /// <summary>From one direction to another as a turn, so that opposite ones do not cancel out on the way.</summary>
    public static Vector3 Swing(Vector3 a, Vector3 b, float t)
    {
        if (a.LengthSquared() < 1e-6f) return b;
        if (b.LengthSquared() < 1e-6f) return a;
        return Quaternion.Identity.Slerp(Arc(a, b), t) * a.Normalized();
    }

    /// <summary>The same for a pair of directions that belong together, as fingers and palm do.</summary>
    public static (Vector3, Vector3) Between((Vector3 Main, Vector3 Side) a, (Vector3 Main, Vector3 Side) b, float t)
    {
        if (a.Main.LengthSquared() < 1e-6f) return b;
        if (b.Main.LengthSquared() < 1e-6f) return a;
        Basis mixed = new(Axes(a.Main, a.Side).GetRotationQuaternion().Slerp(Axes(b.Main, b.Side).GetRotationQuaternion(), t));
        return (mixed.X, mixed.Y);
    }

    private static Basis Axes(Vector3 main, Vector3 side)
    {
        main = main.Normalized();
        side -= main * main.Dot(side);
        side = side.LengthSquared() > 1e-8f ? side.Normalized() : Across(main);
        return new Basis(main, side, main.Cross(side));
    }

    public static Vector3 Across(Vector3 way) => way.Cross(Mathf.Abs(way.Y) < 0.9f ? Vector3.Up : Vector3.Right).Normalized();

    /// <summary>The part of a turn that goes round an axis.</summary>
    public static Quaternion Twist(Quaternion turn, Vector3 axis)
    {
        Vector3 along = axis * axis.Dot(new Vector3(turn.X, turn.Y, turn.Z));
        var twist = new Quaternion(along.X, along.Y, along.Z, turn.W);
        return twist.LengthSquared() > 1e-8f ? twist.Normalized() : Quaternion.Identity;
    }

    /// <summary>How much of the way to a goal is covered in this time; the same at any frame rate.</summary>
    public static float Share(float rate, float delta) => 1 - Mathf.Exp(-rate * delta);

    /// <summary>0 before low, 1 after high, soft between; also with low above high.</summary>
    public static float Ease(float low, float high, float at)
    {
        float t = Mathf.Clamp((at - low) / (high - low), 0, 1);
        return t * t * (3 - 2 * t);
    }
}

/// <summary>A value on a spring: it follows a goal with weight and can be struck.</summary>
public sealed class Spring(float stiffness, float damping)
{
    /// <summary>Longest time worked out in one go; a longer frame is cut into pieces.</summary>
    private const float Piece = 1 / 120f;
    public Vector3 Value, Speed;

    public void Advance(Vector3 goal, float delta)
    {
        for (float left = Mathf.Min(delta, 0.25f); left > 0; left -= Piece)
        {
            float t = Mathf.Min(left, Piece);
            Speed += ((goal - Value) * stiffness - Speed * damping) * t;
            Value += Speed * t;
        }
    }
}
