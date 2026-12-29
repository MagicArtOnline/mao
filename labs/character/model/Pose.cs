using System.Numerics;

namespace MAO.CharacterLab.Model;

public enum Motion { Rest, Idle, Walk, Hands }

/// <summary>
/// Simple movement written as directions of limbs, so that it fits every height and build. All bones rest without
/// rotation; a pose is one turn per bone in its parent's space, and a shift of the pelvis that keeps the feet on the ground.
/// </summary>
public sealed class Pose
{
    /// <summary>The widest the arms are held away, and how far the shoulders sink when the arms hang (degrees).</summary>
    private const float MostSpread = 0.62f, Shoulders = -9;

    private readonly BodyData _body;
    private readonly Vector3[] _joint;
    private readonly Quaternion[] _global;
    private readonly float _apart;
    private readonly Stance _stance;
    /// <summary>The arms are under a cloak: they need no room beside it and swing little.</summary>
    private readonly bool _cloaked;
    /// <summary>How far each arm hangs to the side, left and right, so that it is free of body and clothes.</summary>
    private readonly float[] _spread;
    public readonly Quaternion[] Local;
    /// <summary>The turn of every bone in the figure's own space.</summary>
    public IReadOnlyList<Quaternion> Turns => _global;
    public Vector3 PelvisShift { get; private set; }

    public Pose(BodyData body, ShapedBody shaped, MeshPart cloth, CharacterRecord record) : this(body, shaped, cloth, Stance.All[record["stance"]], Wardrobe.Choice(Slot.Coat, record) == "cloak") { }

    public Pose(BodyData body, ShapedBody shaped, MeshPart? cloth, Stance stance, bool cloaked = false)
    {
        (_stance, _cloaked) = (stance, cloaked);
        _body = body;
        _joint = [.. Enumerable.Range(0, body.Joints.Length).Select(j => shaped.Points[body.JointFirst + j])];
        _global = new Quaternion[body.Bones.Length];
        Local = new Quaternion[body.Bones.Length];
        // how far the arms must hang away from a wide body
        var plan = new BodyPlan(body);
        float wide = 0, hang = Joint("upperarm_l").Y - 0.42f * shaped.Height / 1.7f;
        for (int i = 0; i < body.SkinCount; i++)
            if (body.Reference[i].Y is > -0.05f and < 0.36f && plan.Arm(body.Reference[i]) < 0) wide = Math.Max(wide, shaped.Points[i].X - 0.10f * Math.Max(0, shaped.Points[i].Y - hang));
        // how far apart the knees must stay so that wide legs do not go into each other
        Vector3 knee = Joint("calf_l"), hip = Joint("thigh_l"), ankle = Joint("foot_l");
        for (int i = 0; i < body.SkinCount; i++)
        {
            Vector3 p = shaped.Points[i];
            if (p.X <= 0 || p.Y > knee.Y + 0.35f * (hip.Y - knee.Y) || p.Y < ankle.Y + 0.4f * (knee.Y - ankle.Y)) continue;
            float bone = p.Y > knee.Y ? knee.X + (hip.X - knee.X) * (p.Y - knee.Y) / (hip.Y - knee.Y) : knee.X + (ankle.X - knee.X) * (knee.Y - p.Y) / (knee.Y - ankle.Y);
            _apart = Math.Max(_apart, bone - p.X + 0.016f);
        }
        float arm = Vector3.Distance(Joint("upperarm_l"), Joint("lowerarm_l")) + Vector3.Distance(Joint("lowerarm_l"), Joint("hand_l"));
        float hangs = Math.Clamp((wide + 0.040f - Joint("upperarm_l").X) / arm, 0.05f, MostSpread);
        _spread = [hangs, hangs];
        if (cloth is not null) MakeRoomForHands(plan, shaped, cloth, arm);
    }

    /// <summary>Hands hang beside a skirt or coat, not in it: moves the arms out until every point of the hand is free.</summary>
    private void MakeRoomForHands(BodyPlan plan, ShapedBody shaped, MeshPart cloth, float arm)
    {
        MeshPoint[] hand = [.. Enumerable.Range(0, _body.SkinCount).Where(i => plan.Arm(_body.Reference[i]) > plan.ArmLength).Select(i => new MeshPoint { At = shaped.Points[i], Bind = BodyMeshes.BindOf(_body, i) })];
        const int high = 200, deep = 80;
        float[][] reach = [new float[high * deep], new float[high * deep]];
        Set(Motion.Idle, 0);
        Vector3[] places = Places(), at = [.. cloth.Points.Select(p => Move(p, places))];
        bool[] torso = [.. cloth.Points.Select(p => !(_cloaked && (int)(p.Paint.X * 8) == (int)Slot.Coat) && p.Place.Y < 0.3f && plan.Arm(new(p.Place.X, p.Place.Y, p.Place.Z)) < 0)];
        for (int t = 0; t < cloth.Triangles.Count; t++)
        {
            int a = cloth.Triangles[t], b = cloth.Triangles[t % 3 == 2 ? t - 2 : t + 1];
            if (!torso[a] || !torso[b]) continue;
            for (int k = 0; k <= 4; k++)
            {
                Vector3 p = Vector3.Lerp(at[a], at[b], k / 4f);
                int y = (int)(p.Y * 100), z = (int)MathF.Floor(p.Z * 100) + deep / 2;
                for (int dy = -1; dy <= 1; dy++)
                    for (int dz = -1; dz <= 1; dz++)
                        if (y + dy is >= 0 and < high && z + dz is >= 0 and < deep)
                        {
                            ref float far = ref reach[p.X > 0 ? 0 : 1][(y + dy) * deep + z + dz];
                            far = Math.Max(far, Math.Abs(p.X));
                        }
            }
        }
        for (int round = 0; round < 4; round++)
        {
            Set(Motion.Idle, 0);
            places = Places();
            float[] inside = [0, 0];
            foreach (MeshPoint p in hand)
            {
                Vector3 q = Move(p, places);
                int side = p.At.X > 0 ? 0 : 1, y = (int)(q.Y * 100), z = (int)MathF.Floor(q.Z * 100) + deep / 2;
                if (y is >= 0 and < high && z is >= 0 and < deep && reach[side][y * deep + z] > 0) inside[side] = Math.Max(inside[side], reach[side][y * deep + z] + 0.002f - Math.Abs(q.X));
            }
            if (inside.Max() < 0.001f) break;
            for (int side = 0; side < 2; side++) _spread[side] = Math.Min(_spread[side] + 1.1f * inside[side] / arm, MostSpread);
        }
    }

    private Vector3 Joint(string name) => _joint[_body.Joint(name) - _body.JointFirst];

    public void Set(Motion motion, float time, float extraSpread = 0)
    {
        Array.Fill(_global, Quaternion.Identity);
        PelvisShift = default;
        if (motion == Motion.Idle) Stand(time, extraSpread);
        else if (motion != Motion.Rest)
        {
            float breath = MathF.Sin(time * 1.6f), phase = time * MathF.Tau, stride = motion == Motion.Walk ? 1 : 0;
            Torso(breath, stride, phase);
            foreach (int side in new[] { 1, -1 })
            {
                Leg(side, stride, phase + (side > 0 ? 0 : MathF.PI));
                if (motion == Motion.Hands) HeldUp(side, breath);
                else Arm(side, stride, phase + (side > 0 ? MathF.PI : 0), breath, extraSpread);
                Fingers(side, motion == Motion.Hands ? 0.55f : 1);
            }
        }
        for (int b = 0; b < Local.Length; b++)
        {
            int parent = _body.Parents[b];
            Local[b] = Quaternion.Normalize(parent < 0 ? _global[b] : Quaternion.Inverse(_global[parent]) * _global[b]);
        }
        if (motion is Motion.Walk or Motion.Hands) StandOnGround();
    }

    private static Quaternion Turn(Vector3 axis, float degrees) => Quaternion.CreateFromAxisAngle(axis, degrees * MathF.PI / 180);

    /// <summary>
    /// Stands with the weight on one leg: the hips shift over that foot and drop on the other side, the shoulders tilt the other way, both feet
    /// stay flat on the ground and the free knee bends as much as is left over.
    /// </summary>
    private void Stand(float time, float extraSpread)
    {
        Stance s = _stance;
        // m mirrors a stance that is written for the left leg
        int m = s.WeightRight ? -1 : 1;
        float breath = MathF.Sin(time * 1.6f), sway = MathF.Sin(time * 0.55f);
        Quaternion Lean(float list, float twist, float nod) => Turn(Vector3.UnitY, m * twist) * Turn(Vector3.UnitZ, m * list) * Turn(Vector3.UnitX, nod);
        float list = s.List + 0.4f * sway;
        Quaternion pelvis = Lean(list, s.Twist, 0);
        Put("pelvis", pelvis);
        Put("spine_01", Lean(0.35f * list, 0.6f * s.Twist, -1));
        Put("spine_02", Lean(0.6f * s.ChestList, 0.6f * s.ChestTwist, 0.5f - 0.5f * breath));
        Put("spine_03", Lean(s.ChestList, s.ChestTwist, 2 - 0.9f * breath));
        Put("neck_01", Lean(0.3f * s.ChestList, 0.5f * s.HeadTurn, 2));
        Put("head", Lean(s.HeadTilt, s.HeadTurn + 1.5f * sway, 0.4f * breath));

        Vector3 middle = _joint[_body.Bone("pelvis")];
        float leg = Vector3.Distance(Joint("thigh_l"), Joint("calf_l")) + Vector3.Distance(Joint("calf_l"), Joint("foot_l"));
        float apart = Math.Max(s.FootApart * leg, Math.Max(_apart, 0.055f));
        Vector3 Ankle(int side)
        {
            bool free = side * m < 0;
            Vector3 rest = Joint(S("foot", side));
            return new(side * (apart + (free ? s.FreeOut * leg : 0)), rest.Y, rest.Z + (free ? s.FreeForward * leg : -0.02f * leg));
        }
        Vector3 Hip(int side) => middle + Vector3.Transform(Joint(S("thigh", side)) - middle, pelvis);
        // over the middle between the feet, then towards the leg that carries, which is almost straight
        PelvisShift = new Vector3(m * (s.Shift + 0.004f * sway) * leg, 0, 0);
        Vector3 carried = Ankle(m), above = Hip(m) + PelvisShift;
        float flat = Vector2.Distance(new(carried.X, carried.Z), new(above.X, above.Z)), down = MathF.Sqrt(Math.Max(0.01f, Sq(0.9985f * leg) - Sq(flat)));
        PelvisShift += new Vector3(0, carried.Y + down - above.Y, 0);
        foreach (int side in new[] { 1, -1 })
        {
            float yaw = side * (side * m < 0 ? s.FreeYaw : s.BearYaw);
            Reach(side, Hip(side) + PelvisShift, Ankle(side), yaw);
            Hang(side, side * m < 0 ? s.Free : s.Bear, breath, extraSpread);
        }
    }

    /// <summary>Bends a leg so that its ankle comes to a place, the knee over the toes, the sole flat.</summary>
    private void Reach(int side, Vector3 hip, Vector3 ankle, float yaw)
    {
        Vector3 hip0 = Joint(S("thigh", side)), knee0 = Joint(S("calf", side)), ankle0 = Joint(S("foot", side));
        float upper = Vector3.Distance(hip0, knee0), lower = Vector3.Distance(knee0, ankle0);
        Vector3 to = ankle - hip;
        float far = Math.Min(to.Length(), 0.9999f * (upper + lower));
        to = Vector3.Normalize(to);
        float along = (upper * upper - lower * lower + far * far) / (2 * far), out_ = MathF.Sqrt(Math.Max(0, upper * upper - along * along));
        Vector3 pole = Vector3.Transform(Vector3.UnitZ, Turn(Vector3.UnitY, 0.7f * yaw));
        pole = Vector3.Normalize(pole - to * Vector3.Dot(pole, to));
        Vector3 knee = hip + to * along + pole * out_;
        Quaternion Bone(Vector3 rest, Vector3 now, float turn) => Turn(Vector3.Normalize(now), turn) * Arc(rest, now);
        Put(S("thigh", side), Bone(knee0 - hip0, knee - hip, -0.35f * yaw));
        Put(S("calf", side), Bone(ankle0 - knee0, ankle - knee, -0.7f * yaw));
        Put(S("foot", side), Turn(Vector3.UnitY, yaw));
    }

    private void Hang(int side, ArmHang a, float breath, float extra)
    {
        Quaternion chest = _global[_body.Bone("spine_03")];
        Put(S("clavicle", side), chest * Turn(Vector3.UnitZ, side * Shoulders));
        Vector3 shoulder = Joint(S("upperarm", side)), elbow = Joint(S("lowerarm", side)), hand = Joint(S("hand", side));
        float out_ = _spread[side > 0 ? 0 : 1] + a.Out + extra + 0.008f * breath, bend = a.Elbow * MathF.PI / 180;
        // arms hang by their weight, whatever the chest does; the forearm hangs steeper than the upper arm
        Vector3 upper = new(side * out_, -1, a.Forward), fore = new(side * out_ * 0.45f, -1, a.Forward + MathF.Tan(bend));
        Put(S("upperarm", side), Turn(Vector3.Normalize(upper), side * -0.4f * a.Roll) * Arc(elbow - shoulder, upper));
        Quaternion lower = Turn(Vector3.Normalize(fore), side * -a.Roll) * Arc(hand - elbow, fore);
        Put(S("lowerarm", side), lower);
        Put(S("hand", side), Turn(Vector3.UnitX, 0.5f * a.Elbow) * Turn(Vector3.UnitZ, side * -a.Wrist) * lower);
        Fingers(side, a.Curl);
    }

    /// <summary>Turns a bone and everything below it that has not been set yet.</summary>
    private void Put(string bone, Quaternion turn)
    {
        int at = _body.Bone(bone);
        var below = new HashSet<int> { at };
        _global[at] = turn;
        for (int b = at + 1; b < _global.Length; b++)
            if (below.Contains(_body.Parents[b])) { below.Add(b); _global[b] = turn; }
    }

    private void Torso(float breath, float stride, float phase)
    {
        float twist = 5f * stride * MathF.Cos(phase);
        Quaternion pelvis = Turn(Vector3.UnitY, -twist) * Turn(Vector3.UnitZ, 1.6f * stride * MathF.Sin(phase)) * Turn(Vector3.UnitX, 2 * stride);
        Put("pelvis", pelvis);
        Put("spine_01", Turn(Vector3.UnitY, -0.3f * twist) * Turn(Vector3.UnitX, 1.5f * stride));
        Put("spine_02", Turn(Vector3.UnitY, 0.5f * twist) * Turn(Vector3.UnitX, 1.5f * stride - 0.5f * breath));
        Put("spine_03", Turn(Vector3.UnitY, 1.1f * twist) * Turn(Vector3.UnitX, 2f * stride - 0.9f * breath));
        Put("neck_01", Turn(Vector3.UnitY, 0.3f * twist) * Turn(Vector3.UnitX, stride));
        Put("head", Turn(Vector3.UnitX, 0.4f * breath));
    }

    private static Quaternion Arc(Vector3 from, Vector3 to)
    {
        (from, to) = (Vector3.Normalize(from), Vector3.Normalize(to));
        Vector3 axis = Vector3.Cross(from, to);
        return Quaternion.Normalize(new Quaternion(axis, 1 + Vector3.Dot(from, to)));
    }

    private static string S(string bone, int side) => bone + (side > 0 ? "_l" : "_r");

    private void Arm(int side, float stride, float phase, float breath, float extra)
    {
        if (_cloaked) stride *= 0.3f;
        float swing = MathF.Sin(phase) * 0.36f * stride, out_ = _spread[side > 0 ? 0 : 1] + extra + 0.01f * breath;
        Quaternion chest = _global[_body.Bone("spine_03")];
        // the shoulder follows the arm down a little
        Put(S("clavicle", side), chest * Turn(Vector3.UnitZ, side * Shoulders));
        Vector3 shoulder = Joint(S("upperarm", side)), elbow = Joint(S("lowerarm", side)), hand = Joint(S("hand", side));
        Vector3 upper = new(side * out_, -1, -0.06f + swing), fore = new(side * out_ * 0.72f, -1, 0.20f + swing * 1.1f + 0.20f * stride * Math.Max(0, MathF.Sin(phase)));
        Put(S("upperarm", side), chest * Arc(elbow - shoulder, upper));
        Quaternion lower = chest * Arc(hand - elbow, fore) * Turn(Vector3.Normalize(hand - elbow), side * 8);
        Put(S("lowerarm", side), lower);
        Put(S("hand", side), lower * Turn(Vector3.UnitX, 4));
    }

    private void HeldUp(int side, float breath)
    {
        Vector3 shoulder = Joint(S("upperarm", side)), elbow = Joint(S("lowerarm", side)), hand = Joint(S("hand", side));
        Quaternion chest = _global[_body.Bone("spine_03")];
        Put(S("upperarm", side), chest * Arc(elbow - shoulder, new Vector3(side * 0.22f, -0.62f, 0.72f)));
        // the left hand shows its back, the right its palm side
        Quaternion lower = chest * Arc(hand - elbow, new Vector3(-side * 0.10f, 0.62f + 0.01f * breath, 0.80f)) * Turn(Vector3.Normalize(hand - elbow), side > 0 ? 25 : -115);
        Put(S("lowerarm", side), lower);
        Put(S("hand", side), lower);
    }

    private void Fingers(int side, float curl)
    {
        Quaternion hand = _global[_body.Bone(S("hand", side))];
        Vector3 wrist = Joint(S("hand", side)), index = Joint(S("index_01", side)), pinky = Joint(S("pinky_01", side));
        Vector3 palm = Vector3.Normalize(Vector3.Cross(index - wrist, pinky - wrist)) * side;
        // the resting fingers are bent a little: that tells which side the palm is on
        Vector3 a = Vector3.Normalize(Joint(S("middle_02", side)) - Joint(S("middle_01", side))), b = Vector3.Normalize(Joint(S("middle_03", side)) - Joint(S("middle_02", side)));
        if (Vector3.Dot(b - a, palm) < 0) palm = -palm;
        string[] names = ["index", "middle", "ring", "pinky"];
        for (int f = 0; f < 4; f++)
        {
            Vector3 way = Vector3.Normalize(Joint(S($"{names[f]}_02", side)) - Joint(S($"{names[f]}_01", side))), axis = Vector3.Normalize(Vector3.Cross(way, palm));
            float bend = 0;
            for (int k = 1; k <= 3; k++)
            {
                bend += curl * (k == 1 ? 13 + 4f * f : k == 2 ? 22 + 3 * f : 12 + 2 * f);
                Put(S($"{names[f]}_0{k}", side), hand * Turn(axis, bend));
            }
        }
        Vector3 thumb = Vector3.Normalize(Joint(S("thumb_02", side)) - Joint(S("thumb_01", side)));
        Put(S("thumb_02", side), hand * Turn(Vector3.Normalize(Vector3.Cross(thumb, index - wrist)), 14 * curl));
    }

    private void Leg(int side, float stride, float phase)
    {
        Vector3 hip = Joint(S("thigh", side)), knee = Joint(S("calf", side)), ankle = Joint(S("foot", side));
        float swing = MathF.Sin(phase), lift = Math.Max(0, MathF.Cos(phase));
        float thighTurn = stride * (24 * swing + 5), kneeBend = stride * (6 + 46 * lift * lift + 8 * Math.Max(0, -MathF.Cos(phase))) + 2;
        Vector3 rest = knee - hip;
        float close = Math.Clamp(Math.Max(stride > 0 ? 0.25f : 0.52f, (_apart - Math.Abs(hip.X)) / Math.Max(0.01f, Math.Abs(rest.X))), 0, 1);
        Vector3 thigh = new(rest.X * close, rest.Y, rest.Z), shin = ankle - knee;
        shin.X *= close * 0.7f;
        Quaternion upper = Turn(Vector3.UnitX, -thighTurn) * Arc(rest, thigh);
        Quaternion lower = Turn(Vector3.UnitX, kneeBend - thighTurn) * Arc(ankle - knee, shin);
        Put(S("thigh", side), upper);
        Put(S("calf", side), lower);
        // the sole: flat while it carries, heel up behind, toes up before it lands
        float pitch = stride * (swing < 0 ? 26 * MathF.Pow(-swing, 1.6f) + 12 * lift : -13 * swing * swing);
        Quaternion foot = Turn(Vector3.UnitY, side * (stride > 0 ? -3 : 2)) * Turn(Vector3.UnitX, pitch);
        Put(S("foot", side), foot);
        Put(S("ball", side), Turn(Vector3.UnitY, side * -3) * Turn(Vector3.UnitX, stride * Math.Min(pitch, 0) + (pitch > 0 ? pitch * 0.25f : 0)));
    }

    /// <summary>Places of all bones for this pose, without the pelvis shift if that is still zero.</summary>
    public Vector3[] Places()
    {
        var at = new Vector3[_global.Length];
        for (int b = 0; b < at.Length; b++)
        {
            int parent = _body.Parents[b];
            at[b] = parent < 0 ? _joint[b] : at[parent] + Vector3.Transform(_joint[b] - _joint[parent], _global[parent]);
            if (b == _body.Bone("pelvis")) at[b] += PelvisShift;
        }
        return at;
    }

    private static float Sq(float v) => v * v;

    private void StandOnGround()
    {
        Vector3[] at = Places();
        float lowest = float.MaxValue;
        foreach (int side in new[] { 1, -1 })
        {
            int foot = _body.Bone(S("foot", side)), ball = _body.Bone(S("ball", side));
            Vector3 ankle = _joint[foot], heel = new(ankle.X, 0, ankle.Z - 0.045f), toes = _joint[ball] with { Y = 0 }, tip = Joint(side > 0 ? "tip:l-toe-2-4" : "tip:r-toe-2-4") with { Y = 0 };
            lowest = Math.Min(lowest, (at[foot] + Vector3.Transform(heel - ankle, _global[foot])).Y);
            lowest = Math.Min(lowest, (at[ball] + Vector3.Transform(toes - _joint[ball], _global[foot])).Y);
            lowest = Math.Min(lowest, (at[ball] + Vector3.Transform(tip - _joint[ball], _global[ball])).Y);
        }
        PelvisShift = new Vector3(0, -lowest, 0);
    }

    /// <summary>A finished point as this pose moves it; what the engine's skinning does.</summary>
    public Vector3 Move(in MeshPoint p, Vector3[] places)
    {
        Vector3 sum = default;
        foreach ((int bone, float w) in (ReadOnlySpan<(int, float)>)[(p.Bind.A, p.Bind.Wa), (p.Bind.B, p.Bind.Wb), (p.Bind.C, p.Bind.Wc), (p.Bind.D, p.Bind.Wd)])
        {
            int b = Math.Min(bone, _global.Length - 1);
            if (w > 0) sum += w * (places[b] + Vector3.Transform(p.At - _joint[b], _global[b]));
        }
        return sum;
    }
}
