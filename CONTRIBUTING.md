# Contributing to MAO (code)

This repository holds the **code**: the engine-independent C# core, the Godot adapters, the shared acceptance
data and the experiments. Read [README.md](README.md), [AGENTS.md](AGENTS.md) (the rules, written for people
and agents alike) and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (the one dependency rule) first.

## Licence status: none is chosen

No licence has been chosen for this repository. In plain terms:

- **All rights are reserved by the owner.** Nobody may copy, reuse, modify or redistribute the code or data
  outside what the law and GitHub's rules allow.
- The repository is public, so you can read it. Under GitHub's Terms of Service you may view it and fork it
  *on GitHub* (a fork stays inside GitHub's service); that grant does not let you use the code elsewhere.
- **Contributions need the owner's agreement before they are merged.** Without a licence or a contributor
  agreement, a contribution is not automatically licensed to anyone, so open an issue first and wait for a
  yes before sending a large change. Opening a pull request does not by itself grant any rights.
- No licence and no contributor agreement is proposed here; that is the owner's decision.

The design repository, `MagicArtOnline/mao-plan`, is **private**. Links into it (for example D-records such as
D140) answer 404 unless you are on the team. Everything you need to build and check this repository is here.

## Set up

You need the .NET SDK 10 and Python 3.12 or newer. Godot 4.8 is optional (see below). Everything is headless;
there is no GPU or display requirement.

### Linux

```sh
# .NET SDK 10: your distribution's package, Microsoft's install script or a version manager
dotnet --version        # 10.0.x
python3 --version       # 3.12 or newer
git clone https://github.com/MagicArtOnline/mao.git && cd mao
python3 tools/run_all.py
```

If `dotnet` cannot find its runtime (a version-manager shim), set `DOTNET_ROOT` to the SDK's root.

### macOS

```sh
brew install --cask dotnet-sdk   # or the installer from https://dotnet.microsoft.com/download ; needs version 10
brew install python@3.12 git
dotnet --version && python3 --version
git clone https://github.com/MagicArtOnline/mao.git && cd mao
python3 tools/run_all.py
```

### Windows (PowerShell)

```powershell
winget install Microsoft.DotNet.SDK.10 Python.Python.3.12 Git.Git
dotnet --version; python --version
git clone https://github.com/MagicArtOnline/mao.git; cd mao
python tools/run_all.py
```

On Windows the Python command is `python` (CI uses it); `python3` is the name on Linux and macOS. The `.sh`
scripts need a bash (Git for Windows ships one: use Git Bash). `tools/run_all.py` itself needs no shell.
`.gitattributes` makes every checkout use LF line endings, so `core.autocrlf` does not matter.

These setup commands are the ones the maintainers used or the vendors document; the Windows and macOS lines have
**not** been run by the maintainers on a fresh machine (CI runs the dotnet and Python checks on `windows-latest`
and `ubuntu-latest`, never on macOS). If one fails for you, say so in an issue.

### Godot (optional)

Only the headless game tests, `parity --live` and the terrain backends need Godot **4.8**. The CI never
downloads it. You need two builds: the standard one (GDScript labs) and the **.NET** one (the game). Expose them
as `godot-std` and `godot-mono` on `PATH`, or point `GODOT` and `GODOT_MONO` at the binaries.

- Windows and macOS: download both from <https://godotengine.org/download/archive/4.8-stable/>.
- Linux: the same download works. `scripts/build-windows.sh` (it exports the Windows build of the game) also
  downloads the **.NET** editor of the pinned release, verifies its SHA-512 and leaves it under
  `~/.cache/mao-build/`; you may reuse that binary as `godot-mono`. It is Linux only and does not fetch the
  standard build.

Run Godot tests with a temporary user directory so no save is touched (`tools/run_all.py` does this for you):
`XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --path game --script res://tests/test_world.gd`.

## Run the checks

```sh
python3 tools/run_all.py            # what CI runs; python tools/run_all.py on Windows
python3 tools/run_all.py --godot    # also the parts that need Godot
```

It runs every suite even if one fails, prints one verdict line per suite and exits 1 if any failed.
`tools/run_all.sh` is a thin wrapper. Expected counts are in [CLAUDE.md](CLAUDE.md) (generated there; do not
copy numbers into other documents).

## Required checks and branches

- `main` is protected by two required status checks: **`magic-core (ubuntu-latest)`** and
  **`magic-core (windows-latest)`**, the two jobs of `.github/workflows/magic-core-checks.yml`. Do not rename
  those jobs. Other workflows (`Source ledger checks`, `Build lab`) run on the paths they watch.
- Work on a topic branch, open a pull request, and let both checks go green.
  Several people or agents on one machine each use their own `git worktree`.
- Commits are small and say why. Reference the issue (`Refs #12`). Use the GitHub noreply address as your
  commit email; never commit secrets, personal data, machine-specific paths or private design text copied from
  `mao-plan`.
- A change to a scenario or golden under `contracts/` changes together with the design text it comes from, and the
  commit message says why. A change to a persisted format is a new version plus a migration.
- If you add or change a check, run `python3 scripts/counts.py` (and `--godot` if you can) to refresh the
  generated counts in `CLAUDE.md`; `python3 scripts/counts.py --check` fails when they are stale.
- Never claim a check passed that you did not run; say what is unverified.

## Godot `.uid` files: commit them

Since Godot 4.4 every script has a sidecar `<script>.gd.uid` holding its unique id; the engine uses these ids so
references between resources survive renames and moves
([ResourceUID](https://docs.godotengine.org/en/stable/classes/class_resourceuid.html)). Godot's own
[version control page](https://docs.godotengine.org/en/stable/tutorials/best_practices/version_control_systems.html)
lists only `.godot/` (and `*.translation`) as files to leave out, so `.uid` files are committed.

**The rule here: commit every `.uid` file, ignore none.** We use Godot 4.8, so all of this applies; the game's
C# nodes get `.cs.uid` files too. When you add a script, open its project once headless to create the file and
commit both:

```sh
XDG_DATA_HOME="$(mktemp -d)" godot-std  --headless --editor --quit --path labs/terrain-sandbox   # GDScript projects
XDG_DATA_HOME="$(mktemp -d)" godot-mono --headless --editor --quit --path game                   # the game
git status          # new *.uid files are expected; commit them with the script
```

Never delete a `.uid` file to "tidy up": a scene or resource that refers to the script by uid would then fall
back to its path.

## Reporting a security problem

Do not open a public issue; see [SECURITY.md](SECURITY.md).
