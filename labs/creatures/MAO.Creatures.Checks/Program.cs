// Dependency-free check program; exits non-zero on a failed check.
var h = new Harness("CREATURES");
BehaviourChecks.Run(h);
NavigationChecks.Run(h);
SimulationChecks.Run(h);
PopulationChecks.Run(h);
return h.Report() ? 0 : 1;
