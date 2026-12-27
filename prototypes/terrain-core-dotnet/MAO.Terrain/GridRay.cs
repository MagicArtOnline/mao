using System;

namespace MAO.Terrain
{
    /// <summary>Amanatides-Woo walk over unit cells. Reports the first air-to-solid transition along the segment.</summary>
    public static class GridRay
    {
        public static RayHit? Cast(Func<Cell, bool> isSolid, Vec3 from, Vec3 to)
        {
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
