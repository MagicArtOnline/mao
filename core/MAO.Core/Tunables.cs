using System;

namespace MAO.Core;

/// <summary>
/// Marks a prototype constant as a lab tunable and names the DESIGN section that calls it temporary. The tunables
/// check lists every marked constant with its value and keeps the table in DESIGN section 14 equal to this file.
/// </summary>
[AttributeUsage(AttributeTargets.Field)]
public sealed class TunableAttribute : Attribute
{
    public string Design { get; }
    public TunableAttribute(string design) { Design = design; }
}

/// <summary>
/// Every prototype number of the core in one place (#34). All of them are lab-only working assumptions of the
/// prototype (AGENTS.md): none is a balance or product decision, and none may be presented as approved without a
/// D-record in the plan repository. Other code refers to these constants (MagicModel, GraphLimits keep their old
/// public names as aliases), so a value is written exactly once. Changing a value changes the tunables table in
/// docs/magic-graph/DESIGN.md section 14, and the check refuses a build where the two differ.
/// </summary>
public static class Tunables
{
    // ---- Cost and effect constants (DESIGN 3.3) ----

    /// <summary>Size of the untrained mana store (DESIGN 3.3); training adds to it (DESIGN 3.8).</summary>
    [Tunable("3.3")] public const int MaxMana = 100;
    /// <summary>Mana debited by one applied heat action (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int HeatCost = 2;
    /// <summary>Mana debited by one applied push action (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int PushCost = 1;
    /// <summary>Heat energy of one heat action; the temperature delta is this divided by the target's capacity (DESIGN 3.3, OPEN-2).</summary>
    [Tunable("3.3")] public const int HeatEnergy = 20;
    /// <summary>Highest temperature a target may reach; heat beyond it is a ThermalLimit refusal and a snapshot above it is refused (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int MaxTemperature = 200;
    /// <summary>Impulse reported by one applied push action (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const float PushImpulse = 3.0f;
    /// <summary>Starting temperature of every target and the lowest temperature a restore accepts (DESIGN 3.3, 10.2).</summary>
    [Tunable("3.3")] public const int InitialTemperature = 20;
    /// <summary>Heat capacity of the target "amber" (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int AmberHeatCapacity = 2;
    /// <summary>Heat capacity of the target "slate" (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int SlateHeatCapacity = 4;
    /// <summary>Heat capacity of the immovable target "bench" (DESIGN 3.3).</summary>
    [Tunable("3.3")] public const int BenchHeatCapacity = 10;
    /// <summary>Heat capacity of the lab body "crate" (DESIGN 3.7). Like every body below: a temporary lab value, not balance.</summary>
    [Tunable("3.7")] public const int CrateHeatCapacity = 4;
    /// <summary>Heat capacity of the lab body "barrel", an empty cask (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int BarrelHeatCapacity = 5;
    /// <summary>Heat capacity of the lab body "log" (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int LogHeatCapacity = 5;
    /// <summary>Heat capacity of the lab body "sack" (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int SackHeatCapacity = 2;
    /// <summary>Heat capacity of the lab body "jar", empty and stoppered (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int JarHeatCapacity = 2;
    /// <summary>Heat capacity of the lab body "pebble", the smallest loose stone (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int PebbleHeatCapacity = 1;
    /// <summary>Heat capacity of the lab body "cobble", the middle loose stone (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int CobbleHeatCapacity = 2;
    /// <summary>Heat capacity of the lab body "boulder", the largest loose stone (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int BoulderHeatCapacity = 8;
    /// <summary>Heat capacity of the lab body "lantern" (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int LanternHeatCapacity = 2;
    /// <summary>Heat capacity of the immovable lab body "wall", the hut: walls, roof and chimney (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int WallHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "rock", the big split rock (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int RockHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "post", the lantern's post (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int PostHeatCapacity = 5;
    /// <summary>Heat capacity of the lab body "bucket", empty (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int BucketHeatCapacity = 2;
    /// <summary>Heat capacity of the immovable lab body "hearth", the fire place: ring of stones, burning wood and tripod; the pot over it is a zone of its own (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int HearthHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "mast", the instrument mast (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int MastHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "bridge" (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int BridgeHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "woodpile", the stacked firewood (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int WoodpileHeatCapacity = 10;
    /// <summary>Heat capacity of the immovable lab body "shelter", the thermometers' housing (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int ShelterHeatCapacity = 6;
    /// <summary>Heat capacity of the immovable lab body "gauge", the rain gauge (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int GaugeHeatCapacity = 4;
    /// <summary>Heat capacity of the immovable lab body "rail", a stretch of fence (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int RailHeatCapacity = 6;
    /// <summary>Heat capacity of the immovable lab body "pole", a marked measuring pole (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int PoleHeatCapacity = 3;
    /// <summary>Heat capacity of the immovable lab body "outcrop", half-buried rocks (DESIGN 3.7).</summary>
    [Tunable("3.7")] public const int OutcropHeatCapacity = 10;
    /// <summary>Heat capacity of the thermal zone "potside", the contact surface of the lab pot (DESIGN 3.6, D145). A lab profile, not a calibration.</summary>
    [Tunable("3.6")] public const int PotSideHeatCapacity = 3;
    /// <summary>Heat capacity of the thermal zone "potbase", the underside of the lab pot (DESIGN 3.6, D145).</summary>
    [Tunable("3.6")] public const int PotBaseHeatCapacity = 6;
    /// <summary>Heat capacity of the zone "water", the interior of the lab pot: not reachable by touch, so never read and never heated (DESIGN 3.6, D145).</summary>
    [Tunable("3.6")] public const int WaterHeatCapacity = 12;

    // ---- Counters and the beat clock (DESIGN 7.4, 10.2) ----

    /// <summary>Largest cast counter; a cast at the bound is refused with CounterLimit (DESIGN 7.4).</summary>
    [Tunable("7.4")] public const int MaxCastCount = 1_000_000_000;
    /// <summary>Largest beat the model accepts; keeps beat plus a wait inside int range (DESIGN 7.4, 10.2).</summary>
    [Tunable("7.4")] public const int MaxBeat = 1_000_000_000;

    // ---- Source ledger lab profiles (opt-in, docs/magic-graph/SOURCE-SEAM.md; D143) ----

    /// <summary>Lab rate per boundary of the "unbound" ledger profile: as large as the pool, so it never limits (SOURCE-SEAM).</summary>
    [Tunable("8.7")] public const int LedgerRateUnbound = MaxMana;
    /// <summary>Lab rate per boundary of the "paced" ledger profile: room for one heat and one push, not two heats (SOURCE-SEAM).</summary>
    [Tunable("8.7")] public const int LedgerRatePaced = 3;
    /// <summary>Lab rate per boundary of the "narrow" ledger profile: smaller than one heat, so a heat can never be served (SOURCE-SEAM).</summary>
    [Tunable("8.7")] public const int LedgerRateNarrow = 1;
    /// <summary>Applications (a boundary, then each cast in it) the ledger can number inside one beat: window = beat times this plus a sequence (SOURCE-SEAM).</summary>
    [Tunable("8.7")] public const int SourceWindowsPerBeat = 1 << 20;
    /// <summary>Connections one ledger-backed model may register over its lifetime, the world connection included; the ledger has no disconnection (SOURCE-SEAM).</summary>
    [Tunable("8.7")] public const int MaxSourceConnections = 1024;

    // ---- Observation bands (DESIGN 4.3, OPEN-1) ----

    /// <summary>First temperature of the "warm" band; "cold" is 0 up to one below this (DESIGN 4.3, OPEN-1).</summary>
    [Tunable("4.3")] public const int BandWarmFrom = 50;
    /// <summary>First temperature of the "hot" band; "hot" ends at <see cref="MaxTemperature"/> (DESIGN 4.3, OPEN-1).</summary>
    [Tunable("4.3")] public const int BandHotFrom = 100;
    /// <summary>Boundaries a typed observation stays usable after the boundary it was sampled at; older, a recall of it is unknown (DESIGN 3.6, D141, D145).</summary>
    [Tunable("3.6")] public const int ObservationValidBeats = 3;

    // ---- Graph bounds (DESIGN 6, PT-6) ----

    /// <summary>Most nodes in a graph (DESIGN 6 check 3).</summary>
    [Tunable("6")] public const int MaxNodes = 24;
    /// <summary>Most edges in a graph (DESIGN 6 check 4).</summary>
    [Tunable("6")] public const int MaxEdges = 48;
    // ---- Absorption and training (DESIGN 3.8). One tick is a tenth of a second in the lab; the core only counts ticks. ----

    /// <summary>Parts of one mana that absorption counts in (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int GrainsPerMana = 12_000;
    /// <summary>Grains per tick of ordinary ground: about one mana in twelve seconds on the move (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int OpenGroundGrains = 100;
    /// <summary>Grains per tick between the old roots: the slow, safe strong place (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int OldRootsGrains = 500;
    /// <summary>Grains per tick at the meteor shard in the frozen stain (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int FrostStainGrains = 1_000;
    /// <summary>Times the place's rate while walking, working or casting (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int MovingFactor = 1;
    /// <summary>Times the place's rate while standing still (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int RestingFactor = 2;
    /// <summary>Times the place's rate while sitting and breathing (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int FocusedFactor = 4;
    /// <summary>The depth of concentration at which training begins (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int DeepCalm = 300;
    /// <summary>Depth one tick of sitting still adds: half a minute to the bottom (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int CalmPerStillTick = 1;
    /// <summary>Depth one tick with a steady breath adds (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int CalmPerBreathTick = 3;
    /// <summary>Ticks of deep concentration that make the store larger by one the first time (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int TrainingFirstCost = 300;
    /// <summary>Ticks each further one costs more than the one before (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int TrainingCostStep = 60;
    /// <summary>The most that training alone adds to the store (DESIGN 3.8).</summary>
    [Tunable("3.8")] public const int MaxCapacityGain = 30;
    /// <summary>Largest total a snapshot may say was taken from one place (DESIGN 10.2); a bound against damage, not a rule.</summary>
    [Tunable("10.2")] public const long MaxTakenGrains = 1_000_000_000_000_000;

    // ---- Things and the bag (DESIGN 3.9); the numbers of each kind are the rows of ItemKinds ----

    /// <summary>The weight a bag takes, in grams (DESIGN 3.9).</summary>
    [Tunable("3.9")] public const int BagGrams = 30_000;
    /// <summary>Places in a bag; a bound for the page and the save, seldom met before the weight is (DESIGN 3.9).</summary>
    [Tunable("3.9")] public const int BagPlaces = 40;
    /// <summary>Kinds that lie ready beside the tool (DESIGN 3.9).</summary>
    [Tunable("3.9")] public const int QuickPlaces = 2;
    /// <summary>Things that may lie or grow about at once (DESIGN 3.9); an engineering bound.</summary>
    [Tunable("3.9")] public const int MaxThings = 96;
    /// <summary>Mana in one fresh splinter of the meteor shard (DESIGN 3.9).</summary>
    [Tunable("3.9")] public const int SplinterMana = 15;
    /// <summary>Largest number of one kind a snapshot may account for (DESIGN 10.2); a bound against damage, not a rule.</summary>
    [Tunable("10.2")] public const int MaxItemAccount = 1_000_000;

    // ---- Experience and level (DESIGN 3.10, D61, D62, D66). All of them lab values; the plan has not decided any. ----

    /// <summary>Experience for heating a material the first time; every kind of deed gives half as much each further time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int HeatDeed = 20;
    /// <summary>Experience for bringing a material to the hot band the first time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int HotDeed = 25;
    /// <summary>Experience for pushing a material the first time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int PushDeed = 20;
    /// <summary>Experience for reading the warmth of a material the first time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int ReadDeed = 15;
    /// <summary>Experience for cutting or filling ground the first time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int ShapeDeed = 15;
    /// <summary>Experience for reaching full calm in a place the first time (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int CalmDeed = 50;
    /// <summary>Experience for entering a land the first time; nothing after that (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int LandDeed = 60;
    /// <summary>Experience for finding a strong place; nothing after that (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int PlaceDeed = 80;
    /// <summary>Experience from level 1 to level 2 (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int LevelFirstCost = 60;
    /// <summary>Experience each further level costs more than the one before (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int LevelCostStep = 30;
    /// <summary>How much each level adds to the store, in percent of the store the levels have made so far; the factor is open in the plan (D61) (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int LevelStorePercent = 5;
    /// <summary>Where the store of the levels ends; an engineering bound, far beyond any level this lab can give, and no ceiling on levels (DESIGN 3.10).</summary>
    [Tunable("3.10")] public const int LargestStore = 1_000_000;
    /// <summary>Different deeds a character may have; a bound against damage, not a rule (DESIGN 10.2).</summary>
    [Tunable("10.2")] public const int MaxDeeds = 512;
    /// <summary>Times one deed is counted (DESIGN 10.2).</summary>
    [Tunable("10.2")] public const int MaxDeedCount = 1_000_000_000;
    /// <summary>Latest moment a deed may carry, in seconds since 1970 (DESIGN 10.2): the end of the year 9999.</summary>
    [Tunable("10.2")] public const long LatestStamp = 253_402_300_799;

    /// <summary>Longest path in nodes (DESIGN 6 check 16).</summary>
    [Tunable("6")] public const int MaxDepth = 12;
    /// <summary>Shortest wait in beats (DESIGN 6 check 9).</summary>
    [Tunable("6")] public const int MinWaitBeats = 1;
    /// <summary>Longest wait in beats (DESIGN 6 check 9).</summary>
    [Tunable("6")] public const int MaxWaitBeats = 10;
    /// <summary>Instances that may be active at once (DESIGN 7.4).</summary>
    [Tunable("7.4")] public const int MaxActiveInstances = 4;
    /// <summary>Longest node id, port id or cell id (DESIGN 6 check 5).</summary>
    [Tunable("6")] public const int MaxIdLength = 16;
    /// <summary>Finished instances kept in memory for inspection only; never saved (DESIGN 7.4, 14).</summary>
    [Tunable("7.4")] public const int MaxRetainedDone = 64;
    /// <summary>Most times one wait@2 fires its out edge, and the largest product of repeats along any path (DESIGN 3.5, OPEN-5).</summary>
    [Tunable("3.5")] public const int MaxRepeat = 16;
    /// <summary>Distinct memory cells a graph may name, remember@2 and recall@1 together (DESIGN 3.5, OPEN-7).</summary>
    [Tunable("3.5")] public const int MaxCells = 4;
    /// <summary>Deliveries one instance may hold at once in a version 3 snapshot (DESIGN 10.2).</summary>
    [Tunable("10.2")] public const int MaxPendingPerInstance = 64;
    /// <summary>Most params on one node (DESIGN 6 check 4a).</summary>
    [Tunable("6")] public const int MaxParamsPerNode = 8;
    /// <summary>Longest schema, kind, param key, string param value or edge endpoint in UTF-16 units (DESIGN 6 check 4a).</summary>
    [Tunable("6")] public const int MaxTextLength = 64;
    /// <summary>Longest validation "where" text; a longer one is cut (DESIGN 6 check 4a).</summary>
    [Tunable("6")] public const int MaxWhereLength = 80;
}
