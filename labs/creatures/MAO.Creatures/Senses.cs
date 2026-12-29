namespace MAO.Creatures;

[Flags]
public enum Sense { None = 0, Sight = 1, Hearing = 2, Warmth = 4, Mana = 8 }

/// <summary>What a creature can notice. Sight and warmth need a clear line, solid ground halves hearing, mana passes through everything.</summary>
internal static class Senses
{
    public static Sense Notice(Creature c, PlayerView player, Surroundings world, double days)
    {
        var s = c.Species;
        var eye = c.Position.Up(0.5);
        var target = player.Position.Up(1);
        var distance = (target - eye).Length;
        if (distance > Math.Max(Math.Max(s.SightRange, s.HearingRange), Math.Max(s.WarmthRange, s.ManaRange))) return Sense.None;

        var clear = world.ClearBetween(eye, target);
        var here = world.Sample(player.Position.X, player.Position.Z, days);
        var light = world.Land.Light(days);
        var sight = s.SightRange * (s.DayActive ? 0.3 + 0.7 * light : 1 - 0.5 * light) * (1 - 0.7 * here.Cover);
        var warmth = s.WarmthRange * Math.Clamp((player.Warmth - here.Warmth) / 30, 0, 2);

        return (clear && distance < sight ? Sense.Sight : 0)
             | (distance < s.HearingRange * player.Noise * (clear ? 1 : 0.5) ? Sense.Hearing : 0)
             | (clear && distance < warmth ? Sense.Warmth : 0)
             | (distance < s.ManaRange * player.Mana ? Sense.Mana : 0);
    }
}
