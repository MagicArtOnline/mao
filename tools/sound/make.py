#!/usr/bin/env python3
"""Makes every sound of the game into game/sound/files and lists them in game/sound/SOURCES.json.

  python3 -I tools/sound/make.py ORIGINALS [name ...]

ORIGINALS is a folder with the four recordings of sources.json under their "original" names (fetch them from their pages; the script
checks each SHA-256). With names, only sounds whose name begins with one of them are made again; ORIGINALS may
then be "-" when none of them is a recording. Needs numpy, scipy, soundfile and
pyloudnorm; the game itself needs none of this. tools/sound/check.py measures the result."""
import hashlib
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import numpy as np
import pyloudnorm
import soundfile
from scipy import signal

import dsp
import hits
import interface
import magic
import news
import recordings
import steps
import things
import world

GAME = HERE.parents[1] / "game/sound"
# Decibels: effects to a peak, beds to a loudness and never over the bed's peak.
EFFECT_PEAK, BED_LOUDNESS, BED_PEAK = -3.0, -23.0, -3.0
OGG_QUALITY = 0.45


def true_peak(x):
    return np.abs(signal.resample_poly(x, 4, 1, axis=0)).max()


class Put:
    def __init__(self, only):
        self.only, self.rows = tuple(only), {}

    def _wanted(self, name):
        return not self.only or name.startswith(self.only)

    def _write(self, name, x, kind, source):
        path = GAME / "files" / f"{name}.{'ogg' if kind != 'effect' and kind != 'short loop' else 'wav'}"
        x = np.asarray(x, np.float32)
        if path.suffix == ".wav":
            soundfile.write(path, x, dsp.RATE, subtype="PCM_16")
        else:  # piece by piece: libsndfile overflows its stack on one long Vorbis write
            with soundfile.SoundFile(path, "w", dsp.RATE, 1 if x.ndim == 1 else 2, format="OGG", subtype="VORBIS", compression_level=1 - OGG_QUALITY) as f:
                for at in range(0, len(x), 4096): f.write(x[at:at + 4096])
        self.rows[path.name] = {"kind": kind, "from": source, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}

    def _peaked(self, x):
        x = x - x.mean(0)
        return x / true_peak(x) * 10 ** (EFFECT_PEAK / 20)

    def effect(self, name, maker, source="made by tools/sound"):
        if self._wanted(name): self._write(name, self._peaked(maker(dsp.rng_of(name))), "effect", source)

    def long_effect(self, name, maker, source="made by tools/sound"):
        if self._wanted(name):
            x = maker(dsp.rng_of(name))
            self._write(name, self._peaked((x.T * dsp.edge(len(x), 0.005, 0.15)).T), "long effect", source)

    def short_loop(self, name, maker, source="made by tools/sound"):
        if self._wanted(name): self._write(name, self._level(maker(dsp.rng_of(name))), "short loop", source)

    def bed(self, name, maker, seam=0.0, source="made by tools/sound"):
        """seam: the seconds at the end that are laid over the start; 0 when the maker's sound is round already."""
        if not self._wanted(name): return
        x = maker(dsp.rng_of(name))
        self._write(name, self._level(dsp.loop(x, seam) if seam else x), "bed", source)

    def _level(self, x):
        x = x - x.mean(0)
        most = 10 ** (BED_PEAK / 20)
        for _ in range(3):  # rounding off the few highest peaks lowers the loudness a little: measure again
            x = x * 10 ** ((BED_LOUDNESS - pyloudnorm.Meter(dsp.RATE).integrated_loudness(x)) / 20)
            over = np.abs(x) > most * 0.7
            x = np.where(over, np.sign(x) * most * (0.7 + 0.3 * np.tanh((np.abs(x) / most - 0.7) / 0.3)), x)
        return x


def main():
    if len(sys.argv) < 2: raise SystemExit(__doc__)
    (GAME / "files").mkdir(parents=True, exist_ok=True)
    sources = json.loads((HERE / "sources.json").read_text(encoding="utf-8"))
    put = Put(sys.argv[2:])
    for maker in (steps, hits, magic, world, interface, news, things): maker.make(put)
    if sys.argv[1] != "-" or not put.only: recordings.make(put, sys.argv[1], sources)
    listed = GAME / "SOURCES.json"
    old = json.loads(listed.read_text(encoding="utf-8"))["files"] if put.only and listed.exists() else {}
    out = {"recordings": {k: {f: v for f, v in row.items() if f != "original"} for k, row in sources.items()}, "files": dict(sorted({**old, **put.rows}.items()))}
    listed.write_text(json.dumps(out, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8")
    print(f"{len(put.rows)} sounds, {sum(p.stat().st_size for p in (GAME / 'files').glob('*.[ow][ga][gv]')) / 1e6:.1f} MB in all")


if __name__ == "__main__":
    main()
