using MAO.Core;

if (args.Length == 2 && args[0] == "--emit-legacy-golden")
{
    LegacyGolden.Emit(args[1]);
    return 0;
}

if (args.Length == 1 && args[0] == "--emit-tunables")
{
    Console.Write(TunablesChecks.Begin + "\n" + TunablesChecks.Table() + TunablesChecks.End + "\n");
    return 0;
}

// Dependency-free executable acceptance suite; exits non-zero on failed checks.
var checks = 0;
var failures = 0;
void Check(bool ok, string label)
{
    checks++;
    Console.WriteLine($"{(ok ? "PASS" : "FAIL")} {label}");
    if (!ok) failures++;
}

var heat = new[] { SpellAction.Heat };
var push = new[] { SpellAction.Push };
var both = new[] { SpellAction.Heat, SpellAction.Push };
var m = new MagicModel();
var result = m.Cast(heat, "amber", true);
Check(result[0].Status == CastStatus.Applied && result[0].HeatEnergy == 20 &&
      m.Mana == 98 && m.TryGetTarget("amber", out var amber) && amber.Temperature == 30,
    "heat transfers dose, debits once (SA09)");
m.Cast(heat, "slate", true);
Check(m.TryGetTarget("slate", out var slate) && slate.Temperature == 25, "different heat capacity");
result = m.Cast(push, "amber", false);
Check(result[0].Status == CastStatus.OutOfContact && m.Mana == 96, "no contact no cost");
result = m.Cast(heat, "missing", true);
Check(result[0].Status == CastStatus.NoTarget && m.Mana == 96, "missing target no cost");
result = m.Cast(both, "bench", true);
Check(result[0].Status == CastStatus.Applied && result[1].Status == CastStatus.InvalidMovementOrReaction &&
      result[1].ManaCost == 0 && m.Mana == 94 && m.TryGetTarget("bench", out var bench) && bench.Temperature == 22,
    "independent heat branch succeeds on immovable target (D135)");
var old = m.Snapshot();
Check(m.TryRestore(new MagicSnapshot(1, 1, old.CastCount, old.Targets)), "setup low-mana committed snapshot");
result = m.Cast(both, "amber", true);
Check(result[0].Status == CastStatus.InsufficientMana && result[1].Status == CastStatus.Applied &&
      result[1].Impulse == 3 && m.Mana == 0, "funded independent push succeeds despite heat failure");
result = m.Cast(push, "amber", true);
Check(result[0].Status == CastStatus.InsufficientMana && m.Mana == 0, "empty account cannot go negative");
old = m.Snapshot();
Check(m.TryRestore(new MagicSnapshot(1, 10, old.CastCount, old.Targets)), "setup reaction check");
result = m.Cast(push, "amber", true, false);
Check(result[0].Status == CastStatus.InvalidMovementOrReaction && m.Mana == 10, "missing reaction anchor");
result = m.Cast(new[] { SpellAction.Unknown, SpellAction.Heat }, "amber", true);
Check(result[0].Status == CastStatus.UnknownAction && result[1].Status == CastStatus.Applied && m.Mana == 8,
    "unknown branch does not block valid independent branch");
result = m.Cast(new[] { SpellAction.Heat, SpellAction.Heat }, "amber", true);
Check(result[0].Status == CastStatus.InvalidRecipe && m.Mana == 8, "duplicate branches rejected");
Check(m.Cast(null, "amber", true)[0].Status == CastStatus.InvalidRecipe, "null recipe rejected");
var original = m.Snapshot();
var targets = original.Targets.ToDictionary(pair => pair.Key, pair => pair.Value);
targets["amber"] = new TargetState(200, 2, true);
Check(m.TryRestore(new MagicSnapshot(1, 8, original.CastCount, targets)), "thermal cap setup");
result = m.Cast(heat, "amber", true);
Check(result[0].Status == CastStatus.ThermalLimit && m.Mana == 8, "thermal limit no debit");
var saved = m.Snapshot();
var copy = new MagicModel();
Check(copy.TryRestore(saved) && copy.Mana == saved.Mana && copy.CastCount == saved.CastCount &&
      copy.TryGetTarget("amber", out var restored) && restored.Temperature == 200, "snapshot round trip without cast replay");
Check(!copy.TryRestore(new MagicSnapshot(1, -1, saved.CastCount, saved.Targets)) && copy.Mana == 8,
    "invalid mana no mutation");
targets["amber"] = new TargetState(30, 999, true);
Check(!copy.TryRestore(new MagicSnapshot(1, 8, saved.CastCount, targets)) &&
      copy.TryGetTarget("amber", out restored) && restored.HeatCapacity == 2, "material constants immutable");
Check(!copy.TryRestore(new MagicSnapshot(9, 8, saved.CastCount, saved.Targets)), "version mismatch");
var untouched = m.Snapshot();
m.Cast(push, "amber", true);
Check(untouched.Mana == 8 && m.Mana == 7, "previous snapshot remains unchanged");
var snapshotTargets = untouched.Targets.ToDictionary(pair => pair.Key, pair => pair.Value);
var immutable = new MagicSnapshot(1, 8, 0, snapshotTargets);
snapshotTargets.Clear();
Check(immutable.Targets.Count == 3, "snapshot defensively copies incoming container");
Check(copy.TryRestore(new MagicSnapshot(1, 100, MagicModel.MaxCastCount, saved.Targets)) &&
      copy.Cast(heat, "amber", true)[0].Status == CastStatus.CounterLimit && copy.Mana == 100,
    "cast counter bounded");
var shared = new MagicModel();
Check(shared.TrySpend(3) && shared.Mana == 97, "validated world debit shares mana");
Check(!shared.TrySpend(0) && !shared.TrySpend(-1) && !shared.TrySpend(98) && shared.Mana == 97,
    "invalid or unfunded world debit does not mutate balance");
Console.WriteLine($"RESULT {checks - failures}/{checks} checks passed");

// Legacy equivalence: Cast must keep reproducing the table captured from the pre-graph implementation.
var (goldenTotal, goldenBad, goldenSamples) = LegacyGolden.Verify(Path.Combine(AppContext.BaseDirectory, "legacy-golden.txt"));
foreach (var sample in goldenSamples) Console.WriteLine("  DIFF " + sample);
Console.WriteLine($"LEGACY-GOLDEN {goldenTotal - goldenBad}/{goldenTotal} rows equal");

var validatorOk = ValidatorChecks.Run();
var runtimeOk = GraphChecks.Run();
var repeatOk = RepeatMemoryChecks.Run();
var editorOk = EditorChecks.Run();
var persistOk = PersistenceChecks.Run();
var hostileOk = HostileChecks.Run();
var fuzzOk = FuzzChecks.Run();
var replayOk = ReplayChecks.Run();
var tunablesOk = TunablesChecks.Run();
var schedulerOk = SchedulerChecks.Run(Path.Combine(AppContext.BaseDirectory, "legacy-golden.txt"));
var ledgerOk = LedgerChecks.Run(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json"));
var thermalOk = ThermalChecks.Run();
var bodiesOk = BodyChecks.Run();
var absorptionOk = AbsorptionChecks.Run();
var itemsOk = ItemChecks.Run();
var growthOk = GrowthChecks.Run();

// Graph scenarios (contracts/spell-graph/SCENARIOS.json), copied next to the executable by the csproj.
var (scenPassed, scenTotal) = ScenarioRunner.Run(Path.Combine(AppContext.BaseDirectory, "SCENARIOS.json"), Console.Out);
Console.WriteLine($"SCENARIOS {scenPassed}/{scenTotal} passed");
return failures == 0 && goldenBad == 0 && validatorOk && runtimeOk && repeatOk && editorOk && persistOk && hostileOk && fuzzOk && replayOk && tunablesOk && schedulerOk && thermalOk && bodiesOk && absorptionOk && itemsOk && growthOk && ledgerOk && scenPassed == scenTotal ? 0 : 1;
