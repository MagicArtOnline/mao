# creatures

An **experiment** in creature life: who lives where, how individuals stay the same, how they behave, and how that can run
cheaply. It decides nothing. The two species, their names and every number ([Lab.cs](MAO.Creatures/Lab.cs),
[Species.cs](MAO.Creatures/Species.cs)) are lab values. Nothing depends on this folder; if the ideas hold, they are
rewritten elsewhere after a decision.

- `MAO.Creatures`: the library. C#, .NET 10, no engine types, no packages, no clock, no file access.
- `MAO.Creatures.Checks`: the check program. Exit code 0 means everything passed.
- `MAO.Creatures.Preview`: writes four PNG pictures.

```sh
dotnet run --project labs/creatures/MAO.Creatures.Checks -c Release
dotnet run --project labs/creatures/MAO.Creatures.Preview -c Release -- OUT_DIR [seed]
```

## How it works

| Part | Idea |
|---|---|
| [World.cs](MAO.Creatures/World.cs) | `IWorldInput` is the only view of the land. `FakeWorld` stands in for it here |
| [Population.cs](MAO.Creatures/Population.cs) | A region is remembered once a player comes near it. The land's suitability gives a capacity; once per world day its creatures die, move to a neighbouring region or are born. An emptied region is refilled slowly |
| [Values.cs](MAO.Creatures/Values.cs) | An individual is its id: species, birth region, index, generation. Traits and what it carries are computed from seed and id. Chances are functions of what they are about, never of an earlier roll |
| [CreatureWorld.cs](MAO.Creatures/CreatureWorld.cs) | Fixed steps, three levels of detail, the work budget, saving |
| [Brain.cs](MAO.Creatures/Brain.cs), [Senses.cs](MAO.Creatures/Senses.cs) | Wants are scored from needs, body and senses. A dangerous move starts with a motion and a sound, and looks for its targets only when it lands |
| [Body.cs](MAO.Creatures/Body.cs), [Navigation.cs](MAO.Creatures/Navigation.cs) | Heat, wetness, pushes, floating, falling; walking by feeling the next stride; detour, then climb, when stuck |

**Swellhop** (day): swells and hops away when approached. Heat makes it float, water keeps it down, and landing after a
flight shakes loose what it carried. **Dimlure** (night): sits with a light on, swallows small things in reach and snaps at
a player who stands too close. Heat or a hard push makes it give the things back. Neither needs to be killed for what it holds.

| Level | When | What runs |
|---|---|---|
| Full | the nearest 12 within 40 m of a player | body and motion every step, senses and wants every half second, moves |
| Mover | has a place, up to 210 m | body, wants and walking once a second |
| Numbers | everywhere else in remembered regions | one region update per world day |

A creature gets or loses its place only when it is at least 140 m from every player, in any direction. One that would appear
nearer stays a number until the player has gone. The exception is `Arrive`, before a player's first picture.

## What a Godot adapter would use

Implement `IWorldInput` over the terrain and the generator:

```csharp
double RegionSize { get; }
bool HasRegion(RegionId region);
WorldSample Sample(double x, double z, double days);   // warmth, mana, cover, water, slope, disturbance
double Light(double days);                             // 0 night .. 1 noon
double FloorBelow(Vec3 from);                          // the first surface at or below a point
bool IsSolid(Vec3 at);                                 // both must answer for the terrain as it is now
```

Then hold one `CreatureWorld`:

| Call | When |
|---|---|
| `Arrive(player)` | login, respawn or teleport, while the screen is still hidden |
| `Advance(delta, w => w.SetPlayer(...))` | every frame; the callback runs before each fixed step |
| `Placed` | every frame: position, facing, `Swell`, `Light`, `Phase`, `Conditions` of what to draw |
| `TakeEvents()` | every frame: wind-ups with their motion and sound, hits, things swallowed or dropped, deaths |
| `Heat`, `Wet`, `Push`, `Kill` | a result of magic or physics reached a creature; the spell's name is not passed |
| `PutThing`, `TakeThing`, `Things` | small loose objects that a Dimlure may swallow |
| `StartColdSpot`, `Save`, `Load` | world events and saving |

The adapter must fade creatures out before `Lab.SeeDistance`, and glide the drawn body towards `Position` because a Mover
changes it only about once a second. It holds no rules. A dropped carried item is only told as an event; making the object is the
adapter's job.

## What the checks show

Same result to the last bit for the same input, at any frame rate and in any update order; a loaded save continues exactly.
Nobody is rolled again or gives up an item twice over visits, saves and loads. Six seeds run 200 days without extinction or
overgrowth. Nothing appears near players who stand, run or are thrown across the map. Warnings come first, the budget is
kept, and creatures leave pits, ring walls, dead ends and filled ground. Counts are in [CLAUDE.md](../../CLAUDE.md#expected-results).

## Limits and open choices

- Only the fake land was tried, with regions of 96 m. Tunnels, overhangs and moving platforms were not.
- No engine, real frame time, network or animation was involved. The budget counts units of work, not milliseconds.
- Steering has no path planning. A large maze is left by climbing (up to 6 m), and that can take over a minute.
- Creatures walk through water and get wet; there is no swimming. They do not hunt or notice each other beyond keeping apart.
- A region starts full, about 15 % above where births and deaths settle later.
- Remembered regions are never forgotten, so state and save size grow with explored land.
- Open: what players may cause for good (can a species be driven out?), whether a creature a player knows may die of
  old age unseen, and how far things are visible.
- Settled elsewhere (D33): world time runs only while the world itself is running, so a closed world does not age.
