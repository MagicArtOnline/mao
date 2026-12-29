using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;

namespace MAO.Core;

/// <summary>What the body does while the world's mana reaches it (DESIGN 3.8).</summary>
public enum Posture { Moving, Resting, Focused }

/// <summary>What one tick of absorption did.</summary>
public readonly struct AbsorbResult
{
    /// <summary>Grains the store took in this tick; 0 when it is full.</summary>
    public int Grains { get; }
    /// <summary>Whole mana those grains completed.</summary>
    public int Mana { get; }
    /// <summary>True when this tick made the store one larger.</summary>
    public bool Grew { get; }
    public AbsorbResult(int grains, int mana, bool grew) { Grains = grains; Mana = mana; Grew = grew; }
}

/// <summary>The saved state of absorption and training (snapshot version 6, DESIGN 10.1). Plain data; the restorer judges it.</summary>
public sealed class AbsorptionSnapshot
{
    /// <summary>Grains taken in that do not make a whole mana yet.</summary>
    public int Remainder { get; }
    /// <summary>How much larger than <see cref="Tunables.MaxMana"/> training has made the store.</summary>
    public int CapacityGain { get; }
    /// <summary>Training towards the next larger store.</summary>
    public int Progress { get; }
    /// <summary>How deep the present concentration is.</summary>
    public int Calm { get; }
    /// <summary>Grains ever taken from each place, by its id: the account of where mana came from.</summary>
    public IReadOnlyDictionary<string, long> Taken { get; }

    public AbsorptionSnapshot(int remainder, int capacityGain, int progress, int calm, IReadOnlyDictionary<string, long> taken)
    {
        if (taken is null) throw new ArgumentNullException(nameof(taken));
        Remainder = remainder; CapacityGain = capacityGain; Progress = progress; Calm = calm;
        var copy = new Dictionary<string, long>(StringComparer.Ordinal);
        foreach (var pair in taken) copy.Add(pair.Key, pair.Value);
        Taken = new ReadOnlyDictionary<string, long>(copy);
    }
}

/// <summary>
/// Absorbing mana from the world and training the store (D112, D117, D118, D121; DESIGN 3.8). Whole ticks and whole grains only:
/// the caller says how many ticks passed, the core has no clock. A place fills the store, training makes the store itself larger,
/// and neither does the other's work.
/// </summary>
internal sealed class Absorption
{
    private int _remainder;
    private int _progress;
    private readonly SortedDictionary<string, long> _taken = new(StringComparer.Ordinal);

    public int CapacityGain { get; private set; }
    public int Calm { get; private set; }
    /// <summary>What the levels added to the store (DESIGN 3.10). Not a part of this state: training neither reads nor changes it.</summary>
    public int LevelGain { get; set; }
    public int Capacity => Tunables.MaxMana + LevelGain + CapacityGain;
    public int Remainder => _remainder;

    /// <summary>What the next larger store costs: dearer every time (D63).</summary>
    public static int TrainingCost(int gain) => Tunables.TrainingFirstCost + Tunables.TrainingCostStep * gain;

    public static int PostureFactor(Posture posture) => posture switch
    {
        Posture.Focused => Tunables.FocusedFactor,
        Posture.Resting => Tunables.RestingFactor,
        _ => Tunables.MovingFactor
    };

    /// <summary>
    /// Grains that reach the body in one tick, as the part from open ground and the part the place adds.
    /// <paramref name="reach"/> is how much of the place is felt here, in percent.
    /// </summary>
    public static (int Open, int Place) Flow(ManaPlace place, int reach, Posture posture)
    {
        var factor = PostureFactor(posture);
        var extra = Math.Max(0, place.GrainsPerTick - ManaPlaces.Open.GrainsPerTick) * Math.Clamp(reach, 0, 100) / 100;
        return (ManaPlaces.Open.GrainsPerTick * factor, extra * factor);
    }

    public AbsorbResult Tick(IManaSource store, ManaPlace place, int reach, Posture posture, bool steadyBreath)
    {
        // Only what fits is taken from the world; the rest stays where it is, so nothing is lost and nothing is owed.
        var room = store.Alive ? (long)(Capacity - store.Available) * Tunables.GrainsPerMana - _remainder : 0;
        var (open, extra) = Flow(place, reach, posture);
        var fromOpen = (int)Math.Min(open, room);
        var fromPlace = (int)Math.Min(extra, room - fromOpen);
        Take(ManaPlaces.Open.Id, fromOpen);
        Take(place.Id, fromPlace);
        _remainder += fromOpen + fromPlace;
        var whole = _remainder / Tunables.GrainsPerMana;
        _remainder %= Tunables.GrainsPerMana;
        if (whole > 0) store.Credit(whole);
        return new AbsorbResult(fromOpen + fromPlace, whole, Train(posture, steadyBreath));
    }

    private void Take(string place, int grains)
    {
        if (grains <= 0) return;
        _taken.TryGetValue(place, out var before);
        _taken[place] = before + grains;
    }

    /// <summary>
    /// Concentration deepens by itself while it is kept, faster with a steady breath, and trains once it is deep. The breath is a
    /// shorter way to the same depth, so nobody has to keep a rhythm to grow.
    /// </summary>
    private bool Train(Posture posture, bool steadyBreath)
    {
        if (posture != Posture.Focused) { Calm = 0; return false; }
        Calm = Math.Min(Tunables.DeepCalm, Calm + (steadyBreath ? Tunables.CalmPerBreathTick : Tunables.CalmPerStillTick));
        if (Calm < Tunables.DeepCalm || CapacityGain >= Tunables.MaxCapacityGain) return false;
        if (++_progress < TrainingCost(CapacityGain)) return false;
        _progress = 0;
        CapacityGain++;
        return true;
    }

    /// <summary>Null while nothing was ever absorbed or trained, so an untouched model keeps its older snapshot version.</summary>
    public AbsorptionSnapshot? Describe() =>
        _taken.Count == 0 && CapacityGain == 0 && _progress == 0 && Calm == 0 ? null : new AbsorptionSnapshot(_remainder, CapacityGain, _progress, Calm, _taken);

    /// <summary>The state a snapshot describes, or null when the rules cannot have produced it. No block means untouched.</summary>
    public static Absorption? TryRestore(AbsorptionSnapshot? saved, int mana, int levelGain = 0)
    {
        var state = new Absorption { LevelGain = levelGain };
        if (saved is null) return mana <= state.Capacity ? state : null;
        if (saved.CapacityGain < 0 || saved.CapacityGain > Tunables.MaxCapacityGain || saved.Calm < 0 || saved.Calm > Tunables.DeepCalm) return null;
        var trained = saved.CapacityGain == Tunables.MaxCapacityGain;
        if (saved.Progress < 0 || (trained ? saved.Progress != 0 : saved.Progress >= TrainingCost(saved.CapacityGain))) return null;
        state.CapacityGain = saved.CapacityGain;
        state._progress = saved.Progress;
        state.Calm = saved.Calm;
        // A full store takes nothing more in, so it never holds a part of the next mana.
        if (mana > state.Capacity || saved.Remainder < 0 || saved.Remainder >= Tunables.GrainsPerMana || (mana == state.Capacity && saved.Remainder != 0)) return null;
        state._remainder = saved.Remainder;
        foreach (var pair in saved.Taken)
        {
            if (!ManaPlaces.TryGet(pair.Key, out _) || pair.Value <= 0 || pair.Value > Tunables.MaxTakenGrains) return null;
            state._taken[pair.Key] = pair.Value;
        }
        if (saved.Remainder > 0 && saved.Taken.Count == 0) return null;
        // An empty block is not written, so it is not read either.
        return state.Describe() is null ? null : state;
    }
}
