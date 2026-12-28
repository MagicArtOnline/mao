#!/usr/bin/env python3
"""Drift check for the field-lab ridge: one contract, every copy compared to it.

The source of truth is core/MAO.Terrain FieldLabBaseline (C#). The C# checks fail unless
contracts/terrain/baseline-field-lab-v1.json equals what it generates, character for character. This tool then
compares every GDScript copy of the ridge with that file:

  game/adapters/ridge_generator.gd              generated HEIGHTS table (the game's Voxel Tools generator)
  labs/terrain-voxeltools/game/ridge_generator.gd  generated HEIGHTS table (lab project, cannot read game/)
  labs/terrain-sandbox/core/terrain_model.gd    frozen hand-written rectangles; read, never rewritten

  python3 tools/terrain/check_baseline.py            check (exit 1 on any difference); run by tools/terrain/compare.py, so by CI
  python3 tools/terrain/check_baseline.py --update   rewrite the generated tables from the JSON (after the C# file was regenerated)
  python3 tools/terrain/check_baseline.py --selftest perturb one cell of each copy in memory and require the check to notice

Regenerate the JSON itself with: dotnet run --project core/MAO.Terrain.Checks -c Release -- --write-baseline contracts/terrain/baseline-field-lab-v1.json

Why the lab copy stays: terrain-voxeltools is its own Godot project (res:// stops at its folder) and nothing outside
labs/ may depend on labs/ (the reverse is allowed, but the lab must keep running alone), so it cannot load the game's file.
Its table is generated and checked here instead of kept by hand. The sandbox model is frozen; it is read, not edited.
"""
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CONTRACT = os.path.join(REPO, "contracts", "terrain", "baseline-field-lab-v1.json")
TABLE_FILES = [
    os.path.join(REPO, "game", "adapters", "ridge_generator.gd"),
    os.path.join(REPO, "labs", "terrain-voxeltools", "game", "ridge_generator.gd"),
]
SANDBOX = os.path.join(REPO, "labs", "terrain-sandbox", "core", "terrain_model.gd")
BEGIN = "# BEGIN GENERATED baseline-field-lab-v1"
END = "# END GENERATED"
BLOCK = re.compile(re.escape(BEGIN) + r".*?" + re.escape(END), re.S)


def load_contract(path=CONTRACT):
    d = json.load(open(path))
    sx, sy, sz = d["size"]
    rows = d["heights"]
    assert d["schema"] == 1 and d["id"] == "field-lab-v1", "unexpected contract header"
    assert len(rows) == sx and all(len(r) == sz for r in rows), "heights is not size.x rows of size.z"
    assert all(0 <= h <= sy for r in rows for h in r), "a height is outside 0..size.y"
    return d


def block_text(d):
    sx, sy, sz = d["size"]
    flat = [h for row in d["heights"] for h in row]
    lines = [f"{BEGIN} (tools/terrain/check_baseline.py --update; source contracts/terrain/baseline-field-lab-v1.json; do not edit)",
             f"const SITE_X := {sx}", f"const SITE_Y := {sy}", f"const SITE_Z := {sz}",
             "## Column height at (x, z) is HEIGHTS[x * SITE_Z + z]; a cell is solid when y < height.",
             "const HEIGHTS: Array[int] = ["]
    for x in range(sx):
        lines.append("\t" + ", ".join(str(h) for h in flat[x * sz:(x + 1) * sz]) + ("," if x < sx - 1 else ""))
    lines += ["]", END]
    return "\n".join(lines)


def parse_table(text):
    """The generated block of a .gd file as {(x, z): height}, or None."""
    m = BLOCK.search(text)
    if not m: return None
    b = m.group(0)
    dims = {k: int(re.search(rf"const SITE_{k} := (\d+)", b).group(1)) for k in "XYZ"}
    arr = re.search(r"const HEIGHTS: Array\[int\] = \[(.*?)\]\n", b, re.S)
    nums = [int(n) for n in re.findall(r"-?\d+", arr.group(1))]
    sz = dims["Z"]
    return dims, {(i // sz, i % sz): h for i, h in enumerate(nums)}


def parse_sandbox(text):
    """The sandbox's rectangles, evaluated over the 16x16 site: {(x, z): height}."""
    base = int(re.search(r"var height := (\d+)", text).group(1))
    rects = re.findall(r"if cell\.x >= (\d+) and cell\.x <= (\d+) and cell\.z >= (\d+) and cell\.z <= (\d+): height = (\d+)", text)
    if not rects: raise ValueError("no ridge rectangles found in terrain_model.gd")
    out = {}
    for x in range(16):
        for z in range(16):
            h = base
            for a, b, c, d, v in rects:
                if int(a) <= x <= int(b) and int(c) <= z <= int(d): h = int(v)
            out[(x, z)] = h
    return out


def expected(d):
    return {(x, z): h for x, row in enumerate(d["heights"]) for z, h in enumerate(row)}


def differences(d, texts):
    """texts: {path: text}. Returns a list of human-readable differences (empty when everything agrees)."""
    want = expected(d)
    sx, sy, sz = d["size"]
    problems = []
    for path in TABLE_FILES:
        name = os.path.relpath(path, REPO)
        t = parse_table(texts[path])
        if t is None: problems.append(f"{name}: no generated block"); continue
        dims, got = t
        if (dims["X"], dims["Y"], dims["Z"]) != (sx, sy, sz): problems.append(f"{name}: SITE size {dims} != {d['size']}")
        for k in sorted(set(want) | set(got)):
            if want.get(k) != got.get(k): problems.append(f"{name}: height{k} is {got.get(k)}, contract says {want.get(k)}")
        if BLOCK.search(texts[path]).group(0) != block_text(d): problems.append(f"{name}: block text differs from what --update writes")
    got = parse_sandbox(texts[SANDBOX])
    for k in sorted(want):
        if want[k] != got.get(k): problems.append(f"{os.path.relpath(SANDBOX, REPO)}: height{k} is {got.get(k)}, contract says {want[k]}")
    return problems


def read_all():
    return {p: open(p).read() for p in TABLE_FILES + [SANDBOX]}


def update(d):
    for p in TABLE_FILES:
        s = open(p).read()
        new = block_text(d)
        s = BLOCK.sub(lambda _: new, s) if BLOCK.search(s) else s
        open(p, "w").write(s)


def selftest(d):
    """Non-vacuity: change one cell in each copy, in memory, and require the check to report it."""
    texts = read_all()
    assert not differences(d, texts), "selftest needs the real copies to agree first"
    ok = True
    for p in TABLE_FILES:
        t = dict(texts)
        m = BLOCK.search(t[p]).group(0)
        nums = list(re.finditer(r"\t(\d+(?:, \d+)*),?\n", m))
        first = nums[5]  # row x = 5
        bumped = m[:first.start(1)] + re.sub(r"^\d+", lambda n: str(int(n.group(0)) + 1), first.group(1)) + m[first.end(1):]
        t[p] = t[p].replace(m, bumped)
        found = differences(d, t)
        print(f"  perturbed {os.path.relpath(p, REPO)}: {'caught' if found else 'MISSED'} ({len(found)} differences)")
        ok &= bool(found)
    t = dict(texts)
    t[SANDBOX] = t[SANDBOX].replace("cell.x <= 10 and cell.z >= 5", "cell.x <= 11 and cell.z >= 5")
    found = differences(d, t)
    print(f"  perturbed sandbox rectangle: {'caught' if found else 'MISSED'} ({len(found)} differences)")
    ok &= bool(found)
    d2 = json.loads(json.dumps(d)); d2["heights"][5][5] += 1
    found = differences(d2, texts)
    print(f"  perturbed the contract itself: {'caught' if found else 'MISSED'} ({len(found)} differences)")
    ok &= bool(found)
    return ok


def main():
    d = load_contract()
    if "--update" in sys.argv:
        update(d); print("generated tables rewritten from", os.path.relpath(CONTRACT, REPO)); return 0
    if "--selftest" in sys.argv:
        ok = selftest(d); print("BASELINE SELFTEST", "OK" if ok else "FAILED"); return 0 if ok else 1
    problems = differences(d, read_all())
    for p in problems[:20]: print("  DRIFT", p)
    print("BASELINE", "OK (contract, game generator, lab generator and sandbox model agree on 256 columns)" if not problems else f"FAILED ({len(problems)} differences)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
