# MAO — candidate C# magic core

First engine-independent C# port of the logical slice in
[Magic Sandbox 01](../magic-sandbox/README.md), using D51 as a boundary.
Core source targets .NET Standard 2.1, with no Godot, NuGet dependencies, scene,
clock or file APIs. Its console acceptance suite targets .NET 10; this is a
test host, not a Godot runtime selection.

## Run

With a .NET 10 SDK, from this directory:

```sh
dotnet run --project MAO.Core.Checks/MAO.Core.Checks.csproj --configuration Release
```

The executable prints each check and returns exit code 1 on failure.
[GitHub Actions](../../.github/workflows/magic-core-checks.yml) is configured
to run the suite (and the parity check) on Windows and Linux. **Executed
locally on 2026-12-27 with .NET SDK 10.0.405 on Linux: 24/24 checks passed.**
The same scenarios also run against the GDScript model; see
[prototypes/parity](../parity/README.md).

## Interface

- `MagicModel.Cast`: 1–2 typed independent actions, supplied target and contact/
  reaction validity, returns per-branch applied/rejected results, debit and
  physical effect parameters. Unknown and invalid actions cannot debit mana.
- `MagicModel.Snapshot` / `TryRestore`: versioned immutable snapshot copy;
  validate named materials and all ranges before replacing state. No cast replay.
- `TryGetTarget`: returns a value, not a mutable reference into the model.

Preserves the starter slice's temporary integer costs, thermal capacity, and
two-action grammar. Adds a bounded count guard and defensive snapshot copies.
Not a complete graph system, concurrent allocator, source ledger, or
authoritative world simulation. Physical application is the responsibility
of a future Godot adapter; validating the logical effect alone does not prove
that the physical effect and debit are committed atomically in the product.

This is the production-candidate core. The original GDScript model
([Magic Sandbox](../magic-sandbox/README.md)) is a historical spike kept only as
the parity reference; the World Lab no longer uses it. Where the two differ on
purpose (cast-counter guard, typed actions, strict integers) the divergences are
listed in the [parity README](../parity/README.md).

The [World Lab](../world-lab/README.md) is a generated Godot .NET project with an
explicit ProjectReference to MAO.Core and a C# bridge. It ran headless on Godot
4.8 .NET on 2026-12-27 (24/24 lab tests); CI compiles it but does not run Godot.
