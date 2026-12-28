#!/usr/bin/env python3
"""Keep the documented check counts generated, not hand-written (stdlib only).

    python3 scripts/counts.py             run the suites CI runs, rewrite the generated block in CLAUDE.md
    python3 scripts/counts.py --godot     the same, and also the Godot block (needs Godot, no Voxel Tools addon)
    python3 scripts/counts.py --check     run the suites and fail (exit 1) when a generated block differs from the
                                          printed results, or when another doc hand-writes a count (n/m)
    python3 scripts/counts.py --check --godot

CLAUDE.md is the one place with numbers; README.md and docs/ARCHITECTURE.md link to it. The suites and their
commands are the list in tools/run_all.py.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import run_all  # noqa: E402

TARGET = ROOT / "CLAUDE.md"
PROSE_DOCS = [ROOT / "README.md", ROOT / "docs" / "ARCHITECTURE.md", ROOT / "CONTRIBUTING.md"]
HAND_COUNT = re.compile(r"\b\d+/\d+\b")


def block_re(kind: str) -> re.Pattern[str]:
    return re.compile(rf"(<!-- counts:{kind}:begin[^\n]*-->\n)(.*?)(<!-- counts:{kind}:end -->)", re.S)


def render(kind: str) -> str:
    want_godot = kind == "godot"
    rows = ["| Suite | Command | Printed result |", "|---|---|---|"]
    for step in run_all.STEPS:
        if not step.in_counts or step.godot != want_godot:
            continue
        r = run_all.run_step(step)
        if r.rc != 0:
            sys.exit(f"counts: suite {step.name} failed (exit {r.rc}); fix it before generating counts")
        cell = "<br>".join(l.strip() for l in r.lines)
        rows.append(f"| {step.name} | `{step.shown}` | {cell} |")
    return "\n".join(rows) + "\n"


def main(argv: list[str]) -> int:
    check = "--check" in argv
    godot = "--godot" in argv
    if [a for a in argv if a not in ("--check", "--godot")]:
        print(__doc__)
        return 2
    if godot and run_all.addon_installed():
        print("counts: the Voxel Tools addon is installed, so test_terrain_backends prints other numbers than the "
              "documented addon-free ones; uninstall the addon or skip --godot")
        return 2
    text = TARGET.read_text(encoding="utf-8")
    new = text
    problems = []
    for kind in ("ci", "godot") if godot else ("ci",):
        m = block_re(kind).search(new)
        if not m:
            print(f"counts: no `counts:{kind}` block in {TARGET.name}")
            return 2
        body = render(kind)
        if m.group(2) != body:
            problems.append(kind)
            new = new[: m.start(2)] + body + new[m.end(2):]
    if check:
        for doc in PROSE_DOCS:
            if not doc.exists():
                continue
            t = doc.read_text(encoding="utf-8")
            for n, line in enumerate(t.splitlines(), 1):
                if HAND_COUNT.search(line):
                    problems.append(f"{doc.relative_to(ROOT).as_posix()}:{n} hand-written count: {line.strip()[:80]}")
        # CLAUDE.md prose outside the generated blocks
        stripped = re.sub(r"<!-- counts:(ci|godot):begin.*?counts:\1:end -->", "", text, flags=re.S)
        for line in stripped.splitlines():
            if HAND_COUNT.search(line):
                problems.append(f"CLAUDE.md hand-written count: {line.strip()[:80]}")
        if problems:
            for p in problems:
                print("counts: DRIFT", p if not p in ("ci", "godot") else f"generated `{p}` block differs from the printed results; run python3 scripts/counts.py" + (" --godot" if p == "godot" else ""))
            return 1
        print("counts: generated blocks match the printed results")
        return 0
    if new != text:
        TARGET.write_text(new, encoding="utf-8", newline="\n")
        print(f"counts: rewrote {', '.join(problems)} block(s) in {TARGET.name}")
    else:
        print("counts: already up to date")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
