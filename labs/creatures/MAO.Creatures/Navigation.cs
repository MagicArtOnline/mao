namespace MAO.Creatures;

/// <summary>
/// Walks towards a goal by feeling the next stride, with no stored map, so digging and building take effect at once. When the
/// goal does not get nearer it tries, in order: the other side, a detour, climbing out, and going home unseen.
/// </summary>
internal static class Navigation
{
    /// <summary>Turns to try when the straight way is blocked: 0, 30, 60, 90, 120 and 150 degrees, as cosine and sine.</summary>
    private static readonly (double Cos, double Sin)[] Turns = [(1, 0), (0.866, 0.5), (0.5, 0.866), (0, 1), (-0.5, 0.866), (-0.866, 0.5)];

    private const double GoalMoved = 4;
    private const double DetourLength = 9;
    private const double PersonalSpace = 1.2;
    private const double ClimbReach = 0.6;

    /// <summary>It does not want to go anywhere, so it cannot be stuck.</summary>
    public static void Rest(Creature c, long step)
    {
        c.Progress.JudgeAt = step + Lab.ProgressSteps;
        c.Progress.Best = double.MaxValue;
        c.Progress.Stuck = 0;
        c.Progress.Detour = null;
    }

    public static void Walk(Creature c, Moment m, double speed, double seconds)
    {
        Judge(c, m);
        var p = c.Progress;
        if (p.Detour is { } d && c.Position.FlatDistance(d) < 1) p.Detour = null;

        var heading = ((p.Detour ?? c.Goal) - c.Position).FlatDirection() + KeepApart(c, m.Population);
        heading = heading.FlatDirection();
        if (heading == default) return;
        var stride = speed * seconds;
        foreach (var (cos, sin) in Turns)
        {
            var turned = new Vec3(heading.X * cos - heading.Z * sin * p.Side, 0, heading.Z * cos + heading.X * sin * p.Side);
            if (!TryStride(c, m.World.Land, turned, stride)) continue;
            c.Facing = turned;
            return;
        }
        if (p.Stuck >= Lab.StuckToScramble) StartClimb(c, m.World.Land, heading);
    }

    /// <summary>Every few seconds: did the best distance to the goal improve by a metre? If not, become more determined.</summary>
    private static void Judge(Creature c, Moment m)
    {
        var p = c.Progress;
        var distance = c.Position.FlatDistance(c.Goal);
        if (p.Goal.FlatDistance(c.Goal) > GoalMoved || p.Best == double.MaxValue)
        {
            p.Goal = c.Goal;
            p.Best = distance;
        }
        if (m.Step < p.JudgeAt) return;
        p.JudgeAt = m.Step + Lab.ProgressSteps;
        if (distance < p.Best - 1) { p.Best = distance; p.Stuck = 0; p.Detour = null; return; }
        p.Stuck++;
        p.Side = -p.Side;
        p.Detour = p.Stuck is > 1 and < Lab.StuckToScramble
            ? c.Position + Dice.Disc(m.Seed, c.Id.Key ^ (long)Dice.About.Detour, m.Step).FlatDirection() * DetourLength : null;
    }

    private static bool TryStride(Creature c, IWorldInput land, Vec3 direction, double stride)
    {
        var next = c.Position + direction * stride;
        var up = Lab.StepUp + Lab.ClimbPerMetre * stride;
        if (land.IsSolid(next.Up(up)) || land.IsSolid(next.Up(up + 0.5 * c.Traits.Size))) return false;
        var floor = land.FloorBelow(next.Up(up));
        if (c.Position.Y - floor > Lab.MaxDrop && c.Progress.Stuck < Lab.StuckToScramble) return false;
        c.Position = next with { Y = c.Position.Y - floor > Lab.FallFrom ? c.Position.Y : floor };
        return true;
    }

    /// <summary>Start to climb whatever stands in the way, if its top is within reach.</summary>
    private static void StartClimb(Creature c, IWorldInput land, Vec3 heading)
    {
        var top = (c.Position + heading * ClimbReach).Up(Lab.ScrambleHeight);
        if (land.IsSolid(top)) return;
        c.Facing = heading;
        c.Climbing = true;
        c.ClimbTo = land.FloorBelow(top);
    }

    /// <summary>One stretch of climbing: up along the wall, then over its edge. A roof or a missing wall makes it let go.</summary>
    public static void Climb(Creature c, IWorldInput land, double seconds)
    {
        var over = c.Position + c.Facing * ClimbReach;
        if (c.Position.Y >= c.ClimbTo - Lab.StepUp)
        {
            c.Climbing = false;
            if (!land.IsSolid(over with { Y = c.ClimbTo + 0.1 })) c.Position = over with { Y = Math.Max(c.ClimbTo, c.Position.Y) };
            return;
        }
        if (land.IsSolid(c.Position.Up(c.Traits.Size + 0.2)) || !land.IsSolid(over)) { c.Climbing = false; return; }
        c.Position = c.Position.Up(Lab.ScrambleSpeed * seconds);
    }

    /// <summary>A gentle push away from others of the same region that stand too close.</summary>
    private static Vec3 KeepApart(Creature c, Population population)
    {
        var push = default(Vec3);
        foreach (var other in population.Regions[c.Home].Residents.Values)
        {
            if (other == c || !other.Placed) continue;
            var gap = (c.Position - other.SeenAt).Flat();
            if (gap.Length is > 0 and < PersonalSpace) push += gap.FlatDirection() * (PersonalSpace - gap.Length);
        }
        return push;
    }
}
