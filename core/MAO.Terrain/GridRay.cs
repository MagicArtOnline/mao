using System;

namespace MAO.Terrain
{
    /// <summary>Amanatides-Woo walk over unit cells. Reports the first air-to-solid transition along the segment.</summary>
    public static class GridRay
    {
        /// <summary>Largest coordinate magnitude accepted; beyond it (or NaN, Infinity) the answer is "no hit", never an exception.</summary>
        public const double MaxCoordinate = 1e12;

        /// <summary>
        /// Walk without a site box: every cell the segment visits is asked of <paramref name="isSolid"/>. Non-finite or
        /// huge (above <see cref="MaxCoordinate"/>) input gives null.
        /// </summary>
        public static RayHit? Cast(Func<Cell, bool> isSolid, Vec3 from, Vec3 to) => Walk(isSolid, from, to);

        /// <summary>
        /// Same, for a site that spans [0, size) on each axis and is air outside (the Terrain port's contract): the segment is first
        /// clipped to the site grown by one cell, so a start far outside the site still finds the ground it flies into, and the walk
        /// never needs more steps than the site is wide. A segment that misses the grown box has no hit.
        /// </summary>
        public static RayHit? Cast(Func<Cell, bool> isSolid, Vec3 from, Vec3 to, int sizeX, int sizeY, int sizeZ)
        {
            if (!Finite(from) || !Finite(to)) return null;
            double dx = to.X - from.X, dy = to.Y - from.Y, dz = to.Z - from.Z;
            double t0 = 0, t1 = 1;
            if (!Slab(from.X, dx, -1, sizeX + 1, ref t0, ref t1) || !Slab(from.Y, dy, -1, sizeY + 1, ref t0, ref t1) ||
                !Slab(from.Z, dz, -1, sizeZ + 1, ref t0, ref t1))
                return null;
            var a = t0 > 0 ? new Vec3(from.X + dx * t0, from.Y + dy * t0, from.Z + dz * t0) : from;
            var b = t1 < 1 ? new Vec3(from.X + dx * t1, from.Y + dy * t1, from.Z + dz * t1) : to;
            return Walk(isSolid, a, b);
        }

        private static bool Finite(Vec3 v) =>
            Math.Abs(v.X) <= MaxCoordinate && Math.Abs(v.Y) <= MaxCoordinate && Math.Abs(v.Z) <= MaxCoordinate; // false for NaN too

        private static bool Slab(double p, double d, double lo, double hi, ref double t0, ref double t1)
        {
            if (d == 0) return p >= lo && p <= hi;
            var a = (lo - p) / d; var b = (hi - p) / d;
            if (a > b) { var x = a; a = b; b = x; }
            if (a > t0) t0 = a;
            if (b < t1) t1 = b;
            return t0 <= t1;
        }

        private static RayHit? Walk(Func<Cell, bool> isSolid, Vec3 from, Vec3 to)
        {
            if (!Finite(from) || !Finite(to)) return null;
            double dx = to.X - from.X, dy = to.Y - from.Y, dz = to.Z - from.Z;
            var cx = (int)Math.Floor(from.X); var cy = (int)Math.Floor(from.Y); var cz = (int)Math.Floor(from.Z);
            int sx = Math.Sign(dx), sy = Math.Sign(dy), sz = Math.Sign(dz);
            double tx = Next(from.X, dx, sx, cx), ty = Next(from.Y, dy, sy, cy), tz = Next(from.Z, dz, sz, cz);
            double ddx = sx == 0 ? double.PositiveInfinity : Math.Abs(1.0 / dx);
            double ddy = sy == 0 ? double.PositiveInfinity : Math.Abs(1.0 / dy);
            double ddz = sz == 0 ? double.PositiveInfinity : Math.Abs(1.0 / dz);
            var prev = new Cell(cx, cy, cz);
            var inside = isSolid(prev);
            var guard = 0;
            while (guard++ < 100000)
            {
                var t = Math.Min(tx, Math.Min(ty, tz));
                if (t > 1.0) return null;
                if (tx <= ty && tx <= tz) { cx += sx; tx += ddx; }
                else if (ty <= tz) { cy += sy; ty += ddy; }
                else { cz += sz; tz += ddz; }
                var cur = new Cell(cx, cy, cz);
                var solid = isSolid(cur);
                if (solid && !inside)
                    return new RayHit(new Vec3(from.X + dx * t, from.Y + dy * t, from.Z + dz * t), cur, prev);
                inside = solid;
                prev = cur;
            }
            return null;
        }

        private static double Next(double p, double d, int s, int c)
        {
            if (s == 0) return double.PositiveInfinity;
            var boundary = s > 0 ? c + 1 : c;
            return (boundary - p) / d;
        }
    }
}
