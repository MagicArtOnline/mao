"""Bakes the shared strand picture of all hair (data/textures/hair.png) from thousands of modelled strands.

    blender -b --factory-startup -t 3 -P tools/blender/hair_atlas.py

Channels: red = height of the strand in its lock, green = chance per strand, blue = lean of the strand against the length
of the strip (0.5 = straight along it), alpha = cover. In every tile hair runs from the top (root) to the bottom (tip).
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pictures  # noqa: E402
from tiles import HEIGHT, TILES, WIDTH  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "data" / "textures" / "hair.png"
STEPS = 48
rng = np.random.default_rng(20)
T = np.linspace(0, 1, STEPS)


def smooth(low: float, high: float, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


class Tile:
    """Collects strands in tile space: x 0 to 1 across, y 0 (root) to 1 (tip); widths in pixels of the finished picture."""

    def __init__(self, name: str):
        self.x0, self.y0, self.w, self.h = TILES[name]
        self.strands: list = []

    def add(self, x, y, high, width, inside: bool = True) -> None:
        """inside=False is for tiles that repeat or that keep their own margins."""
        if inside:
            x, y = 0.03 + 0.94 * np.clip(x, 0, 1), np.clip(y, 0.002, 0.985)
        px, py = self.x0 + x * self.w, self.y0 + y * self.h
        lean = np.arctan2(np.gradient(px), np.abs(np.gradient(py)) + 1e-6) / np.pi + 0.5
        chance = rng.random()
        points = np.stack([px, HEIGHT - py, high * 4 + chance * 0.05], axis=1)
        values = np.stack([np.clip(high, 0, 1), np.full_like(high, chance), lean], axis=1)
        self.strands.append((points, np.maximum(width, 0) / 2, values))


def lock(tile: Tile, centre: float, half: float, count: int, width: float, start=(0.0, 0.0), end=(0.8, 1.0), gather=0.65,
         wave=0.0, turns=2.0, phase=None, base=0.12, loose=0.02) -> None:
    """One lock: strands side by side at the root that draw together towards its tip."""
    phase = rng.random() * 6.3 if phase is None else phase
    drift = rng.normal(0, 0.25 * half)
    for _ in range(count):
        s = np.clip(rng.normal(0, 0.5), -1, 1)
        t0, t1 = rng.uniform(*start), rng.uniform(*end)
        t = t0 + (t1 - t0) * T
        close = 1 - gather * smooth(0.25, 1.0, t)
        x = centre + s * half * close + drift * t * t + wave * np.sin(t * turns * 6.283 + phase + 0.5 * s) * smooth(0, 0.25, t)
        x = x + loose * np.sin(t * rng.uniform(3, 9) + rng.random() * 6.3) * t
        high = base + (1 - base) * max(0, 1 - s * s) * rng.uniform(0.55, 1.0)
        thick = width * rng.uniform(0.7, 1.25) * (1 - smooth(0.72, 1.0, T) * 0.85) * (0.25 + 0.75 * smooth(0, 0.18, T) if t0 > 0.004 else 1)
        tile.add(x, t, np.full(STEPS, high), thick)


def fill(tile: Tile, count: int, width: float, end=(0.7, 0.9), wave=0.0, turns=2.0) -> None:
    """Low strands behind the locks, so that no light comes through where the strip should be closed."""
    for i in range(count):
        x0, t1 = (i + rng.random()) / count, rng.uniform(*end)
        t = t1 * T
        x = 0.5 + (x0 - 0.5) * (1 - 0.12 * smooth(0.4, 1, t)) + wave * np.sin(t * turns * 6.283 + 1 + x0)
        tile.add(x, t, np.full(STEPS, rng.uniform(0.05, 0.25)), width * rng.uniform(0.8, 1.3) * (1 - 0.8 * smooth(0.75, 1, T)))


def dense(name: str, locks: int, wave: float, turns: float) -> Tile:
    tile = Tile(name)
    fill(tile, 46, 4.5, wave=wave, turns=turns)
    for i in range(locks):
        lock(tile, (i + 0.5) / locks + rng.normal(0, 0.03), 0.75 / locks, 26, 2.3, end=(0.72, 1.0), wave=wave, turns=turns, phase=1.0 + i * 0.35)
    return tile


def middle(name: str, locks: int, wave: float, turns: float) -> Tile:
    tile = Tile(name)
    for i in range(locks):
        lock(tile, 0.5 + ((i + 0.5) / locks - 0.5) * 0.8, 0.62 / locks, 24, 2.2, start=(0, 0.06), end=(0.55, 1.0), gather=0.8, wave=wave, turns=turns, phase=1.0 + i * 0.9)
    return tile


def wisp(name: str, wave: float = 0.0) -> Tile:
    tile = Tile(name)
    lock(tile, 0.5, 0.40, 15, 1.9, start=(0, 0.15), end=(0.6, 1.0), gather=0.75, wave=wave, turns=1.5, loose=0.10)
    return tile


def ringlet(name: str, strands: int, turns: float, reach: float) -> Tile:
    """A ribbon of strands wound round an invisible stick."""
    tile = Tile(name)
    for _ in range(strands):
        s, t1, ring = rng.uniform(-0.75, 0.75), rng.uniform(0.80, 1.0), rng.uniform(0.75, 1.0)
        t = np.linspace(0, t1, 260)
        a = t * turns * 6.283 + s
        size = reach * ring * smooth(-0.05, 0.12, t) * (1 - 0.45 * smooth(0.7, 1, t))
        x, high = 0.5 + size * np.sin(a) + 0.03 * np.sin(t * 7), 0.5 + 0.38 * np.cos(a) + 0.12 * rng.uniform(-1, 1)
        tile.add(x, t + 0.012 * s, high, 1.9 * rng.uniform(0.7, 1.2) * (1 - 0.8 * smooth(0.85, 1, t / t1)))
    return tile


def coils(name: str, count: int, radius: tuple[float, float], fade: float) -> Tile:
    """A cloud of small springs; thinner towards the rim."""
    tile = Tile(name)
    for _ in range(count):
        x0, y0 = rng.random(), rng.random()
        far = np.hypot(x0 - 0.5, y0 - 0.5) * 2 + rng.normal(0, 0.06)
        if rng.random() < smooth(fade, 1.0, far) * 0.97:
            continue
        r, spins = rng.uniform(*radius), rng.uniform(1.6, 3.2)
        t = np.linspace(0, 1, 90)
        a, way = t * spins * 6.283 + rng.random() * 6.3, rng.uniform(0, 6.283)
        run = (t - 0.5) * rng.uniform(1.5, 3.5) * r
        x = (0.08 + 0.84 * x0) * tile.w + r * np.sin(a) + run * np.cos(way)
        y = (0.08 + 0.84 * y0) * tile.h + r * np.cos(a) * rng.uniform(0.6, 1) + run * np.sin(way)
        if min(x.min(), y.min(), tile.w - x.max(), tile.h - y.max()) < 2:
            continue
        tile.add(x / tile.w, y / tile.h, rng.uniform(0.0, 0.7) + 0.28 * np.cos(a + 1), np.full_like(t, rng.uniform(1.3, 2.1)), inside=False)
    return tile


def short(name: str, count: int, bend: float, width: float, start=(0.0, 0.45), size=(0.35, 0.62), edge=0.5) -> Tile:
    """Single short hairs with their own roots: nothing in this tile has a straight edge."""
    tile = Tile(name)
    for _ in range(count):
        x0 = rng.random()
        near = 1 - float(smooth(edge, 1.0, abs(x0 - 0.5) * 2))
        if rng.random() > 0.15 + 0.85 * near:
            continue
        t = np.minimum(rng.uniform(*start) + rng.uniform(*size) * (0.6 + 0.4 * near) * T, 0.98)
        lean = rng.normal(0, bend) + (0.5 - x0) * 0.15
        x = x0 + lean * T + rng.normal(0, bend * 0.8) * T * T
        tile.add(x, t, np.full(STEPS, rng.uniform(0.2, 1.0)), width * rng.uniform(0.6, 1.15) * (0.45 + 0.55 * smooth(0, 0.2, T)) * (1 - 0.9 * smooth(0.45, 1, T)))
    return tile


def braid(name: str, periods: int) -> Tile:
    """Three bundles that pass over each other; repeats along its length."""
    tile = Tile(name)
    t = np.linspace(-0.05, 1.05, 420)
    for part in range(3):
        a = (t * periods + part / 3) * 6.283
        centre, over = 0.5 + 0.235 * np.sin(a), np.cos(2 * a)
        slope = np.gradient(centre, t)
        for _ in range(60):
            s = np.clip(rng.normal(0, 0.42), -1, 1)
            y = t - s * 0.030 * np.sign(slope) * np.minimum(1, np.abs(slope) / 2)
            high = 0.02 + 0.30 * (over + 1) * 0.6 + 0.62 * (1 - s * s) * rng.uniform(0.7, 1)
            tile.add(centre + s * 0.155, y, high, np.full_like(t, rng.uniform(1.5, 2.3)), inside=False)
    return tile


def loc(name: str) -> Tile:
    """Felted hair wound round itself, with a little fuzz; repeats along its length."""
    tile = Tile(name)
    t = np.linspace(-0.04, 1.04, 300)
    for _ in range(110):
        a0, turns, out = rng.random() * 6.283, rng.integers(3, 6), rng.uniform(0.82, 1.0)
        a = a0 + t * turns * 6.283 + 0.5 * np.sin(t * 6.283 * 3 + a0)
        tile.add(0.5 + 0.40 * out * np.sin(a) + 0.012 * np.sin(t * 6.283 * 5 + 1), t, 0.5 + 0.45 * out * np.cos(a), np.full_like(t, rng.uniform(2.0, 3.4)), inside=False)
    for _ in range(260):
        side, y0 = rng.choice([-1, 1]), rng.random()
        s = np.linspace(0, 1, 24)
        x = 0.5 + side * (0.37 + rng.uniform(0.02, 0.11) * np.sin(s * 3.1416))
        tile.add(x, y0 + rng.uniform(-0.03, 0.03) * s, np.full_like(s, 0.3), np.full_like(s, 0.9), inside=False)
    return tile


def bake() -> None:
    tiles = [
        dense("dense", 5, 0.0, 2), middle("middle", 3, 0.0, 2), wisp("wisp"),
        dense("wavy dense", 4, 0.035, 2.5), middle("wavy", 3, 0.055, 2.5), wisp("wavy wisp", 0.09),
        ringlet("ringlet", 46, 6, 0.40), ringlet("loose curl", 34, 3.5, 0.36),
        coils("coils", 1500, (4.5, 8.5), 0.45), coils("small coils", 700, (3.0, 5.5), 0.40),
        short("short", 95, 0.07, 1.9), short("baby", 34, 0.12, 1.2, start=(0, 0.35), size=(0.4, 0.65), edge=0.2),
        short("beard", 120, 0.16, 1.9), short("brow", 13, 0.05, 2.0, start=(0, 0.12), size=(0.7, 0.88), edge=0.9),
        braid("braid", 5), loc("loc"),
    ]
    pictures.clear()
    pictures.add_curves([s for t in tiles for s in t.strands])
    big = pictures.render(WIDTH * 2, HEIGHT * 2, (WIDTH, HEIGHT))
    full = pictures.spread_colour(pictures.shrink(big, 2), (0.3, 0.5, 0.5))
    pictures.write(OUT, np.clip(full, 0, 1))
    print("hair picture", OUT.stat().st_size, "bytes,", sum(len(t.strands) for t in tiles), "strands")


bake()
