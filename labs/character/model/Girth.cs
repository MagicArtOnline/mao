using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// How far the clothes already worn reach round both legs together, by height and direction. A skirt or robe hangs in the air between the legs,
/// so what is worn over it cannot be measured from the skin.
/// </summary>
public sealed class Girth
{
    private const int Levels = 60, Turns = 72;
    private const float Step = 0.018f;
    private readonly float[,] _far = new float[Levels, Turns];
    private readonly float _top, _middle;

    public Girth(float top, float middle) => (_top, _middle) = (top, middle);

    public Vector3 Way(Vector3 at) => new Vector3(at.X, 0, at.Z - _middle) is var w && w.LengthSquared() > 1e-8f ? Vector3.Normalize(w) : Vector3.UnitZ;

    private float Radius(Vector3 at) => new Vector2(at.X, at.Z - _middle).Length();

    private (int Level, int Turn) Cell(Vector3 at) =>
        ((int)MathF.Floor((_top - at.Y) / Step), (int)((MathF.Atan2(at.X, at.Z - _middle) / MathF.Tau + 1) % 1 * Turns) % Turns);

    public void Add(IReadOnlyList<Vector3> at, IReadOnlyList<int> triangles, Func<int, bool> counts)
    {
        const int cuts = 6;
        for (int t = 0; t < triangles.Count; t += 3)
        {
            int a = triangles[t], b = triangles[t + 1], c = triangles[t + 2];
            if (Math.Min(at[a].Y, Math.Min(at[b].Y, at[c].Y)) > _top || !counts(a) || !counts(b) || !counts(c)) continue;
            for (int u = 0; u <= cuts; u++)
                for (int v = 0; u + v <= cuts; v++)
                {
                    Vector3 p = (at[a] * u + at[b] * v + at[c] * (cuts - u - v)) / cuts;
                    (int level, int turn) = Cell(p);
                    if (level is >= 0 and < Levels) _far[level, turn] = Math.Max(_far[level, turn], Radius(p));
                }
        }
    }

    /// <summary>
    /// The room a cloak must leave: how far this person reaches with clothes and arms, standing and walking, seen from the chest that carries it.
    /// </summary>
    public static Girth OfPerson(BodyData body, BodyPlan plan, ShapedBody shaped, IReadOnlyList<Garment> worn, CharacterRecord record)
    {
        var cloth = new MeshPart();
        foreach (Garment g in worn) cloth.Append(g.Surface);
        var all = new MeshPart();
        all.Append(cloth);
        for (int i = 0; i < body.Reference.Length; i++) all.Add(new MeshPoint { At = shaped.Points[i], Place = new Vector4(body.Reference[i], 1), Bind = BodyMeshes.BindOf(body, i) });
        all.Triangles.AddRange(body.SkinTriangles.Select(t => t + cloth.Points.Count));
        bool[] isArm = [.. all.Points.Select(p => plan.Arm(new(p.Place.X, p.Place.Y, p.Place.Z)) > 0)];
        bool[] below = [.. all.Points.Select((p, i) => isArm[i] || p.Place.Y < 0.40f)];
        var pose = new Pose(body, shaped, cloth, record);
        int chest = body.Bone("spine_03");
        Vector3 at = shaped.Points[body.Joint("spine_03")];
        var girth = new Girth(shaped.Points[body.Joint("neck_01")].Y, at.Z);
        foreach ((Motion motion, float time) in new[] { (Motion.Idle, 0f), (Motion.Walk, 0.25f), (Motion.Walk, 0.75f) })
        {
            pose.Set(motion, time);
            Vector3[] places = pose.Places();
            Quaternion back = Quaternion.Inverse(pose.Turns[chest]);
            girth.Add([.. all.Points.Select((p, i) => isArm[i] ? at + Vector3.Transform(pose.Move(p, places) - places[chest], back) : p.At)], all.Triangles, i => below[i]);
        }
        return girth;
    }

    /// <summary>Metres this place is inside what is worn there; 0 or less outside it.</summary>
    public float Inside(Vector3 at)
    {
        (int level, int turn) = Cell(at);
        if (level is < 0 or >= Levels) return 0;
        float far = 0;
        for (int l = Math.Max(level - 1, 0); l <= Math.Min(level + 1, Levels - 1); l++)
            for (int t = -1; t <= 1; t++) far = Math.Max(far, _far[l, (turn + t + Turns) % Turns]);
        return far == 0 ? 0 : far - Radius(at);
    }
}
