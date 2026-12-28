#!/usr/bin/env python3
"""Contract comparison for the Terrain port.

  python3 compare.py                    C# delta model (run live) vs committed golden traces of the Godot backends.
                                        Needs only the .NET SDK and Python. This is what CI runs.
  python3 compare.py --live             also re-run the Godot backends (godot-std, addon via setup.sh) and fail if a
                                        golden trace is stale.
  python3 compare.py --live --update-golden   rewrite golden/ after a reviewed change.

It first runs check_baseline.py (the ridge's one contract file against every GDScript copy, plus its self-test).

A "refused:?" step comes from a backend that cannot name a refusal reason (the hand-made sandbox); it matches any
"refused:<reason>" but is reported as a limitation, not hidden.
"""
import json, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CONTRACT = os.path.join(REPO, "contracts", "terrain")
GOLDEN = os.path.join(CONTRACT, "golden")
BACKENDS = ["handmade", "voxeltools", "hybrid"]
GODOT = os.environ.get("GODOT", "godot-std")

def run_csharp(tmp):
    out = os.path.join(tmp, "csharp.json")
    r = subprocess.run(["dotnet", "run", "--project", os.path.join(REPO, "core", "MAO.Terrain.Checks"), "-c", "Release", "--", "--trace", out],
                       capture_output=True, text=True)
    print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr)
    if r.returncode != 0:
        print(r.stdout); sys.exit("C# checks failed")
    return json.load(open(out))

def run_godot(name, tmp):
    out = os.path.join(tmp, name + ".json")
    r = subprocess.run([os.path.join(REPO, "labs", "terrain-voxeltools", "contract", "run_backend.sh"), name, out, GODOT], capture_output=True, text=True)
    res = [l for l in r.stdout.splitlines() if l.startswith("RESULT")]
    print(f"  godot {name}: {res[-1] if res else 'NO RESULT'}")
    if r.returncode != 0 or not os.path.exists(out):
        print(r.stdout[-2000:]); sys.exit(f"godot backend {name} failed")
    d = json.load(open(out)); d.pop("ray_latency_ms", None)
    return d

def diff(ref, other, scenario):
    out = []; limits = 0
    for i, (a, b) in enumerate(zip(ref["steps"], other["steps"])):
        if a == b: continue
        if b == "refused:?" and a.startswith("refused:"): limits += 1; continue
        out.append((i, scenario[i].get("op"), scenario[i].get("label", scenario[i].get("note", "")), a, b))
    if len(ref["steps"]) != len(other["steps"]): out.append((-1, "length", "", len(ref["steps"]), len(other["steps"])))
    return out, limits

def baseline_drift():
    """The ridge has one contract file; every GDScript copy must equal it (and the check must be able to fail)."""
    here = os.path.join(HERE, "check_baseline.py")
    bad = 0
    for extra in ([], ["--selftest"]):
        r = subprocess.run([sys.executable, here] + extra, capture_output=True, text=True)
        print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr.strip())
        if r.returncode != 0: print(r.stdout); bad += 1
    return bad

def main():
    live = "--live" in sys.argv
    scenario = json.load(open(os.path.join(CONTRACT, "terrain-contract.json")))["steps"]
    bad = baseline_drift()
    with tempfile.TemporaryDirectory() as tmp:
        cs = run_csharp(tmp)
        for name in BACKENDS:
            gpath = os.path.join(GOLDEN, name + ".json")
            golden = json.load(open(gpath)) if os.path.exists(gpath) else None
            if live:
                fresh = run_godot(name, tmp)
                if "--update-golden" in sys.argv:
                    os.makedirs(GOLDEN, exist_ok=True)
                    json.dump(fresh, open(gpath, "w"), indent=0); open(gpath, "a").write("\n")
                    golden = fresh
                elif golden != fresh:
                    print(f"  STALE golden for {name}"); bad += 1
            if golden is None: print(f"  no golden for {name}"); bad += 1; continue
            d, limits = diff(cs, golden, scenario)
            print(f"{name}: {len(cs['steps'])} steps, {len(d)} divergences from the C# delta model, {limits} refusals without a reason")
            for x in d: print("   DIVERGENCE", x); bad += 1
    print("CONTRACT", "OK" if bad == 0 else f"FAILED ({bad})")
    sys.exit(1 if bad else 0)

main()
