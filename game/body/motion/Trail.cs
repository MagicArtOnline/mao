using System;
using System.Collections.Generic;
using Godot;

namespace MAO.WorldLab.Body;

/// <summary>
/// Everything that hangs on a body and comes after it: hair, scarf, coat tails. Any bone whose name begins with one of the words below is
/// moved here, chains from the inside out; a body without such bones simply has none. Each bone's end is a small weight that is pulled
/// back to where the bone rests, falls, is held by the air and does not go into the body.
/// </summary>
public sealed class Trail
{
    /// <summary>Back: pull to the rest pose (1/s²). Loss: speed lost to the air (1/s). Weight: share of gravity. Most: degrees from rest, for each bone of a chain.
    /// Hangs: how far from the pose it was made in towards straight down it rests. OnArm: it lies over the left upper arm and goes along with its swing.</summary>
    private readonly record struct Cloth(float Back, float Loss, float Weight, float Most, float Hangs = 0, bool OnArm = false);

    private static readonly (string Name, Cloth Cloth)[] Kinds =
    [
        ("hair", new(170, 15, 0.25f, 26)), ("scarf", new(38, 7, 0.55f, 45)), ("coat", new(60, 9, 0.7f, 32)), ("cloth", new(60, 9, 0.7f, 32)),
        ("tail", new(60, 9, 0.6f, 32)), ("cape_arm", new(150, 14, 0.6f, 32, 0.12f, true)), ("cape", new(48, 8, 0.75f, 38)), ("strap", new(110, 12, 0.4f, 35)),
    ];
    private const float Gravity = 9.8f, Longest = 1 / 30f, Jump = 1.5f, Usual = 0.08f;
    /// <summary>The air a moving body meets: push for each m/s, how soon it is felt (1/s; the player's shape changes speed at once, cloth must not), flutter in it and the fastest turn of a bone (rad/s).</summary>
    private const float Air = 0.9f, Felt = 7, Flutter = 0.3f, Fastest = 17;
    /// <summary>Metres round the thighs, the trunk, the head and the arm that stay free.</summary>
    private const float Thigh = 0.085f, Trunk = 0.13f, Skull = 0.10f, Arm = 0.115f;
    /// <summary>The fastest that cloth goes along with the arm under it (rad/s).</summary>
    private const float Swings = 7;
    /// <summary>Metres over the ground at which cloth lies.</summary>
    private const float Ground = 0.025f;

    private sealed class Link
    {
        public int Bone, Parent;
        public Vector3 Rest, Way;
        public Quaternion RestTurn;
        public float Length;
        public bool Hem;
        public Cloth Cloth;
        /// <summary>The side of the arm it lies on, at rest, in the space of the collarbone.</summary>
        public Vector3 Side;
        public Vector3 End, Speed, Shown;
    }

    private readonly Skeleton3D _skeleton;
    private readonly List<Link> _links = [];
    private readonly Dictionary<int, Transform3D> _shown = [];
    private readonly (int From, int To, float Wide)[] _body;
    private readonly int _collar, _shoulder, _elbow;
    private readonly Vector3 _arm;  // at rest, in the space of the collarbone
    private Vector3 _was, _moving;
    private Quaternion _swing = Quaternion.Identity;
    private float _time, _raised;
    private bool _started;

    public int Count => _links.Count;

    public Trail(Skeleton3D skeleton)
    {
        _skeleton = skeleton;
        for (int b = 0; b < skeleton.GetBoneCount(); b++)
        {
            string name = skeleton.GetBoneName(b);
            foreach ((string kind, Cloth cloth) in Kinds)
                if (name.StartsWith(kind, StringComparison.OrdinalIgnoreCase)) { Add(b, cloth); break; }
        }
        _links.Sort((a, b) => a.Bone.CompareTo(b.Bone));
        int Find(string name) => skeleton.FindBone(name);
        _body = [(Find("thigh_l"), Find("calf_l"), Thigh), (Find("thigh_r"), Find("calf_r"), Thigh), (Find("spine_01"), Find("neck_01"), Trunk), (Find("head"), Find("head"), Skull)];
        (_collar, _shoulder, _elbow) = (Find("clavicle_l"), Find("upperarm_l"), Find("lowerarm_l"));
        if (_elbow < 0) return;
        Transform3D collar = skeleton.GetBoneGlobalRest(_collar).AffineInverse();
        Vector3 shoulder = collar * skeleton.GetBoneGlobalRest(_shoulder).Origin;
        _arm = (collar * skeleton.GetBoneGlobalRest(_elbow).Origin - shoulder).Normalized();
        foreach (Link link in _links)
            link.Side = (collar * (skeleton.GetBoneGlobalRest(link.Bone) * (link.Way * link.Length)) - shoulder).Slide(_arm).Normalized();
    }

    private void Add(int bone, Cloth cloth)
    {
        Transform3D rest = _skeleton.GetBoneRest(bone);
        _skeleton.SetBonePosePosition(bone, rest.Origin);
        int[] children = _skeleton.GetBoneChildren(bone);
        Vector3 way = children.Length > 0 ? _skeleton.GetBoneRest(children[0]).Origin : rest.Basis.Inverse() * rest.Origin;
        if (way.Length() < 0.01f) way = Vector3.Down * Usual;
        _links.Add(new Link { Bone = bone, Parent = _skeleton.GetBoneParent(bone), Rest = rest.Origin, RestTurn = rest.Basis.GetRotationQuaternion(), Way = way.Normalized(), Length = way.Length(), Hem = children.Length == 0, Cloth = cloth });
    }

    /// <summary>After a jump of the scene or a reset: everything hangs at rest.</summary>
    public void StartAfresh() => _started = false;

    /// <summary>One step, after the skeleton has been posed and placed.</summary>
    public void Advance(float delta)
    {
        if (_links.Count == 0) return;
        Transform3D world = _skeleton.GlobalTransform;
        delta = Mathf.Min(delta, Longest);
        Vector3 moved = _started ? world.Origin - _was : Vector3.Zero;
        _was = world.Origin;
        // everything is carried along with the body and feels its movement only as wind
        foreach (Link link in _links) link.End += moved;
        _moving = _started ? _moving.Lerp(moved.Length() > Jump ? Vector3.Zero : moved / delta, Turns.Share(Felt, delta)) : Vector3.Zero;
        _time += delta;
        _shown.Clear();
        if (_elbow >= 0) FollowArm(world, delta);
        foreach (Link link in _links)
        {
            if (!_shown.TryGetValue(link.Parent, out Transform3D parent)) parent = world * (link.Parent < 0 ? Transform3D.Identity : _skeleton.GetBoneGlobalPose(link.Parent));
            _shown[link.Bone] = Follow(link, parent, delta);
        }
        _started = true;
    }

    private Transform3D Follow(Link link, Transform3D parent, float delta)
    {
        Quaternion resting = parent.Basis.GetRotationQuaternion() * link.RestTurn;
        if (link.Cloth.OnArm && link.Parent == _collar) resting = parent.Basis.GetRotationQuaternion() * _swing * link.RestTurn;
        Vector3 from = parent * link.Rest, way = resting * link.Way, hung = way.Slerp(Vector3.Down, Hang(link)), rest = from + hung * link.Length;
        if (!_started) (link.End, link.Speed, link.Shown) = (rest, Vector3.Zero, hung);
        Vector3 was = link.End;
        Vector3 wind = -_moving * Air * (1 + Flutter * Mathf.Sin(_time * 11 + link.Bone * 1.7f));
        link.Speed += ((rest - link.End) * link.Cloth.Back + Vector3.Down * Gravity * link.Cloth.Weight + wind) * delta;
        link.Speed *= Mathf.Exp(-link.Cloth.Loss * delta);
        Vector3 end = OffArm(Outside(link.End + link.Speed * delta), link) - from;
        Vector3 to = Near(hung, Near(link.Shown, end.Normalized(), Fastest * delta), Mathf.DegToRad(link.Cloth.Most));
        to = Near(link.Shown, Above(to * link.Length, from, _skeleton.GlobalTransform) / link.Length, Fastest * delta * 1.2f);
        link.Shown = to;
        link.End = from + to * link.Length;
        link.Speed = ((link.End - was) / delta).LimitLength(25);
        Quaternion turn = Turns.Arc(hung, to) * Turns.Arc(way, hung) * resting;
        _skeleton.SetBonePoseRotation(link.Bone, (parent.Basis.GetRotationQuaternion().Inverse() * turn).Normalized());
        return new Transform3D(new Basis(turn), from);
    }

    /// <summary>A direction no further than some angle from another.</summary>
    private static Vector3 Near(Vector3 from, Vector3 to, float most)
    {
        float off = from.AngleTo(to);
        return off > most ? from.Slerp(to, most / off) : to;
    }

    /// <summary>Cloth that comes to the ground lies down on it, away from the body, instead of hanging on through it.</summary>
    private static Vector3 Above(Vector3 way, Vector3 from, Transform3D world)
    {
        float length = way.Length(), lowest = Mathf.Clamp(world.Origin.Y + Ground - from.Y, -length, length * 0.3f);
        if (way.Y >= lowest) return way;
        Vector3 aside = from - world.Origin;
        aside = new Vector3(way.X, 0, way.Z).Normalized() + new Vector3(aside.X, 0, aside.Z).LimitLength(0.2f) * 4 - world.Basis.Z * 0.5f;
        aside = aside.LengthSquared() > 1e-6f ? aside.Normalized() : -world.Basis.Z;
        return aside * Mathf.Sqrt(Mathf.Max(length * length - lowest * lowest, 0)) + Vector3.Up * lowest;
    }

    /// <summary>How the left upper arm is turned from its rest, seen from the collarbone and without its twist, and how high it is held: 0 hanging, 1 level or higher.</summary>
    private void FollowArm(Transform3D world, float delta)
    {
        Vector3 along = (world.Basis * (_skeleton.GetBoneGlobalPose(_elbow).Origin - _skeleton.GetBoneGlobalPose(_shoulder).Origin)).Normalized();
        Quaternion swing = Turns.Arc(_arm, (world.Basis * _skeleton.GetBoneGlobalPose(_collar).Basis).Inverse() * along);
        _swing = _started ? _swing.Slerp(swing, Mathf.Min(1, Swings * delta / Mathf.Max(_swing.AngleTo(swing), 0.001f))) : swing;
        _raised = 1 - Mathf.Max(-along.Y, 0);
    }

    /// <summary>The higher the arm, the more the cloth falls on both sides of it, the hem first.</summary>
    private float Hang(Link link) => link.Cloth.Hangs + (link.Cloth.OnArm ? _raised * (link.Hem ? 0.45f : 0.15f) : 0);

    private Vector3 OffArm(Vector3 at, Link link)
    {
        if (!link.Cloth.OnArm || _elbow < 0) return at;
        Transform3D world = _skeleton.GlobalTransform;
        Vector3 side = world.Basis * _skeleton.GetBoneGlobalPose(_collar).Basis * (_swing * link.Side);
        return at + side * Mathf.Max(Arm * (link.Hem ? 1 - 0.6f * _raised : 1) - (at - world * _skeleton.GetBoneGlobalPose(_shoulder).Origin).Dot(side), 0);
    }

    private Vector3 Outside(Vector3 at)
    {
        Transform3D world = _skeleton.GlobalTransform;
        foreach ((int from, int to, float wide) in _body)
        {
            if (from < 0 || to < 0) continue;
            Vector3 near = Geometry3D.GetClosestPointToSegment(at, world * _skeleton.GetBoneGlobalPose(from).Origin, world * _skeleton.GetBoneGlobalPose(to).Origin);
            Vector3 out_ = at - near;
            if (out_.Length() < wide && out_.LengthSquared() > 1e-8f) at = near + out_.Normalized() * wide;
        }
        return at;
    }
}
