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
    /// <summary>Back: pull to the rest pose (1/s²). Loss: speed lost to the air (1/s). Weight: share of gravity. Most: degrees from rest.</summary>
    private readonly record struct Cloth(float Back, float Loss, float Weight, float Most);

    private static readonly (string Name, Cloth Cloth)[] Kinds =
    [
        ("hair", new(190, 9, 0.25f, 50)), ("scarf", new(38, 4.5f, 0.55f, 100)), ("coat", new(70, 6, 0.7f, 75)), ("cloth", new(70, 6, 0.7f, 75)), ("tail", new(60, 5, 0.6f, 80)),
    ];
    private const float Gravity = 9.8f, Longest = 1 / 30f, Jump = 1.5f, Usual = 0.08f;
    /// <summary>Metres round the thighs, the trunk and the head that stay free.</summary>
    private const float Thigh = 0.085f, Trunk = 0.13f, Skull = 0.10f;

    private sealed class Link
    {
        public int Bone, Parent;
        public Vector3 Rest, Way;
        public Quaternion RestTurn;
        public float Length;
        public Cloth Cloth;
        public Vector3 End, Speed;
    }

    private readonly Skeleton3D _skeleton;
    private readonly List<Link> _links = [];
    private readonly Dictionary<int, Transform3D> _shown = [];
    private readonly (int From, int To, float Wide)[] _body;
    private Vector3 _was;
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
    }

    private void Add(int bone, Cloth cloth)
    {
        Transform3D rest = _skeleton.GetBoneRest(bone);
        _skeleton.SetBonePosePosition(bone, rest.Origin);
        int[] children = _skeleton.GetBoneChildren(bone);
        Vector3 way = children.Length > 0 ? _skeleton.GetBoneRest(children[0]).Origin : rest.Basis.Inverse() * rest.Origin;
        if (way.Length() < 0.01f) way = Vector3.Down * Usual;
        _links.Add(new Link { Bone = bone, Parent = _skeleton.GetBoneParent(bone), Rest = rest.Origin, RestTurn = rest.Basis.GetRotationQuaternion(), Way = way.Normalized(), Length = way.Length(), Cloth = cloth });
    }

    /// <summary>After a jump of the scene or a reset: everything hangs at rest.</summary>
    public void StartAfresh() => _started = false;

    /// <summary>One step, after the skeleton has been posed and placed.</summary>
    public void Advance(float delta)
    {
        if (_links.Count == 0) return;
        Transform3D world = _skeleton.GlobalTransform;
        if (_started && world.Origin.DistanceTo(_was) > Jump)
            foreach (Link link in _links) link.End += world.Origin - _was;
        _was = world.Origin;
        delta = Mathf.Min(delta, Longest);
        _shown.Clear();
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
        Vector3 from = parent * link.Rest, way = resting * link.Way, rest = from + way * link.Length;
        if (!_started) (link.End, link.Speed) = (rest, Vector3.Zero);
        Vector3 was = link.End;
        link.Speed += ((rest - link.End) * link.Cloth.Back + Vector3.Down * Gravity * link.Cloth.Weight) * delta;
        link.Speed *= Mathf.Exp(-link.Cloth.Loss * delta);
        Vector3 end = Outside(link.End + link.Speed * delta) - from;
        float most = Mathf.DegToRad(link.Cloth.Most), off = way.AngleTo(end);
        Vector3 to = off > most ? way.Slerp(end.Normalized(), most / off) : end.Normalized();
        link.End = from + to * link.Length;
        link.Speed = ((link.End - was) / delta).LimitLength(25);
        Quaternion turn = Turns.Arc(way, to) * resting;
        _skeleton.SetBonePoseRotation(link.Bone, (parent.Basis.GetRotationQuaternion().Inverse() * turn).Normalized());
        return new Transform3D(new Basis(turn), from);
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
