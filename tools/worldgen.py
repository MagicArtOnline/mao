#!/usr/bin/env python3
"""Run the checks of the world generator lab, passing any arguments on (stdlib only).

Lives here because only tools/ may reach into labs/: CI runs it on Linux and on Windows, and equal
golden fingerprints on both prove that the generated land does not depend on the machine.
"""
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent / "labs" / "worldgen" / "MAO.WorldGen.Checks"

if __name__ == "__main__":
    extra = ["--", *sys.argv[1:]] if sys.argv[1:] else []
    sys.exit(subprocess.call([shutil.which("dotnet") or "dotnet", "run", "--project", str(PROJECT), "-c", "Release", *extra]))
