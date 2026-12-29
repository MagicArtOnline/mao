"""The few recordings by others, all CC0 (game/sound/SOURCES.json): cut, cleaned, brought to one rate."""
import hashlib
import pathlib

import numpy as np
import soundfile
from scipy import signal

from dsp import RATE, edge, high, low, samples

SEAM = 2.0
# Where the blackbird sings one phrase and rests: seconds from and to.
PHRASES = 8


def read(folder, row):
    path = pathlib.Path(folder) / row["original"]
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != row["original_sha256"]: raise SystemExit(f"{path.name}: not the file that was checked")
    x, rate = soundfile.read(path, always_2d=True)
    return signal.resample_poly(x, RATE, rate, axis=0) if rate != RATE else x


def phrases(x):
    """The blackbird's phrases with rests before and after them, the clearest first."""
    x = high(x.mean(1), 1250, 6)
    level = np.sqrt(np.maximum(signal.fftconvolve(x ** 2, np.ones(samples(0.05)) / samples(0.05), "same"), 0))
    loud = level > level.max() * 0.035
    edges = np.flatnonzero(np.diff(loud.astype(int), prepend=0, append=0))
    parts = []
    for a, b in edges.reshape(-1, 2):
        if parts and a - parts[-1][1] < samples(0.38): parts[-1][1] = b
        else: parts.append([a, b])
    parts = [p for p in parts if samples(1.0) < p[1] - p[0] < samples(4.5)]
    parts.sort(key=lambda p: -np.abs(x[p[0]:p[1]]).max())
    out = []
    for a, b in sorted(parts[:PHRASES]):
        piece = x[max(a - samples(0.04), 0): b + samples(0.12)]
        out.append(piece * edge(len(piece), 0.03, 0.1))
    return out


def make(put, folder, rows):
    bird = read(folder, rows["blackbird"])
    for i, piece in enumerate(phrases(bird)): put.effect(f"bird_blackbird_{i + 1}", lambda _rng, p=piece: p, source="blackbird")
    near, far = read(folder, rows["stream"]), read(folder, rows["rill"])
    put.bed("stream", lambda _rng: low((0.7 * near[samples(8):samples(25)].mean(1) / near.std() + far[samples(8):samples(25)].mean(1) / far.std()), 12000), SEAM, source="stream rill")
    stone = high(read(folder, rows["splash"]).mean(1), 90)
    cut = stone[samples(1.06): samples(2.5)]
    fade = np.linspace(1, 0, len(cut)) ** 1.5
    put.effect("splash_1", lambda _rng: cut * fade * edge(len(cut), 0.004, 0.2), source="splash")
