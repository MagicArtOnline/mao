#!/usr/bin/env python3
"""Measures every sound file of the game and fails on what the ear would notice: clipping, clicks at the ends of a sound or where a loop
starts again, a bed that is too loud or too quiet, an offset, silence, a file that SOURCES.json does not list or that has changed.

  python3 -I tools/sound/check.py            # one line per fault, exit 1
  python3 -I tools/sound/check.py --table    # also the numbers of every file"""
import hashlib
import json
import pathlib
import sys

import numpy as np
import pyloudnorm
import soundfile
from scipy import signal

GAME = pathlib.Path(__file__).resolve().parents[2] / "game/sound"
MOST_PEAK = -1.0
BED_LOUDNESS, BED_SPAN = -23.0, 1.0
MOST_MEGABYTES = 40.0
# The first and last sample of an effect, as a share of its peak; the step at a loop's seam, against the 99.9th percentile of all its steps.
MOST_EDGE, MOST_SEAM = 0.03, 1.5


def db(x):
    return 20 * np.log10(max(x, 1e-9))


def measure(path, kind):
    x, rate = soundfile.read(path, always_2d=True)
    peak = np.abs(signal.resample_poly(x, 4, 1, axis=0)).max()
    row = {"seconds": len(x) / rate, "peak": db(peak), "offset": np.abs(x.mean(0)).max(), "loudness": float("nan")}
    faults = []
    if peak > 10 ** (MOST_PEAK / 20): faults.append(f"true peak {db(peak):.1f} dB")
    if peak < 0.05: faults.append("silent")
    if row["offset"] > 0.003: faults.append(f"offset {row['offset']:.4f}")
    if kind in ("bed", "short loop"):
        row["loudness"] = pyloudnorm.Meter(rate).integrated_loudness(x)
        if abs(row["loudness"] - BED_LOUDNESS) > BED_SPAN: faults.append(f"loudness {row['loudness']:.1f}")
        usual = np.quantile(np.abs(np.diff(x, axis=0)), 0.999)
        # the step over the seam and how sharply the slope turns there
        seam = max(np.abs(x[0] - x[-1]).max(), np.abs((x[1] - x[0]) - (x[-1] - x[-2])).max() / 2) / usual
        row["seam"] = seam
        if seam > MOST_SEAM: faults.append(f"click at the seam ({seam:.1f})")
        power = np.cumsum((x ** 2).mean(1))
        quiet = np.sqrt((power[rate:] - power[:-rate]) / rate)
        row["swing"] = db(quiet.max()) - db(quiet.min())
    else:
        ends = max(np.abs(x[0]).max(), np.abs(x[-1]).max()) / np.abs(x).max()
        row["ends"] = ends
        if ends > MOST_EDGE: faults.append(f"click at an end ({ends:.3f})")
    return row, faults


def main():
    listed = json.loads((GAME / "SOURCES.json").read_text(encoding="utf-8"))["files"]
    there = {p.name: p for p in (GAME / "files").iterdir() if p.suffix in (".wav", ".ogg")}
    bad = [f"{n}: not in SOURCES.json" for n in there.keys() - listed.keys()] + [f"{n}: listed but missing" for n in listed.keys() - there.keys()]
    for name in sorted(there.keys() & listed.keys()):
        if hashlib.sha256(there[name].read_bytes()).hexdigest() != listed[name]["sha256"]: bad.append(f"{name}: SHA-256 differs from SOURCES.json")
        row, faults = measure(there[name], listed[name]["kind"])
        bad += [f"{name}: {fault}" for fault in faults]
        if "--table" in sys.argv: print(f"{name:28}" + "  ".join(f"{k} {v:7.3f}" for k, v in row.items()))
    size = sum(p.stat().st_size for p in there.values()) / 1e6
    if size > MOST_MEGABYTES: bad.append(f"{size:.1f} MB in all")
    for line in bad: print("FAULT", line)
    print(f"{len(there)} files, {size:.1f} MB, {len(bad)} faults")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
