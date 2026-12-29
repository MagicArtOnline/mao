using System.Collections.Concurrent;
using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// Carries points near the average head over to a shaped one. A point close to the skin keeps its place on the skin and its
/// distance from it; a point further out moves with everything around it. Both are kept outside of skin and clothes.
/// </summary>
public sealed class HairFit
{
    /// <summary>A place on the average skin: a triangle, the shares of its corners and the distance above it.</summary>
    private readonly record struct Hold(int A, int B, int C, float U, float V, float High, Vector3 Rest);

    private const float Cell = 0.025f, LowEnd = 0.28f, Wide = 0.34f;

    private readonly BodyData _body;
    private readonly int[] _points;
    /// <summary>Fewer points, for the coarse grid of moves.</summary>
    private readonly int[] _sparse;
    private readonly int[][] _around;
    private readonly int[] _triangles;
    private readonly Vector3[] _normals;
    private readonly ConcurrentDictionary<HairData.Style, Hold[]> _holds = new();
    // a coarse grid of places; each takes the mean move of the skin points near it
    private readonly Vector3 _corner;
    private readonly int _nx, _ny, _nz;
    private readonly (int Point, float Share)[][] _grid;

    public HairFit(BodyData body)
    {
        _body = body;
        bool Near(int i) => body.Reference[i].Y > LowEnd && Math.Abs(body.Reference[i].X) < Wide;
        bool Inside(int i) => i >= body.FaceFirst && body.Face.Kind[i - body.FaceFirst] != 0;
        _triangles = [.. body.SkinTriangles.Concat(body.UnderwearTriangles).Chunk(3).Where(t => t.All(p => Near(p) && !Inside(p))).SelectMany(t => t)];
        _points = [.. _triangles.Distinct()];
        _sparse = [.. body.Face.BodyTriangles.Concat(body.Face.Far.Where(p => !Inside(p))).Concat(body.UnderwearTriangles).Distinct().Where(Near)];
        var around = new Dictionary<int, List<int>>();
        for (int t = 0; t < _triangles.Length; t++)
        {
            if (!around.TryGetValue(_triangles[t], out List<int>? list)) around[_triangles[t]] = list = [];
            list.Add(t / 3);
        }
        _around = [.. _points.Select(p => around[p].ToArray())];
        _normals = NormalsOf(body.Reference);
        Vector3 low = new(float.MaxValue), high = new(float.MinValue);
        foreach (int p in _points) { low = Vector3.Min(low, body.Reference[p]); high = Vector3.Max(high, body.Reference[p]); }
        _corner = low - new Vector3(0.10f);
        Vector3 size = (high - low + new Vector3(0.20f)) / Cell;
        (_nx, _ny, _nz) = ((int)size.X + 2, (int)size.Y + 2, (int)size.Z + 2);
        _grid = new (int, float)[_nx * _ny * _nz][];
        Parallel.For(0, _grid.Length, i => _grid[i] = Around(_corner + Cell * new Vector3(i % _nx, i / _nx % _ny, i / (_nx * _ny))));
    }

    private Vector3[] NormalsOf(Vector3[] at)
    {
        var sum = new Vector3[at.Length];
        for (int t = 0; t < _triangles.Length; t += 3)
        {
            (int a, int b, int c) = (_triangles[t], _triangles[t + 1], _triangles[t + 2]);
            Vector3 face = Vector3.Cross(at[b] - at[a], at[c] - at[a]);
            sum[a] += face; sum[b] += face; sum[c] += face;
        }
        foreach (int p in _points) sum[p] = Vector3.Normalize(sum[p] + new Vector3(0, 1e-12f, 0));
        return sum;
    }

    private (int, float)[] Around(Vector3 place)
    {
        const int most = 20;
        var near = _sparse.Select(p => (Point: p, Far: Vector3.DistanceSquared(place, _body.Reference[p]))).OrderBy(p => p.Far).Take(most).ToArray();
        float first = near[0].Far, sum = 0;
        var shares = new (int, float)[most];
        for (int i = 0; i < most; i++)
        {
            float w = MathF.Exp((first - near[i].Far) / (0.018f * 0.018f + first * 0.25f));
            shares[i] = (near[i].Point, w);
            sum += w;
        }
        for (int i = 0; i < most; i++) shares[i].Item2 /= sum;
        return shares;
    }

    private Hold HoldOf(Vector3 p)
    {
        int best = 0;
        float far = float.MaxValue;
        for (int i = 0; i < _points.Length; i++)
        {
            float d = Vector3.DistanceSquared(p, _body.Reference[_points[i]]);
            if (d < far) (far, best) = (d, i);
        }
        Hold hold = default;
        far = float.MaxValue;
        foreach (int t in _around[best])
        {
            (int a, int b, int c) = (_triangles[3 * t], _triangles[3 * t + 1], _triangles[3 * t + 2]);
            (float u, float v) = Closest(p, _body.Reference[a], _body.Reference[b], _body.Reference[c]);
            Vector3 q = Mix(_body.Reference, a, b, c, u, v);
            float d = Vector3.DistanceSquared(p, q);
            if (d >= far) continue;
            far = d;
            Vector3 n = Vector3.Normalize(Mix(_normals, a, b, c, u, v));
            float high = Vector3.Dot(p - q, n);
            hold = new(a, b, c, u, v, high, p - q - n * high);
        }
        return hold;
    }

    private static Vector3 Mix(Vector3[] of, int a, int b, int c, float u, float v) => of[a] * (1 - u - v) + of[b] * u + of[c] * v;

    /// <summary>Shares of the second and third corner for the point of a triangle closest to p.</summary>
    private static (float U, float V) Closest(Vector3 p, Vector3 a, Vector3 b, Vector3 c)
    {
        Vector3 ab = b - a, ac = c - a, ap = p - a;
        float d00 = Vector3.Dot(ab, ab), d01 = Vector3.Dot(ab, ac), d11 = Vector3.Dot(ac, ac), d20 = Vector3.Dot(ap, ab), d21 = Vector3.Dot(ap, ac);
        float area = Math.Max(1e-16f, d00 * d11 - d01 * d01), u = (d11 * d20 - d01 * d21) / area, v = (d00 * d21 - d01 * d20) / area;
        if (u >= 0 && v >= 0 && u + v <= 1) return (u, v);
        static float Along(Vector3 p, Vector3 from, Vector3 to) => Math.Clamp(Vector3.Dot(p - from, to - from) / Math.Max(1e-16f, Vector3.DistanceSquared(from, to)), 0, 1);
        (float, float) best = default;
        float far = float.MaxValue;
        foreach ((float U, float V) e in new[] { (Along(p, a, b), 0f), (0f, Along(p, a, c)), (1 - Along(p, b, c), Along(p, b, c)) })
        {
            float d = Vector3.DistanceSquared(p, a + ab * e.U + ac * e.V);
            if (d < far) (far, best) = (d, e);
        }
        return best;
    }

    /// <summary>One shaped head, ready to take hair.</summary>
    public Head On(ShapedBody shaped, MeshPart cloth) => new(this, shaped, cloth);

    public sealed class Head
    {
        private readonly HairFit _fit;
        private readonly Vector3[] _at, _normals, _moves;
        private readonly Dictionary<(int, int, int), List<Vector3>> _cloth = [];
        private readonly float _neckY, _headY;
        private readonly Bind _head, _neck, _chest;
        private const float ClothCell = 0.02f, Reach = 0.05f, JawBack = 0.02f;
        /// <summary>Strips with more points than this fall free of the head.</summary>
        private const int LongStrip = 7;

        internal Head(HairFit fit, ShapedBody shaped, MeshPart cloth)
        {
            (_fit, _at) = (fit, shaped.Points);
            BodyData body = fit._body;
            _normals = fit.NormalsOf(_at);
            _moves = new Vector3[fit._grid.Length];
            for (int i = 0; i < _moves.Length; i++)
                foreach ((int p, float share) in fit._grid[i]) _moves[i] += (_at[p] - body.Reference[p]) * share;
            _neckY = _at[body.Joint("neck_01")].Y;
            _headY = _at[body.Joint("head")].Y;
            (_head, _neck, _chest) = (Bind.One(body.Bone("head")), Bind.One(body.Bone("neck_01")), Bind.One(body.Bone("spine_03")));
            foreach (MeshPoint p in cloth.Points)
            {
                if (p.At.Y < _neckY - 0.30f) continue;
                (int, int, int) key = Key(p.At);
                if (!_cloth.TryGetValue(key, out List<Vector3>? list)) _cloth[key] = list = [];
                list.Add(p.At);
            }
        }

        private static (int, int, int) Key(Vector3 p) => ((int)MathF.Floor(p.X / ClothCell), (int)MathF.Floor(p.Y / ClothCell), (int)MathF.Floor(p.Z / ClothCell));

        private Vector3 Move(Vector3 p)
        {
            Vector3 g = (p - _fit._corner) / Cell;
            int x = Math.Clamp((int)g.X, 0, _fit._nx - 2), y = Math.Clamp((int)g.Y, 0, _fit._ny - 2), z = Math.Clamp((int)g.Z, 0, _fit._nz - 2);
            float u = Math.Clamp(g.X - x, 0, 1), v = Math.Clamp(g.Y - y, 0, 1), w = Math.Clamp(g.Z - z, 0, 1);
            Vector3 At(int dx, int dy, int dz) => _moves[x + dx + _fit._nx * (y + dy + _fit._ny * (z + dz))];
            Vector3 low = Vector3.Lerp(Vector3.Lerp(At(0, 0, 0), At(1, 0, 0), u), Vector3.Lerp(At(0, 1, 0), At(1, 1, 0), u), v);
            Vector3 high = Vector3.Lerp(Vector3.Lerp(At(0, 0, 1), At(1, 0, 1), u), Vector3.Lerp(At(0, 1, 1), At(1, 1, 1), u), v);
            return Vector3.Lerp(low, high, w);
        }

        /// <summary>How far clothes reach out from the skin at a place.</summary>
        private float ClothOver(Vector3 skin, Vector3 n)
        {
            float most = 0;
            if (n.Y < -0.25f && skin.Z > JawBack) return 0; // below the jaw: what lies there is far away, not on top
            for (float step = 0; step < Reach; step += ClothCell)
            {
                (int x, int y, int z) = Key(skin + n * step);
                for (int dx = -1; dx <= 1; dx++)
                    for (int dy = -1; dy <= 1; dy++)
                        for (int dz = -1; dz <= 1; dz++)
                        {
                            if (!_cloth.TryGetValue((x + dx, y + dy, z + dz), out List<Vector3>? list)) continue;
                            foreach (Vector3 c in list)
                            {
                                Vector3 d = c - skin;
                                float out_ = Vector3.Dot(d, n);
                                if (out_ > most && out_ < Reach && (d - n * out_).LengthSquared() < 0.018f * 0.018f) most = out_;
                            }
                        }
            }
            return most;
        }

        /// <summary>
        /// Lays all points of a style on this head. Lift scales the distance from the skin above the jaw. "Out" receives the
        /// direction away from the skin at each point, "above" the distance from skin or cloth.
        /// </summary>
        public Vector3[] Lay(HairData.Style style, float lift, out Vector3[] outward, out float[] above)
        {
            Hold[] holds = _fit._holds.GetOrAdd(style, s => { var h = new Hold[s.Points.Length]; Parallel.For(0, h.Length, i => h[i] = _fit.HoldOf(s.Points[i].At)); return h; });
            var result = new Vector3[holds.Length];
            var away = new Vector3[holds.Length];
            var push = new float[holds.Length];
            var clear = new float[holds.Length];
            var needs = new float[holds.Length];
            var ground = new Vector3[holds.Length];
            Parallel.For(0, holds.Length, i =>
            {
                Hold h = holds[i];
                Vector3 p = style.Points[i].At, skin = Mix(_at, h.A, h.B, h.C, h.U, h.V), n = Vector3.Normalize(Mix(_normals, h.A, h.B, h.C, h.U, h.V));
                float more = 1 + (lift - 1) * FaceMap.Smooth(0.60f, 0.70f, p.Y), high = h.High * more;
                Vector3 close = skin + n * high + h.Rest, free = p + Move(p) + n * (high - h.High);
                Vector3 q = Vector3.Lerp(close, free, FaceMap.Smooth(0.004f, 0.018f, MathF.Abs(h.High) + h.Rest.Length()));
                float need = Math.Min(high, 0.03f) * 0.92f;
                // short hair and beards go into a collar; longer hair lies over it
                bool inside = h.High < 0.012f && p.Y > 0.655f || style.Group == "beard" && (h.High < 0.012f || Math.Abs(p.X) > 0.045f);
                float cover = inside ? 0 : ClothOver(skin, n) * FaceMap.Smooth(0.690f, 0.665f, p.Y);
                if (cover > 0) need = Math.Max(need, cover + 0.004f + Math.Min(h.High, 0.012f) * 0.5f);
                (result[i], away[i], ground[i], needs[i], clear[i]) = (q, n, skin, need, cover);
            });
            foreach (HairData.Strip s in style.Strips)
            {
                Vector3[]? soft = s.Count > LongStrip ? Even(style, s, result, away) : null;
                for (int i = s.First; i < s.First + s.Count; i++)
                {
                    float have = Vector3.Dot(result[i] - ground[i], away[i]);
                    push[i] = Math.Max(0, needs[i] - have);
                    clear[i] = Math.Max(have, needs[i]) - clear[i];
                }
                // a push is shared with the neighbours along the strip, so that it bends instead of breaking
                for (int round = 0; round < 2; round++)
                    for (int i = s.First; i + 1 < s.First + s.Count; i++)
                    {
                        push[i + 1] = Math.Max(push[i + 1], push[i] * 0.6f);
                        int back = 2 * s.First + s.Count - 2 - i;
                        if (back > s.First) push[back] = Math.Max(push[back], push[back + 1] * 0.6f);
                    }
                for (int i = s.First; i < s.First + s.Count; i++) result[i] += away[i] * push[i];
                soft?.CopyTo(away, s.First);
            }
            (outward, above) = (away, clear);
            return result;
        }

        /// <summary>
        /// Neighbours on a long strip can hang on very different skin, such as the rim and the hollow of an ear. This evens how
        /// far they were moved, and returns evened directions away from the head, so that no single piece of a strip folds over.
        /// </summary>
        private static Vector3[] Even(HairData.Style style, in HairData.Strip s, Vector3[] at, Vector3[] away)
        {
            int n = s.Count, first = s.First;
            var move = new Vector3[n];
            var soft = new Vector3[n];
            for (int i = 0; i < n; i++) (move[i], soft[i]) = (at[first + i] - style.Points[first + i].At, away[first + i]);
            for (int round = 0; round < 3; round++)
            {
                (Vector3 beforeMove, Vector3 beforeSoft) = (move[0], soft[0]);
                for (int i = 1; i + 1 < n; i++)
                {
                    (Vector3 m, Vector3 o) = (move[i], soft[i]);
                    move[i] = 0.25f * beforeMove + 0.5f * m + 0.25f * move[i + 1];
                    soft[i] = 0.25f * beforeSoft + 0.5f * o + 0.25f * soft[i + 1];
                    (beforeMove, beforeSoft) = (m, o);
                }
            }
            for (int i = 0; i < n; i++)
            {
                at[first + i] = style.Points[first + i].At + move[i];
                soft[i] = Vector3.Normalize(soft[i] + new Vector3(0, 1e-9f, 0));
            }
            return soft;
        }

        /// <summary>The point of the face that carries a place on the average head, or -1 below the face.</summary>
        public int FacePoint(HairData.Style style, int point)
        {
            Hold h = _fit._holds[style][point];
            int most = h.U > h.V ? (h.U > 1 - h.U - h.V ? h.B : h.A) : h.V > 1 - h.U - h.V ? h.C : h.A;
            return Math.Max(-1, most - _fit._body.FaceFirst);
        }

        public Bind BindAt(Vector3 p)
        {
            float neck = FaceMap.Smooth(_headY - 0.01f, _neckY + 0.02f, p.Y), chest = FaceMap.Smooth(_neckY + 0.02f, _neckY - 0.06f, p.Y);
            return neck <= 0 ? _head : Bind.Mix(Bind.Mix(_head, _neck, neck), _chest, chest);
        }
    }
}
