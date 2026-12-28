using MAO.Creatures;

/// <summary>Ground that changes under a creature. Each case must end with it free again within a time limit.</summary>
static class NavigationChecks
{
    private const int Limit = 1500;

    public static void Run(Harness h)
    {
        // A frightened, a calm and a barely simulated one: the player stands close, far, or beyond the full-detail distance.
        foreach (var (name, away) in new[] { ("beside a player", 12.0), ("in sight", 35.0), ("far away, as a mover", 100.0) })
        {
            Trapped(h, $"out of a pit, {name}", away, (land, at) => land.Shape(at, 2, -1, -3));
            Trapped(h, $"out of a closed ring wall, {name}", away, (land, at) => land.Shape(at, 4, 3, 3));
            Trapped(h, $"out of the ground after being buried, {name}", away, (land, at) => land.Shape(at, 3, -1, 2));
        }

        var (world, floor, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
        floor.Shape(c.Position, 1, -1, -4);
        Scene.Run(world, 30);
        h.Check(Math.Abs(c.Position.Y + 4) < 0.6, "it falls when the ground is dug away under it");

        // A dead end: a wall with two long arms between it and where it wants to go.
        (world, floor, c) = Scene.Meet(SpeciesKind.Swellhop, away: 30);
        var start = c.Position;
        SendAway(world, c);
        for (var i = -6; i <= 6; i++) Wall(floor, start + new Vec3(5, 0, i));
        for (var i = -5; i <= 5; i++) { Wall(floor, start + new Vec3(i, 0, 6)); Wall(floor, start + new Vec3(i, 0, -6)); }
        var walked = true;
        var free = false;
        var last = (At: c.Position, Step: c.LastUpdate);
        Scene.Run(world, Limit, w => w.SetPlayer(Scene.Quiet(start + new Vec3(-30, 0, 0))), _ =>
        {
            walked &= Scene.Walked(last.At, c.Position, c.LastUpdate - last.Step);
            last = (c.Position, c.LastUpdate);
            free |= Math.Abs(c.Position.X - start.X) > 7 || Math.Abs(c.Position.Z - start.Z) > 8;
        });
        h.Check(free, "it gets out of a dead end");
        h.Check(walked, "and never jumps from place to place on the way");
    }

    /// <summary>Move its group's home 40 m to the east, so it has a reason to leave.</summary>
    private static void SendAway(CreatureWorld world, Creature c) =>
        world.Regions[c.Home].Homes[(int)c.Id.Species][c.Group] = c.Position.Flat() + new Vec3(40, 0, 0);

    private static void Wall(FlatLand land, Vec3 at) => land.Shape(at, 0, -1, 3);

    private static void Trapped(Harness h, string name, double away, Action<FlatLand, Vec3> change)
    {
        var (world, land, c) = Scene.Meet(SpeciesKind.Swellhop, away);
        var start = c.Position;
        SendAway(world, c);
        change(land, start);
        var freeAfter = -1;
        for (var i = 0; i < Limit && freeAfter < 0; i++)
        {
            world.SetPlayer(Scene.Quiet(start + new Vec3(away, 0, 0)));
            world.RunStep();
            var outside = Math.Abs(c.Position.X - start.X) > 5.5 || Math.Abs(c.Position.Z - start.Z) > 5.5;
            if (outside && c.Position.Y >= -0.1 && !land.IsSolid(c.Position.Up(0.2))) freeAfter = i;
        }
        h.Check(freeAfter >= 0, $"{name}" + (freeAfter >= 0 ? $" ({freeAfter / Lab.StepsPerSecond} s)" : $" NOT within {Limit / Lab.StepsPerSecond} s: {c.Want} at {c.Position - start}, stuck {c.Stuck}"));
    }
}
