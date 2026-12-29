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
    /// <summary>From this share of its length on a limb gives way softly instead of snapping straight.</summary>
    private const float SoftReach = 0.96f;

    private readonly Skeleton3D _skeleton;
    private readonly int[] _parent;
    private readonly Vector3[] _rest;
    private readonly Quaternion[] _turn;
    private readonly Vector3[] _at;
    private readonly int _root, _pelvis, _spine1, _spine2, _spine3, _neck, _head;
    private readonly Limb _left, _right;

    public readonly float LegLength, ArmLength, HipHeight, FeetApart, ArmsOut, Lift;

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
        (_parent, _rest, _turn, _at) = (new int[count], new Vector3[count], new Quaternion[count], new Vector3[count]);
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
        ArmsOut = Meta("arms_out", 0.2f);
    }

    private float Meta(string name, float otherwise) => _skeleton.HasMeta(name) ? _skeleton.GetMeta(name).AsSingle() : otherwise;

    private int Bone(string name)
    {
        int bone = _skeleton.FindBone(name);
        return bone >= 0 ? bone : throw new ArgumentException($"this skeleton has no bone '{name}'");
    }

    private Limb FindLimb(string side, int sign, float lift)
    {
        var limb = new Limb
        {
            Side = sign, Clavicle = Bone("clavicle_" + side), Upper = Bone("upperarm_" + side), Fore = Bone("lowerarm_" + side), Hand = Bone("hand_" + side),
            Thigh = Bone("thigh_" + side), Calf = Bone("calf_" + side), Foot = Bone("foot_" + side), Ball = Bone("ball_" + side), Eye = _skeleton.FindBone("eye_" + side),
        };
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

    private Limb Of(bool left) => left ? _left : _right;

    private static Vector3 Mirror(Vector3 v, int side) => new(v.X * side, v.Y, v.Z);

    // ------------------------------------------------------------------ from wishes to joints

    /// <summary>Works out every bone in the space of the figure. Nothing is shown before Show().</summary>
    public void Solve(in Figure f)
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
        SolveArm(_left, f.LeftArm, chest);
        SolveArm(_right, f.RightArm, chest);
        SolveLeg(_left, f.LeftLeg);
        SolveLeg(_right, f.RightLeg);
        if (_left.Eye >= 0) Put(_left.Eye, head);
        if (_right.Eye >= 0) Put(_right.Eye, head);
    }

    private void Put(int bone, Quaternion turn)
    {
        int parent = _parent[bone];
        _turn[bone] = turn.Normalized();
        _at[bone] = _at[parent] + _turn[parent] * (_rest[bone] - _rest[parent]);
    }

    private void SolveArm(Limb limb, in Arm arm, Quaternion chest)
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
        for (int j = 0; j < 3; j++) Put(limb.Thumb[j], hand * Turns.About(over, (j == 0 ? 0 : 8 * arm.Curl) - 12 * arm.Spread));
    }

    private void SolveLeg(Limb limb, in Leg leg)
    {
        int side = limb.Side;
        Put(limb.Thigh, Quaternion.Identity);
        Vector3 goal = Standing(limb) + Mirror(leg.Foot, side) * LegLength;
        Bend(limb.Thigh, limb.Calf, limb.Foot, goal, Mirror(leg.Knee, side), Vector3.Back);
        Quaternion foot = Turns.Arc(Vector3.Up, Mirror(leg.Ground, side)) * Turns.Of(new Vector3(leg.Pitch, side * leg.Yaw, side * leg.Roll));
        Put(limb.Foot, foot);
        Put(limb.Ball, foot * Turns.About(Vector3.Right, -leg.Toes));
    }

    private Vector3 Standing(Limb limb) => new(limb.Side * FeetApart, _rest[limb.Foot].Y, _rest[limb.Foot].Z);

    /// <summary>Two bones that reach for a goal, the joint between them towards the pole. The end stays short of a goal that is too far.</summary>
    private void Bend(int upper, int lower, int end, Vector3 goal, Vector3 pole, Vector3 restPole)
    {
        Vector3 from = _at[upper], first = _rest[lower] - _rest[upper], second = _rest[end] - _rest[lower];
        float a = first.Length(), b = second.Length(), full = a + b;
        Vector3 way = goal - from;
        float far = way.Length();
        way = far > 1e-5f ? way / far : Vector3.Down;
        float soft = SoftReach * full, give = (0.999f - SoftReach) * full;
        if (far > soft) far = soft + give * (1 - Mathf.Exp(-(far - soft) / give));
        far = Mathf.Max(far, Mathf.Abs(a - b) + 0.02f);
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
            if (b != _root) _skeleton.SetBonePoseRotation(b, _parent[b] < 0 ? _turn[b] : (_turn[_parent[b]].Inverse() * _turn[b]).Normalized());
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

    /// <summary>Where the ball of a foot is when the body simply stands, on the floor.</summary>
    public Vector3 Home(bool left) => new((left ? 1 : -1) * FeetApart, 0, _rest[Of(left).Foot].Z + Of(left).Toe.Z);
}
