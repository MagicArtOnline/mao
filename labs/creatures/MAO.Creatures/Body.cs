namespace MAO.Creatures;

/// <summary>Needs, heat, water and motion. All of it follows from the state of the body and the place it is in.</summary>
internal static class Body
{
    private const double LongestStride = 0.5; // seconds of movement checked at once
    private const double ArriveDistance = 1.5;

    // Swellhop buoyancy
    private const double LiftFrom = 40;
    private const double LiftFull = 70;
    private const double RiseSpeed = 1.4;

    /// <summary>Let <paramref name="seconds"/> pass for one placed creature.</summary>
    public static void Update(Creature c, Moment m, double seconds)
    {
        var here = m.World.Sample(c.Position.X, c.Position.Z, m.Days);
        Exchange(c, here, seconds);
        Needs(c, here, m, seconds);

        var frozen = c.Conditions.HasFlag(Conditions.Frozen);
        var lift = c.Id.Species == SpeciesKind.Swellhop && !frozen
            ? Math.Clamp((c.Temperature - LiftFrom) / (LiftFull - LiftFrom), 0, 1) * (1 - 0.8 * c.Wetness) : 0;
        c.Floating = lift > 0.05;
        c.Swell = Ease(c.Swell, c.Phase == MovePhase.WindUp && c.Id.Species == SpeciesKind.Swellhop ? 1 : lift, seconds * 2);
        var lit = c.Id.Species == SpeciesKind.Dimlure && c.Want == Want.Lure && !frozen && c.Phase != MovePhase.WindUp;
        c.Light = Ease(c.Light, lit ? 0.4 + 0.6 * here.Mana : 0, seconds);

        var strides = Math.Max(1, (int)Math.Ceiling(seconds / LongestStride));
        for (var i = 0; i < strides; i++) Move(c, m, seconds / strides, lift, frozen);
    }

    /// <summary>What became of a creature that was only counted for a while: its needs drift to a normal level, its body to the air.</summary>
    public static void CatchUp(Creature c, double seconds, in WorldSample here)
    {
        if (c.LastUpdate == Creature.NeverPlaced) c.Temperature = here.Warmth;
        var share = seconds / (seconds + Lab.NeedHalfTime);
        c.Hunger += (Lab.RestingNeed - c.Hunger) * share;
        c.Fatigue += (Lab.RestingNeed - c.Fatigue) * share;
        c.Wetness *= 1 - share;
        c.Temperature += (here.Warmth - c.Temperature) * share;
        c.Alarm *= 1 - share;
    }

    private static void Exchange(Creature c, in WorldSample here, double seconds)
    {
        c.Temperature += (here.Warmth - c.Temperature) * Math.Min(1, Lab.HeatExchangePerSecond * (1 + 2 * c.Wetness) * seconds);
        var standsInWater = here.Water > 0.6 && !c.Airborne && !c.Floating;
        c.Wetness = standsInWater ? 1 : Math.Max(0, c.Wetness - Lab.DryPerSecond * seconds * (c.Temperature > Lab.HotAbove ? 4 : 1));
    }

    private static void Needs(Creature c, in WorldSample here, Moment m, double seconds)
    {
        var there = c.Position.FlatDistance(c.Goal) < 4;
        var eats = there && (c.Want == Want.Feed || (c.Want == Want.Lure && here.Mana > 0.2));
        c.Hunger = Math.Clamp(c.Hunger + seconds * (eats ? -Lab.EatRate : Lab.HungerRate), 0, 1);
        c.Fatigue = Math.Clamp(c.Fatigue + seconds * (c.Want == Want.Rest && there ? -Lab.RestRate : Lab.FatigueRate), 0, 1);
        c.Alarm = Math.Max(0, c.Alarm - seconds / 6);
    }

    private static double Ease(double from, double to, double most) => from + Math.Clamp(to - from, -most, most);

    private static void Move(Creature c, Moment m, double seconds, double lift, bool frozen)
    {
        var land = m.World.Land;
        if (land.IsSolid(c.Position.Up(0.2)))
        {
            // The ground closed over it (somebody filled the hole): push up until free.
            c.Position = c.Position.Up(Lab.DigOutSpeed * seconds);
            c.Velocity = default;
            if (!land.IsSolid(c.Position.Up(0.2))) m.Tell(new(m.Step, EventKind.DugOut, c.Id, c.Position, "breaks out of the ground", "falling earth"));
            return;
        }

        if (c.Climbing && !frozen && !c.Floating) { Navigation.Climb(c, land, seconds); return; }
        c.Climbing = false;

        var floor = land.FloorBelow(c.Position.Up(Lab.StepUp));
        if (c.Floating)
        {
            c.Airborne = true;
            Glide(c, land, seconds);
            c.Velocity = c.Velocity.Flat() * Math.Max(0, 1 - 0.3 * seconds);
            var target = floor + lift * Lab.FloatHeight;
            var next = c.Position with { Y = Ease(c.Position.Y, target, RiseSpeed * seconds) };
            if (!land.IsSolid(next.Up(c.Traits.Size))) c.Position = next;
            return;
        }
        if (c.Airborne || c.Position.Y > floor + Lab.FallFrom)
        {
            Glide(c, land, seconds);
            c.Velocity = c.Velocity.Up(-Lab.Gravity * seconds);
            floor = land.FloorBelow(c.Position.Up(Lab.StepUp));
            var y = c.Position.Y + c.Velocity.Y * seconds;
            c.Airborne = y > floor;
            c.Position = c.Position with { Y = Math.Max(y, floor) };
            if (!c.Airborne) c.Velocity = c.Velocity.Flat() * 0.3;
            return;
        }

        if (c.Velocity.Flat().Length > 0.2)
        {
            Glide(c, land, seconds);
            c.Velocity = c.Velocity.Flat() * Math.Max(0, 1 - (frozen ? 0.8 : 4) * seconds); // ice slides
        }
        c.Position = c.Position with { Y = Ease(c.Position.Y, land.FloorBelow(c.Position.Up(Lab.StepUp)), Math.Max(4 * seconds, 0.4)) };
        if (frozen || c.Phase != MovePhase.None || c.Position.FlatDistance(c.Goal) < ArriveDistance) { Navigation.Rest(c, m.Step); return; }
        var hurry = c.Want is Want.Avoid or Want.Comfort ? 1.6 : 1;
        Navigation.Walk(c, m, c.Species.WalkSpeed * c.Traits.Speed * hurry, seconds);
    }

    /// <summary>Move by the flat velocity, or stop against something solid.</summary>
    private static void Glide(Creature c, IWorldInput land, double seconds)
    {
        var flat = c.Velocity.Flat() * seconds;
        if (flat == default) return;
        var next = c.Position + flat;
        // Low steps are ridden over; anything higher than the body stops it.
        if (land.IsSolid(next.Up(0.5 * c.Traits.Size)) || land.IsSolid(next.Up(Lab.StepUp))) c.Velocity = new Vec3(0, c.Velocity.Y, 0);
        else c.Position = next;
    }
}
