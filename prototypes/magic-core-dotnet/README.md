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
to run the suite on Windows and Linux. **The SDK is not installed in the
current workspace. This port and its 24 checks have not been compiled or
executed locally.** See the workflow result before accepting the gate.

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

The original GDScript sandbox remains runnable until the actual Godot .NET
adapter is connected and parity tests run. Do not keep two production
implementations: retire the temporary one after the replacement passes.

The [World Lab](../world-lab/README.md) has a generated Godot .NET project with an explicit reference to MAO.Core and a candidate C# bridge. CI also builds that adapter; runtime validation remains pending.
