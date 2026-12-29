using System;
using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// Turns a Figure into the bones of one body. It reads where the joints of the skeleton rest and nothing else, so it fits every height
/// and build. Needs the 53 named bones of the character, resting without rotation and looking along +z; left is +x.
/// </summary>
public sealed class Rig
{
    private static readonly string[] Fingers = ["index", "middle", "ring", "pinky"];
    /// <summary>Share of a hand's turn about the forearm that the forearm takes over, as the two bones in it do.</summary>
    private const float ForearmTwist = 0.5f;
    /// <summary>Degrees the thumb goes across the palm, in to the hand and further in at each joint, for each measure of a closing hand.</summary>
    private const float ThumbAcross = 11, ThumbIn = 11, ThumbBend = 6;
    /// <summary>From this share of its length on a limb gives way softly instead of snapping straight.</summary>
    private const float SoftReach = 0.96f, SoftLeg = 0.985f;
    /// <summary>The longest a leg is made to stand on, as a share of its length.</summary>
    private const float StandReach = 0.995f;
    /// <summary>A knee or elbow never closes further than to this angle (radians).</summary>
    private const float Closest = 0.72f;

    private readonly Skeleton3D _skeleton;
    private readonly int[] _parent;
    private readonly Vector3[] _rest;
    private readonly Quaternion[] _turn;
    private readonly Vector3[] _at;
    private readonly int _root, _pelvis, _spine1, _spine2, _spine3, _neck, _head;
    private readonly Limb _left, _right;
    /// <summary>Bones this class moves. All others (hair, cloth) belong to Trail.cs.</summary>
    private readonly bool[] _own;
    private readonly Quaternion[] _last;
    private bool _steady;

    public readonly float LegLength, ArmLength, HipHeight, FeetApart, ArmsOut, Lift;
    /// <summary>How much higher (leg lengths) the hips can be than where they rest until the legs are straight.</summary>
    public readonly float Slack;

    private sealed class Limb
    {
        public int Side, Clavicle, Upper, Fore, Hand, Thigh, Calf, Foot, Ball, Eye;
        public readonly int[,] Finger = new int[4, 3];
        public readonly int[] Thumb = new int[3];
        public Vector3 Fingers, Palm, Heel, Toe;
    }

    public Rig(Skeleton3D skeleton)
    {
        _skeleton = skeleton;
        int count = skeleton.GetBoneCount();
        (_last, _parent, _rest, _turn, _at, _own) = (new Quaternion[count], new int[count], new Vector3[count], new Quaternion[count], new Vector3[count], new bool[count]);
        for (int b = 0; b < count; b++)
        {
            _parent[b] = skeleton.GetBoneParent(b);
            _rest[b] = skeleton.GetBoneGlobalRest(b).Origin;
            (_at[b], _turn[b]) = (_rest[b], Quaternion.Identity);  // at rest until the first Solve, so a hand can be asked for at once
        }
        (_root, _pelvis, _spine1, _spine2, _spine3, _neck, _head) = (Bone("Root"), Bone("pelvis"), Bone("spine_01"), Bone("spine_02"), Bone("spine_03"), Bone("neck_01"), Bone("head"));
        Lift = Meta("lift", 0);
        (_left, _right) = (FindLimb("l", 1, Lift), FindLimb("r", -1, Lift));
        LegLength = _rest[_left.Thigh].DistanceTo(_rest[_left.Calf]) + _rest[_left.Calf].DistanceTo(_rest[_left.Foot]);
        ArmLength = _rest[_left.Upper].DistanceTo(_rest[_left.Fore]) + _rest[_left.Fore].DistanceTo(_rest[_left.Hand]);
        HipHeight = _rest[_pelvis].Y + Lift;
        FeetApart = Meta("feet_apart", 0.1f);
        Slack = (LegLength * 0.997f - (_rest[_left.Thigh].Y - _rest[_left.Foot].Y)) / LegLength;
        ArmsOut = Meta("arms_out", 0.2f);
    }

    private float Meta(string name, float otherwise) => _skeleton.HasMeta(name) ? _skeleton.GetMeta(name).AsSingle() : otherwise;

    private int Bone(string name)
    {
        int bone = _skeleton.FindBone(name);
        if (bone < 0) throw new ArgumentException($"this skeleton has no bone '{name}'");
        _own[bone] = true;
        return bone;
    }

    private Limb FindLimb(string side, int sign, float lift)
    {
        var limb = new Limb
        {
            Side = sign, Clavicle = Bone("clavicle_" + side), Upper = Bone("upperarm_" + side), Fore = Bone("lowerarm_" + side), Hand = Bone("hand_" + side),
            Thigh = Bone("thigh_" + side), Calf = Bone("calf_" + side), Foot = Bone("foot_" + side), Ball = Bone("ball_" + side), Eye = _skeleton.FindBone("eye_" + side),
        };
        if (limb.Eye >= 0) _own[limb.Eye] = true;
        for (int f = 0; f < 4; f++)
            for (int k = 0; k < 3; k++) limb.Finger[f, k] = Bone($"{Fingers[f]}_0{k + 1}_{side}");
        for (int k = 0; k < 3; k++) limb.Thumb[k] = Bone($"thumb_0{k + 1}_{side}");
        Vector3 wrist = _rest[limb.Hand], middle = _rest[limb.Finger[1, 0]];
        limb.Fingers = (middle - wrist).Normalized();
        limb.Palm = (_rest[limb.Finger[0, 0]] - wrist).Cross(_rest[limb.Finger[3, 0]] - wrist).Normalized();
        // resting fingers are bent a little: that tells which side the palm is on
        Vector3 bend = (_rest[limb.Finger[1, 2]] - _rest[limb.Finger[1, 1]]).Normalized() - (_rest[limb.Finger[1, 1]] - middle).Normalized();
        if (bend.Dot(limb.Palm) < 0) limb.Palm = -limb.Palm;
        limb.Heel = new Vector3(0, -_rest[limb.Foot].Y - lift, -0.045f);
        limb.Toe = (_rest[limb.Ball] - _rest[limb.Foot]) with { Y = limb.Heel.Y };
        return limb;
    }

    /// <summary>The next pose has nothing to do with the last one.</summary>
    public void StartAfresh() => _steady = false;

    private Limb Of(bool left) => left ? _left : _right;

    private static Vector3 Mirror(Vector3 v, int side) => new(v.X * side, v.Y, v.Z);

    // ------------------------------------------------------------------ from wishes to joints

    /// <summary>Works out every bone in the space of the figure. Nothing is shown before Show().</summary>
    /// <param name="most">Degrees a joint of an arm may turn since the last call; 0: any, and this call does not count as one.</param>
    /// <param name="mostLeg">The same for a leg.</param>
    public void Solve(in Figure f, float most = 0, float mostLeg = 0)
    {
        Quaternion hips = Turns.Of(f.Hips), chest = hips * Turns.Of(f.Chest), head = Turns.Of(f.Head);
        _turn[_root] = Quaternion.Identity;
        _at[_root] = _rest[_root];
        _turn[_pelvis] = hips;
        _at[_pelvis] = _rest[_pelvis] + f.Shift * LegLength;
        Put(_spine1, hips * Turns.Of(f.Chest * 0.22f));
        Put(_spine2, hips * Turns.Of(f.Chest * 0.58f));
        Put(_spine3, chest);
        Put(_neck, chest.Slerp(head, 0.45f));
        Put(_head, head);
        SolveArm(_left, f.LeftArm, chest, most);
        SolveArm(_right, f.RightArm, chest, most);
        SolveLeg(_left, f.LeftLeg, mostLeg);
        SolveLeg(_right, f.RightLeg, mostLeg);
        Quaternion eyes = head * Turns.Of(f.Eyes);
        if (most > 0) _steady = true;
        if (_left.Eye >= 0) Put(_left.Eye, eyes);
        if (_right.Eye >= 0) Put(_right.Eye, eyes);
    }

    private void Put(int bone, Quaternion turn)
    {
        int parent = _parent[bone];
        _turn[bone] = turn.Normalized();
        _at[bone] = _at[parent] + _turn[parent] * (_rest[bone] - _rest[parent]);
    }

    private void SolveArm(Limb limb, in Arm arm, Quaternion chest, float most)
    {
        int side = limb.Side;
        Put(limb.Clavicle, chest * Turns.About(Vector3.Up, -side * arm.Forward) * Turns.About(Vector3.Back, side * (arm.Raise - 5)));
        Put(limb.Upper, Quaternion.Identity);
        Quaternion axes = chest.Slerp(Quaternion.Identity, arm.Level);
        Vector3 goal = _at[limb.Upper] + axes * Mirror(arm.Hand, side) * ArmLength;
        Bend(limb.Upper, limb.Fore, limb.Hand, goal, axes * Mirror(arm.Elbow, side), Vector3.Forward);
        Quaternion hand = _turn[limb.Fore];
        if (arm.Held > 0)
        {
            Quaternion held = Turns.Frame(limb.Fingers, limb.Palm, axes * Mirror(arm.Fingers, side), axes * Mirror(arm.Palm, side));
            hand = hand.Slerp(held, arm.Held);
            Vector3 along = (_rest[limb.Hand] - _rest[limb.Fore]).Normalized();
            Quaternion twist = Turns.Twist(_turn[limb.Fore].Inverse() * hand, along);
            _turn[limb.Fore] = (_turn[limb.Fore] * Quaternion.Identity.Slerp(twist, ForearmTwist)).Normalized();
        }
        Put(limb.Hand, hand);
        if (most > 0) hand = Steady([limb.Clavicle, limb.Upper, limb.Fore, limb.Hand], most);
        for (int k = 0; k < 4; k++)
        {
            Vector3 way = (_rest[limb.Finger[k, 1]] - _rest[limb.Finger[k, 0]]).Normalized(), hinge = way.Cross(limb.Palm).Normalized();
            Quaternion root = hand * Turns.About(limb.Palm, side * arm.Spread * (9 - 6 * k));
            float bend = 0;
            for (int j = 0; j < 3; j++)
            {
                bend += arm.Curl * (j == 0 ? 9 + 3.5f * k : 15 + 2 * k);
                Put(limb.Finger[k, j], root * Turns.About(hinge, bend));
            }
        }
        Vector3 thumb = (_rest[limb.Thumb[1]] - _rest[limb.Thumb[0]]).Normalized();
        Vector3 over = thumb.Cross(_rest[limb.Finger[0, 0]] - _rest[limb.Hand]).Normalized();
        // the thumb lies beside the hand at ease and comes over the fingers in a fist
        Quaternion across = hand * Turns.About(thumb.Cross(limb.Palm).Normalized(), ThumbAcross * arm.Curl);
        for (int j = 0; j < 3; j++) Put(limb.Thumb[j], across * Turns.About(over, (ThumbIn + ThumbBend * j) * arm.Curl - 12 * arm.Spread));
    }

    /// <summary>Holds the joints of a limb back to a speed that a limb can have. Returns the turn of its end that is left.</summary>
    private Quaternion Steady(ReadOnlySpan<int> bones, float most)
    {
        Span<Quaternion> wished = stackalloc Quaternion[bones.Length];
        for (int i = 0; i < bones.Length; i++) wished[i] = (_turn[_parent[bones[i]]].Inverse() * _turn[bones[i]]).Normalized();
        for (int i = 0; i < bones.Length; i++)
        {
            int bone = bones[i];
            float off = _steady ? Mathf.RadToDeg(_last[bone].AngleTo(wished[i])) : 0;
            _last[bone] = off > most ? _last[bone].Slerp(wished[i], most / off).Normalized() : wished[i];
            Put(bone, _turn[_parent[bone]] * _last[bone]);
        }
        return _turn[bones[^1]];
    }

    private void SolveLeg(Limb limb, in Leg leg, float most)
    {
        int side = limb.Side;
        Put(limb.Thigh, Quaternion.Identity);
        Vector3 goal = Standing(limb) + Mirror(leg.Foot, side) * LegLength;
        // a knee is a hinge: it stays in the plane its toes give it, also when the foot comes up as high as the hip
        Vector3 hinge = Vector3.Up.Cross(Mirror(leg.Knee, side)).Normalized();
        Bend(limb.Thigh, limb.Calf, limb.Foot, goal, (goal - _at[limb.Thigh]).Cross(hinge), Vector3.Back, SoftLeg);
        Quaternion foot = Turns.Arc(Vector3.Up, Mirror(leg.Ground, side)) * Turns.Of(new Vector3(leg.Pitch, side * leg.Yaw, side * leg.Roll));
        Put(limb.Foot, foot);
        if (most > 0) foot = Steady([limb.Thigh, limb.Calf, limb.Foot], most);
        Put(limb.Ball, foot * Turns.About(Vector3.Right, -leg.Toes));
    }

    /// <summary>How far (m) the hips of a pose are too high for a foot to stand where it should; 0 when it can, or when no height would help.</summary>
    public float TooHigh(in Figure f, bool left)
    {
        Limb limb = Of(left);
        Quaternion hips = Turns.Of(f.Hips);
        Vector3 hip = _rest[_pelvis] + f.Shift * LegLength + hips * (_rest[limb.Thigh] - _rest[_pelvis]);
        Vector3 way = hip - Standing(limb) - Mirror((left ? f.LeftLeg : f.RightLeg).Foot, limb.Side) * LegLength;
        float longest = StandReach * LegLength, aside = way.X * way.X + way.Z * way.Z;
        return aside < longest * longest ? Mathf.Clamp(way.Y - Mathf.Sqrt(longest * longest - aside), 0, 0.35f) : 0;
    }

    private Vector3 Standing(Limb limb) => new(limb.Side * FeetApart, _rest[limb.Foot].Y, _rest[limb.Foot].Z);

    /// <summary>Two bones that reach for a goal, the joint between them towards the pole. The end stays short of a goal that is too far.</summary>
    private void Bend(int upper, int lower, int end, Vector3 goal, Vector3 pole, Vector3 restPole, float softReach = SoftReach)
    {
        Vector3 from = _at[upper], first = _rest[lower] - _rest[upper], second = _rest[end] - _rest[lower];
        float a = first.Length(), b = second.Length(), full = a + b;
        Vector3 way = goal - from;
        float far = way.Length();
        way = far > 1e-5f ? way / far : Vector3.Down;
        float soft = softReach * full, give = (0.999f - softReach) * full;
        if (far > soft) far = soft + give * (1 - Mathf.Exp(-(far - soft) / give));
        far = Mathf.Max(far, Mathf.Sqrt(a * a + b * b - 2 * a * b * Mathf.Cos(Closest)));
        float turn = Mathf.Acos(Mathf.Clamp((a * a + far * far - b * b) / (2 * a * far), -1, 1));
        Vector3 aside = pole - way * way.Dot(pole);
        aside = aside.LengthSquared() > 1e-8f ? aside.Normalized() : Turns.Across(way);
        Vector3 joint = from + (way * Mathf.Cos(turn) + aside * Mathf.Sin(turn)) * a;
        _turn[upper] = Turns.Frame(first, restPole, joint - from, aside);
        Put(lower, Turns.Frame(second, restPole, from + way * far - joint, aside));
        _at[end] = from + way * far;
    }

    // ------------------------------------------------------------------ what comes out

    /// <summary>Hands the solved bones to the skeleton. tilt turns the whole figure about its hips.</summary>
    public void Show(Quaternion tilt)
    {
        for (int b = 0; b < _turn.Length; b++)
            if (_own[b] && b != _root) _skeleton.SetBonePoseRotation(b, _parent[b] < 0 ? _turn[b] : (_turn[_parent[b]].Inverse() * _turn[b]).Normalized());
        _skeleton.SetBonePosePosition(_pelvis, _at[_pelvis] - _at[_root]);
        Vector3 pivot = _at[_pelvis];
        _skeleton.SetBonePoseRotation(_root, tilt);
        _skeleton.SetBonePosePosition(_root, pivot + tilt * (_at[_root] - pivot));
    }

    private Vector3 Tilted(Vector3 at, Quaternion tilt) => _at[_pelvis] + tilt * (at - _at[_pelvis]);

    /// <summary>The middle of a palm, a little in front of the skin.</summary>
    public Vector3 Palm(bool left, Quaternion tilt)
    {
        Limb limb = Of(left);
        Vector3 inHand = (_rest[limb.Finger[1, 0]] - _rest[limb.Hand]) * 0.85f + limb.Palm * 0.05f;
        return Tilted(_at[limb.Hand] + _turn[limb.Hand] * inHand, tilt);
    }

    /// <summary>A closed hand in the space of the figure: y out of the fist on the thumb's side, z the way the fingers point.</summary>
    public Transform3D Grip(bool left, Quaternion tilt)
    {
        Limb limb = Of(left);
        Quaternion hand = tilt * _turn[limb.Hand];
        Vector3 fingers = hand * limb.Fingers, thumb = hand * (_rest[limb.Finger[0, 0]] - _rest[limb.Finger[3, 0]]);
        Vector3 up = (thumb - fingers * fingers.Dot(thumb)).Normalized();
        return new Transform3D(new Basis(up.Cross(fingers), up, fingers), Palm(left, tilt));
    }

    public Vector3 Chest(Quaternion tilt) => Tilted(_at[_spine3] + _turn[_spine3] * new Vector3(0, 0.02f, 0.10f), tilt);

    public Vector3 Head(Quaternion tilt) => Tilted(_at[_head], tilt);

    /// <summary>The wish that puts the ball of a foot at a place over the floor of the figure. A lifted heel turns on the ball, lifted toes on the heel.</summary>
    public Vector3 FootWish(bool left, Vector3 ball, float pitch, float yaw, Vector3 ground)
    {
        Limb limb = Of(left);
        Quaternion flat = Turns.Arc(Vector3.Up, ground) * Turns.About(Vector3.Up, yaw), turned = flat * Turns.About(Vector3.Right, pitch);
        Vector3 pivot = pitch >= 0 ? limb.Toe : limb.Heel;
        Vector3 ankle = ball + flat * (pivot - limb.Toe) - turned * pivot;
        return Mirror(ankle - Standing(limb) - Vector3.Up * Lift, limb.Side) / LegLength;
    }

    /// <summary>Where the ball of a foot was last shown, in the space of the figure.</summary>
    public Vector3 Ball(bool left, Quaternion tilt) => Tilted(_at[Of(left).Foot] + _turn[Of(left).Foot] * Of(left).Toe, tilt) + Vector3.Up * Lift;

    /// <summary>Where the ball of a foot is when the body simply stands, on the floor.</summary>
    public Vector3 Home(bool left) => new((left ? 1 : -1) * FeetApart, 0, _rest[Of(left).Foot].Z + Of(left).Toe.Z);
}
