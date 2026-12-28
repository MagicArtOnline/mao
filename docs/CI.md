# Continuous integration

Every workflow lives in `.github/workflows/`. Actions are pinned by full commit SHA with the version in a
comment, and Dependabot (`.github/dependabot.yml`) proposes the updates weekly. The toolchain is pinned:
`global.json` (.NET SDK 10.0.4xx, `rollForward: latestPatch`), Python 3.12, Godot 4.8 (`scripts/godot-pin.sh`).
Runner images stay `ubuntu-latest` / `windows-latest` because the matrix values are part of the required check
names; the first step of each job prints the SDK and Python versions actually used.

| Workflow | Trigger | Required on `main` | What it does |
|---|---|---|---|
| `magic-core-checks.yml` | every PR, push to `main` | yes: `magic-core (ubuntu-latest)`, `magic-core (windows-latest)` | architecture check and self-test, Markdown links, core checks, parity, game compile, terrain checks and contract. No Godot. |
| `source-ledger-checks.yml` | every PR, push to `main` | not yet (owner action, see below) | fixture arithmetic and the C# source-ledger checks, Linux and Windows. |
| `build-lab.yml` | PR / push to `main` touching the game, `lab-*` tags, manual | no | Windows export as an artifact. PRs build only. A `lab-*` tag also runs a separate `release` job (the only one with a write token) that attests build provenance and creates a pre-release. |
| `godot-tests.yml` | nightly, manual, PRs touching the game or terrain | never | the five game suites, parity live, and (separate job) the Voxel Tools backends. |
| `codeql.yml` | PR, push to `main`, weekly | no | CodeQL for Python and the workflows themselves. |

## Why the required workflows have no path filters

A required status check that is skipped by a `paths:` filter is never reported, so a PR that touches only
`.gitignore` or another workflow waits on "Expected" forever. `magic-core-checks.yml` and
`source-ledger-checks.yml` therefore run on every pull request, and `push` is limited to `main` so a PR branch is
not run twice. A new commit on a PR cancels the previous run (`concurrency`); runs on `main` are never cancelled.

To require the source ledger as well (owner action in Settings > Branches), add `source-ledger (ubuntu-latest)` and
`source-ledger (windows-latest)` to the required checks once they have appeared in a run.

## Godot tests

`tools/ci/fetch-godot.sh` downloads the pinned editor over https only and checks its SHA-512 before unzipping.
`tools/ci/godot_tests.sh` then runs the five suites with a throwaway `XDG_DATA_HOME`, and fails unless each one exits 0,
prints no `FAIL` / `SCRIPT ERROR`, and ends with exactly `RESULT N/N checks passed` for the expected `N` (kept in
the script, next to CLAUDE.md's counts). Without the git-ignored Voxel Tools addon `test_terrain_backends` runs 81
checks instead of 146; the script says so on a `SKIPPED n checks ...` line, and `--require-addon` turns the missing
addon into a failure (use it on a development machine that has the addon, and in the `voxel tools backends` job).

The Voxel Tools job fetches `GodotVoxelExtension.zip` from the upstream release over https and verifies the SHA-256
pinned in the setup script (`tools/ci/voxel-tools.sh install`) before unzipping; nothing in the archive is run except as a GDExtension
under Godot in the test steps. Cost: roughly 100 MB of Godot download (cached under `~/.cache/mao-build/dl` by
`actions/cache`) plus a few minutes per job; the first run's numbers belong here once measured.

Godot loads the Debug game assembly, so the workflow builds with `dotnet build game/MAO.WorldLab.csproj` (not
`-c Release`) before the suites.

## Release (`lab-*` tags)

The build job has a read-only token. The `release` job downloads its artifact, attests build provenance
(`gh attestation verify <zip> -R MagicArtOnline/mao`) and creates a pre-release. Restricting who may create `lab-*`
tags is a repository ruleset (owner action).
