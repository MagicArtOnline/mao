#!/usr/bin/env python3
"""Run every check of the repository; the cross-platform entry point (stdlib only).

    python tools/run_all.py            what CI runs: needs the .NET SDK 10 and Python 3.12+
    python tools/run_all.py --godot    also the Godot-dependent parts (parity --live, the game build, the
                                       twenty headless game tests, terrain backends live)

Suites that build into shared folders run first, one after another; then the labs and the game tests, a few
at a time. Every suite runs even when an earlier one fails. One verdict line per suite is printed, followed by the
lines of its output that carry the counts. The exit status is 1 when any suite failed, 0 otherwise.

Environment: GODOT_MONO (the .NET build of Godot, default godot-mono), GODOT (the standard build, default
godot-std). tools/run_all.sh is a thin wrapper around this file for POSIX shells.

scripts/counts.py imports STEPS from here, so the list of suites exists once.
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PY = sys.executable or "python3"
DOTNET = shutil.which("dotnet") or "dotnet"


def godot_mono() -> str:
    return os.environ.get("GODOT_MONO") or "godot-mono"


def godot_std() -> str:
    return os.environ.get("GODOT") or "godot-std"


# a game suite with one of these has failed whatever it counted; the same rule as tools/ci/godot_tests.sh
GAME_TROUBLE = r"^(FAIL|SCRIPT ERROR)|ERROR: .*FAIL"


@dataclass
class Step:
    name: str
    shown: str  # command as a human types it (docs and counts.py use this)
    argv: list[str]
    keep: str = "last"  # "last": the last output line; otherwise a regex, matching lines are kept
    godot: bool = False  # needs Godot
    temp_user_dir: bool = False  # run with XDG_DATA_HOME in a fresh temp dir so no save is touched
    beside: bool = False  # disturbs no other suite once everything is built, so it may run next to others
    in_counts: bool = True  # counts.py records this step's result
    needs_addon_free: bool = False  # numbers differ with the Voxel Tools addon installed


def _steps() -> list[Step]:
    core = "core/MAO.Core.Checks/MAO.Core.Checks.csproj"
    terrain = "core/MAO.Terrain.Checks/MAO.Terrain.Checks.csproj"
    ledger = "core/MAO.SourceLedger.Checks/MAO.SourceLedger.Checks.csproj"
    creatures = "labs/creatures/MAO.Creatures.Checks/MAO.Creatures.Checks.csproj"
    steps = [
        Step("architecture", "python3 scripts/checks/architecture.py", [PY, "scripts/checks/architecture.py"]),
        Step("architecture-selftest", "python3 scripts/checks/architecture.py --selftest",
             [PY, "scripts/checks/architecture.py", "--selftest"]),
        Step("links", "python3 scripts/checks/links.py", [PY, "scripts/checks/links.py"]),
        Step("core-checks", f"dotnet run --project {core} -c Release",
             [DOTNET, "run", "--project", core, "-c", "Release"], keep=r"^(RESULT|LEGACY|GRAPH|SCENARIOS)"),
        Step("terrain-checks", f"dotnet run --project {terrain} -c Release",
             [DOTNET, "run", "--project", terrain, "-c", "Release"]),
        Step("character-checks", "dotnet run --project labs/character/checks/CharacterModel.Checks.csproj -c Release",
             [DOTNET, "run", "--project", "labs/character/checks/CharacterModel.Checks.csproj", "-c", "Release"],
             beside=True),
        Step("source-ledger-checks",
             f"dotnet run --project {ledger} -c Release -- contracts/source-queue/source-queue.json",
             [DOTNET, "run", "--project", ledger, "-c", "Release", "--", "contracts/source-queue/source-queue.json"]),
        Step("source-queue-fixtures", "python3 tools/source-queue/check_fixtures.py",
             [PY, "tools/source-queue/check_fixtures.py"]),
        Step("parity", "python3 tools/parity/run.py", [PY, "tools/parity/run.py"]),
        Step("terrain-contract", "python3 tools/terrain/compare.py", [PY, "tools/terrain/compare.py"]),
        Step("creature-lab", f"dotnet run --project {creatures} -c Release",
             [DOTNET, "run", "--project", creatures, "-c", "Release"], beside=True),
        Step("worldgen-checks", "python3 tools/worldgen.py", [PY, "tools/worldgen.py"], beside=True),
        # --- Godot-dependent ---
        Step("parity-live", "python3 tools/parity/run.py --live --bridge",
             [PY, "tools/parity/run.py", "--live", "--bridge"], godot=True),
        Step("game-build", "dotnet build game/MAO.WorldLab.csproj",
             [DOTNET, "build", "game/MAO.WorldLab.csproj", "-v", "q"], godot=True, in_counts=False),
    ]
    for t in ("test_world", "test_movement", "test_graph_bridge", "test_graph_persist", "test_spell_workbench", "test_looks", "test_smooth_ground", "test_hud", "test_fx", "test_inspect", "test_focus", "test_view", "test_sky_light", "test_lab_objects", "test_open_land", "test_cultivation", "test_shell", "test_sound", "test_screens", "test_terrain_backends"):
        steps.append(Step(
            t, f"godot-mono --headless --path game --script res://tests/{t}.gd",
            [godot_mono(), "--headless", "--path", "game", "--script", f"res://tests/{t}.gd"],
            keep=r"^RESULT ",  # the engine may still write warnings after it, while it closes
            godot=True, temp_user_dir=True, beside=True, needs_addon_free=(t in ("test_sky_light", "test_terrain_backends"))))
    steps.append(Step("clean-exit", "tools/ci/clean_exit.sh", ["bash", "tools/ci/clean_exit.sh"], keep=r"^(RESULT|NOT CLEAN)", godot=True, in_counts=False))
    steps.append(Step("terrain-backends", "tools/terrain/run_all.sh", ["__terrain_backends__"],
                      godot=True, in_counts=False))
    return steps


STEPS = _steps()


def addon_installed() -> bool:
    return (ROOT / "labs" / "terrain-voxeltools" / "addons" / "zylann.voxel").is_dir()


@dataclass
class Result:
    step: Step
    rc: int
    out: str
    lines: list[str] = field(default_factory=list)


def _run(argv: list[str], env: dict[str, str]) -> tuple[int, str]:
    try:
        p = subprocess.run(argv, cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except OSError as e:  # command not found, not executable
        return 127, f"cannot run {argv[0]}: {e}"
    return p.returncode, p.stdout.decode("utf-8", "replace")


def _terrain_backends(env: dict[str, str]) -> tuple[int, str]:
    """The live part of tools/terrain/run_all.sh, in Python: C# vs hand-made / Voxel Tools / hybrid on Godot."""
    if shutil.which(godot_std()) is None or not addon_installed():
        return 0, ("SKIPPED: the Voxel Tools addon or Godot is missing "
                   "(run labs/terrain-voxeltools/setup.sh to install the addon)")
    rc, out = _run([PY, "tools/terrain/compare.py", "--live"], {**env, "GODOT": godot_std()})
    last = out.strip().splitlines()[-1:] or [""]
    if rc != 0:
        return rc, out
    sh = shutil.which("bash")
    if sh is None:
        return 0, last[0] + "\nlabs/terrain-voxeltools/run_tests.sh not run (needs bash)"
    rc2, out2 = _run([sh, "labs/terrain-voxeltools/run_tests.sh", godot_std()], env)
    if rc2 != 0:
        return rc2, out2
    return 0, last[0] + "\n" + (out2.strip().splitlines() or [""])[-1]


def run_step(step: Step) -> Result:
    env = dict(os.environ)
    tmp = None
    if step.temp_user_dir:
        tmp = tempfile.mkdtemp(prefix="mao-xdg-")
        env["XDG_DATA_HOME"] = tmp
        env["APPDATA"] = tmp  # Godot's user dir on Windows
    try:
        if step.argv == ["__terrain_backends__"]:
            rc, out = _terrain_backends(env)
        else:
            rc, out = _run(step.argv, env)
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)
    if rc == 0 and step.temp_user_dir and re.search(GAME_TROUBLE, out, re.M):
        rc = 1
    lines = out.splitlines()
    if step.keep == "last":
        kept = [l for l in lines if l.strip()][-1:]
    else:
        kept = [l for l in lines if re.search(step.keep, l)]
    return Result(step, rc, out, kept)


def run_steps(steps: list[Step]) -> Iterator[Result]:
    """Results in the order of steps, whatever order they ran in."""
    done = {s.name: run_step(s) for s in steps if not s.beside}
    with ThreadPoolExecutor(max_workers=max(1, min(5, (os.cpu_count() or 1) // 2))) as pool:
        waiting = {s.name: pool.submit(run_step, s) for s in steps if s.beside}
        for step in steps:
            yield done[step.name] if step.name in done else waiting[step.name].result()


def main(argv: list[str]) -> int:
    with_godot = "--godot" in argv
    unknown = [a for a in argv if a not in ("--godot",)]
    if unknown:
        print(__doc__)
        return 2
    failed: list[str] = []
    for r in run_steps([s for s in STEPS if with_godot or not s.godot]):
        step, ok = r.step, r.rc == 0
        print(f"{'ok  ' if ok else 'FAIL'} {step.name}" + ("" if ok else f" (exit {r.rc})"))
        for l in r.lines:
            print(f"       {l}")
        if not ok:
            failed.append(step.name)
            errs = [l for l in r.out.splitlines() if re.match(rf"{GAME_TROUBLE}|^(Unhandled|.*error )", l)]
            for l in (errs or r.out.splitlines()[-5:])[:8]:
                print(f"       ! {l}")
        sys.stdout.flush()
    if failed:
        print(f"run_all: {len(failed)} suite(s) FAILED: {', '.join(failed)}")
        return 1
    print("run_all: all suites passed")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
