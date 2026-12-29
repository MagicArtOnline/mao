using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Where a mark lies on the average body: wrapped round the axis of a limb. The skin material looks points up in it.</summary>
public static class MarkPlacer
{
    /// <summary>X round the limb from the middle of the mark, Y along it, Z out of its axis (metres); rows, then the origin.</summary>
    public readonly record struct Frame(Vector3 Right, Vector3 Up, Vector3 Out, Vector3 Origin, float Radius, float Size, bool OnArm);

    public static Frame Of(BodyData body, Mark mark)
    {
        Vector3 J(string name) => body.Reference[body.Joint(name)];
        string place = Mark.Places[mark.Place], side = place.StartsWith("right") ? "_r" : "_l";
        (Vector3 from, Vector3 to, float radius) = mark.Place switch
        {
            0 or 1 => (J("upperarm" + side), J("lowerarm" + side), 0.047f),
            2 or 3 => (J("lowerarm" + side), J("hand" + side), 0.037f),
            4 or 5 => (J("hand" + side), J("middle_02" + side), 0.040f),
            6 => (new Vector3(0, 0.50f, 0.02f), new Vector3(0, 0.02f, 0.02f), 0.135f),
            7 => (new Vector3(0, 0.635f, 0.020f), new Vector3(0, 0.56f, 0.005f), 0.058f),
            8 => (new Vector3(0, 0.80f, 0.06f), new Vector3(0, 0.62f, 0.06f), 0.075f),
            9 or 10 => (J("thigh" + side), J("calf" + side), 0.078f),
            _ => (J("calf" + side), J("foot" + side), 0.052f),
        };
        Vector3 up = Vector3.Normalize(from - to);
        Vector3 front = Vector3.UnitZ;
        // hands: from the middle outwards through the back of the hand
        if (mark.Place is 4 or 5) front = Vector3.Normalize(Vector3.Cross(J("index_01" + side) - from, J("pinky_01" + side) - from)) * (mark.Place == 4 ? 1 : -1);
        front = Vector3.Normalize(front - up * Vector3.Dot(front, up));
        float around = (mark.Around / (float)Schema.SliderMax - 0.5f) * MathF.Tau;
        Vector3 out_ = Vector3.Transform(front, Quaternion.CreateFromAxisAngle(up, around)), right = Vector3.Cross(up, out_);
        Vector3 origin = Vector3.Lerp(from, to, mark.Along / (float)Schema.SliderMax);
        float size = mark.Place is 6 ? 0.05f + 0.28f * mark.Size / Schema.SliderMax : 0.025f + 0.15f * mark.Size / Schema.SliderMax;
        return new(right, up, out_, origin, radius, size, mark.Place <= 5);
    }
}
