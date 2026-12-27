#!/usr/bin/env python3
"""Parity check: GDScript reference model vs C# MAO.Core on scenarios.json.

  python3 prototypes/parity/run.py            # C# vs the committed GDScript golden file (needs dotnet only)
  python3 prototypes/parity/run.py --live     # also re-run GDScript with Godot, check golden is current, then diff
  python3 prototypes/parity/run.py --live --bridge   # also run the real C# bridge inside Godot .NET

Exit 1 on any unexpected difference. Scenarios carrying "known_divergence" must
differ (so a fixed or drifted divergence is noticed) and are reported, not failed.
Env: GODOT (standard binary), GODOT_MONO (.NET binary), DOTNET_ROOT for Godot .NET.
"""
import argparse, json, os, shutil, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROTO = HERE.parent
REPO = PROTO.parent
GOLDEN = HERE / "golden" / "gdscript.json"
SCEN = HERE / "scenarios.json"


def find(env, names, extra=()):
    if os.environ.get(env):
        return os.environ[env]
    for n in names:
        p = shutil.which(n)
        if p and "/shims/" not in p:  # mise shims fail for tools installed outside mise's bin layout
            return p
    for p in extra:
        if Path(p).exists():
            return str(p)
    return None


def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        sys.exit(f"command failed ({r.returncode}): {' '.join(map(str, cmd))}\n{r.stdout}\n{r.stderr}")
    return r


def tmp_env():
    return {**os.environ, "XDG_DATA_HOME": tempfile.mkdtemp(prefix="mao-parity-")}


def run_cs(out):
    run(["dotnet", "run", "--project", HERE / "Parity.CSharp", "--configuration", "Release", "--", SCEN, out])


def run_godot(binary, project, model, out, env=None):
    r = subprocess.run([binary, "--headless", "--path", project, "--script", HERE / "godot" / "runner.gd", "--",
                        f"--model={model}", f"--scenarios={SCEN}", f"--out={out}"],
                       capture_output=True, text=True, env=env or tmp_env(), timeout=600)
    text = r.stdout + r.stderr
    if r.returncode != 0 or "SCRIPT ERROR" in text or not Path(out).exists():
        sys.exit(f"Godot runner failed ({r.returncode}):\n{text[-3000:]}")


def diff(a, b, path=""):
    """Yield (path, a, b) for every leaf difference. 3 == 3.0, as in JSON consumers."""
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k not in a or k not in b:
                yield (f"{path}/{k}", a.get(k, "<missing>"), b.get(k, "<missing>"))
            else:
                yield from diff(a[k], b[k], f"{path}/{k}")
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            yield (path + "[len]", len(a), len(b))
        for i, (x, y) in enumerate(zip(a, b)):
            yield from diff(x, y, f"{path}[{i}]")
    elif type(a) is bool or type(b) is bool or isinstance(a, str) or isinstance(b, str) or a is None or b is None:
        if a != b or type(a) is not type(b):
            yield (path, a, b)
    elif a != b:
        yield (path, a, b)


def compare(ref_name, ref, other_name, other, known):
    bad = 0
    for sc in json.loads(SCEN.read_text())["scenarios"]:
        n = sc["name"]
        d = list(diff(ref["scenarios"][n], other["scenarios"][n]))
        if "known_divergence" in sc:
            if d:
                print(f"  KNOWN  {n}: {len(d)} differing field(s), documented")
                known.append(n)
            else:
                print(f"  FAIL   {n}: marked known_divergence but no longer differs; remove the marker")
                bad += 1
        elif d:
            bad += 1
            print(f"  FAIL   {n}")
            for p, x, y in d[:8]:
                print(f"           {p}: {ref_name}={x!r} {other_name}={y!r}")
        else:
            print(f"  ok     {n}")
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--live", action="store_true", help="re-run the GDScript model with Godot instead of trusting the golden file")
    ap.add_argument("--bridge", action="store_true", help="also run the real C# bridge in Godot .NET (needs --live tooling)")
    ap.add_argument("--update-golden", action="store_true", help="with --live: rewrite the golden file")
    args = ap.parse_args()

    scratch = Path(tempfile.mkdtemp(prefix="mao-parity-out-"))
    cs_out = scratch / "cs.json"
    run_cs(cs_out)
    cs = json.loads(cs_out.read_text())
    n = len(cs["scenarios"])
    steps = sum(len(v) for v in cs["scenarios"].values())
    failures = 0

    if args.live:
        godot = find("GODOT", ["godot"], [Path.home() / ".local/share/mise/installs/godot/4.8-stable/Godot_v4.8-stable_linux.x86_64"])
        if not godot:
            sys.exit("--live needs Godot 4.8 Standard (set GODOT)")
        gd_out = scratch / "gd.json"
        run_godot(godot, HERE / "godot", PROTO / "magic-sandbox/core/magic_model.gd", gd_out)
        gd = json.loads(gd_out.read_text())
        if args.update_golden:
            GOLDEN.write_text(json.dumps(gd, indent=1, sort_keys=True) + "\n")
            print("golden updated")
        elif list(diff(json.loads(GOLDEN.read_text()), gd)):
            print("FAIL golden file is stale relative to a live GDScript run (use --update-golden after reviewing)")
            failures += 1
    else:
        gd = json.loads(GOLDEN.read_text())

    known = []
    print(f"GDScript model ({'live' if args.live else 'golden'}) vs C# MAO.Core: {n} scenarios, {steps} steps")
    failures += compare("gd", gd, "cs", cs, known)

    if args.bridge:
        mono = find("GODOT_MONO", ["godot-mono"], [Path.home() / ".local/bin/godot-mono"])
        if not mono:
            sys.exit("--bridge needs Godot .NET (set GODOT_MONO)")
        subprocess.run([sys.executable, REPO / "prototypes/world-lab/build.py", "--mode", "dotnet"], check=True, capture_output=True)
        proj = REPO / "prototypes/world-lab/.build/dotnet"
        run(["dotnet", "build", proj / "MAO.WorldLab.csproj"])
        env = tmp_env()
        br_out = scratch / "bridge.json"
        run_godot(mono, proj, "res://core/magic_model.gd", br_out, env)
        br = json.loads(br_out.read_text())
        print(f"GDScript model vs C# bridge in Godot .NET (backend reports {br['backend']!r})")
        failures += compare("gd", gd, "bridge", br, [])

    print(f"\n{'PARITY FAILED' if failures else 'PARITY OK'}: {failures} unexpected difference(s), {len(known)} known divergence(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
