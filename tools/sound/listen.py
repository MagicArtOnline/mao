"""Measures a recorded walk (tour.gd): loudness of every part, peaks, clicks, silence, and how long after its start each sound is heard.

    python3 -I tools/sound/listen.py FOLDER     reads tour.wav and tour.json, writes tour.ogg, tour.txt and tour_*.png there

Needs numpy, scipy, soundfile, pyloudnorm and matplotlib.
"""
import json
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pyloudnorm
import soundfile
from scipy import signal

SHEET = 60.0          # seconds in one picture
QUIET = -60.0         # dBFS; below it for a second counts as silence
CLICK = 14.0          # a jump this many times larger than its surroundings
SHARP = ("step_", "hit_", "land", "push", "heat_small", "heat_large", "ui_press", "dig", "fill")


def db(x):
    return 20 * np.log10(np.maximum(x, 1e-9))


def clicks(mono, rate):
    """Samples whose second difference stands far above everything within 3 ms: what a cut-off wave looks like."""
    jump = np.abs(np.diff(mono, 2))
    wide = int(rate * 0.003)
    near = np.sqrt(signal.oaconvolve(jump ** 2, np.ones(2 * wide + 1) / (2 * wide + 1), mode="same").clip(1e-14))
    found = np.flatnonzero((jump > CLICK * near) & (jump > 0.004))
    return found[np.insert(np.diff(found) > rate * 0.01, 0, True)] / rate if len(found) else found


def delay(mono, rate, at):
    """Milliseconds from the moment the game started a sound to the steepest rise of the mix within the next 150 ms."""
    a = int(at * rate)
    high = mono[max(a - rate // 20, 0):a + int(rate * 0.20)]
    if len(high) < rate // 5:
        return None
    hop = rate // 500
    power = np.sqrt(np.add.reduceat(high ** 2, np.arange(0, len(high), hop)) / hop)
    rise = np.diff(db(np.maximum(power, 1e-5)), prepend=db(max(power[0], 1e-5)))
    best = int(np.argmax(rise))
    return (best * hop / rate - 0.05) * 1000 if rise[best] > 6 else None


def main(folder):
    sound, rate = soundfile.read(folder / "tour.wav", always_2d=True)
    log = json.loads((folder / "tour.json").read_text())
    mono = sound.mean(axis=1)
    meter = pyloudnorm.Meter(rate)
    lines = [f"{len(mono) / rate:.1f} s, whole {meter.integrated_loudness(sound):.1f} LUFS, true peak "
             f"{db(np.abs(signal.resample_poly(sound, 4, 1, axis=0)).max()):.1f} dBFS"]
    found = clicks(mono, rate)
    lines.append(f"clicks: {len(found)} at {[round(float(t), 2) for t in found[:30]]}")
    level = db(np.sqrt(np.mean(mono[:len(mono) // rate * rate].reshape(-1, rate) ** 2, axis=1)))
    lines.append(f"silent seconds: {[i for i, v in enumerate(level) if v < QUIET]}")
    parts = [row for row in log if "part" in row]
    lines.append("\n   time   LUFS   peak  what is heard")
    for row, after in zip(parts, parts[1:] + [{"at": len(mono) / rate}]):
        piece = sound[int(row["at"] * rate):int(after["at"] * rate)]
        loud = meter.integrated_loudness(piece) if len(piece) > rate * 0.5 else float("nan")
        peak = db(np.abs(piece).max()) if len(piece) else float("nan")
        lines.append(f"{int(row['at'] // 60)}:{row['at'] % 60:04.1f}  {loud:6.1f} {peak:6.1f}  {row['part']}")
    by_name = {}
    for row in log:
        if row.get("sound", "").startswith(SHARP):
            by_name.setdefault(row["sound"], []).append(delay(mono, rate, row["at"]))
    lines.append("\nstarted, clearly heard, milliseconds from start to its rise (median, most)")
    for name in sorted(by_name):
        heard = [v for v in by_name[name] if v is not None]
        lines.append(f"{name:18} {len(by_name[name]):3} {len(heard):3}  " + (f"{np.median(heard):6.0f} {max(heard):6.0f}" if heard else ""))
    (folder / "tour.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    with soundfile.SoundFile(folder / "tour.ogg", "w", rate, 2, format="OGG", subtype="VORBIS") as out:
        for at in range(0, len(sound), rate):
            out.write(sound[at:at + rate])
    pictures(folder, mono, rate, log)


def pictures(folder, mono, rate, log):
    for sheet in range(int(np.ceil(len(mono) / rate / SHEET))):
        first = sheet * SHEET
        piece = mono[int(first * rate):int((first + SHEET) * rate)]
        if len(piece) < rate:
            continue
        figure, (wave, tone) = plt.subplots(2, 1, figsize=(20, 9), sharex=True, height_ratios=[1, 2.4], layout="constrained")
        wave.plot(first + np.arange(len(piece)) / rate, piece, lw=0.3)
        wave.set_ylim(-1, 1)
        tone.specgram(piece, NFFT=2048, Fs=rate, noverlap=1024, xextent=(first, first + len(piece) / rate), vmin=-140, vmax=-40)
        tone.set_yscale("log")
        tone.set_ylim(40, 20000)
        for row in log:
            if "part" in row and first <= row["at"] < first + SHEET:
                wave.axvline(row["at"], color="red", lw=0.8)
                wave.text(row["at"], 0.95, row["part"][:34], rotation=90, va="top", fontsize=7)
        figure.savefig(folder / f"tour_{sheet + 1}.png", dpi=70)
        plt.close(figure)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
