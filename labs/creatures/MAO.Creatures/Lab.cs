namespace MAO.Creatures;

/// <summary>Every shared number of the experiment. They are LAB VALUES chosen to make the checks meaningful; none is a balance or product decision.</summary>
public static class Lab
{
    // Time
    public const int StepsPerSecond = 10;
    public const double StepSeconds = 1.0 / StepsPerSecond;
    /// <summary>One world day in steps (24 minutes).</summary>
    public const int StepsPerDay = 14_400;
    /// <summary>Most steps one frame may run; a slower machine slows the world down instead of falling further behind.</summary>
    public const int MaxStepsPerAdvance = 5;

    // Distances to the nearest player, in metres
    public const double FullDistance = 40;
    public const double FullLeaveDistance = 50;
    /// <summary>Nothing appears or disappears nearer than this, in any direction. A view must fade creatures out before it.</summary>
    public const double SeeDistance = 140;
    public const double PlaceDistance = 185;
    public const double LeaveDistance = 210;

    // Work per step
    public const int DefaultBudget = 120;
    public const int CostFull = 2;
    public const int CostThink = 4;
    public const int CostMover = 3;
    public const int MaxFullPerPlayer = 12;
    public const int MoverInterval = 10;
    public const int ThinkInterval = 5;
    public const int ReviewInterval = 5;
    public const int RegionDaysPerStep = 4;
    public const int NewRegionsPerStep = 2;
    /// <summary>Longest time one update may cover, in steps, after a creature had to wait for the budget.</summary>
    public const int MaxCatchUpSteps = 20;

    // Population, per world day
    public const double DeathPerDay = 0.015;
    public const double StarvePerDay = 0.15;
    public const double WanderPerDay = 0.08;
    public const double BirthPerDay = 0.12;
    /// <summary>Chance that an empty but suitable region gets a first newcomer from land that is not simulated.</summary>
    public const double NewcomerPerDay = 0.04;
    public const int MaxMovesPerDay = 3;
    public const int HomesPerRegion = 3;
    public const double HomeRadius = 5;
    public const double RoamRadius = 24;
    public const double EventRampDays = 0.5;

    // Body
    public const double HotAbove = 45;
    public const double FrozenBelow = -8;
    public const double WetAbove = 0.5;
    public const double HeatExchangePerSecond = 0.02;
    public const double DryPerSecond = 0.01;
    public const double Gravity = 9.8;
    public const double FloatHeight = 6;

    // Needs, per second
    public const double HungerRate = 1.0 / 900;
    public const double EatRate = 1.0 / 60;
    public const double FatigueRate = 1.0 / 1200;
    public const double RestRate = 1.0 / 300;
    /// <summary>Need that a creature nobody watches drifts to, and the seconds after which it is half way there.</summary>
    public const double RestingNeed = 0.35;
    public const double NeedHalfTime = 600;

    // Moving
    public const double StepUp = 0.3;
    public const double ClimbPerMetre = 0.9;
    public const double MaxDrop = 2;
    /// <summary>Ground lower than this is fallen to, not stepped to.</summary>
    public const double FallFrom = 0.6;
    public const double ScrambleHeight = 6;
    public const double ScrambleSpeed = 0.6;
    public const double DigOutSpeed = 0.5;
    /// <summary>Progress towards a goal is judged this often.</summary>
    public const int ProgressSteps = 40;
    public const int StuckToScramble = 4;
    public const int StuckToGoHome = 12;
}
