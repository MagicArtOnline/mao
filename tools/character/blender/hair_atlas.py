"""Bakes the shared strand picture of all hair (data/textures/hair.png) from thousands of modelled strands.

    blender -b --factory-startup -t 3 -P tools/character/blender/hair_atlas.py

Channels: red = height of the strand in its lock, green = chance per strand, blue = lean of the strand against the length
of the strip (0.5 = straight along it), alpha = cover. In every tile hair runs from the top (root) to the bottom (tip).

The file holds the picture and, in a column to its right, its smaller sizes. Those are not shrunk copies, in which thin
hairs melt into a flat leaf: each is drawn anew with fewer hairs that are never thinner than a pixel and a half, and cover
as much together. So hair stays strands at every distance. view/Surfaces.cs puts the sizes back together.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pictures  # noqa: E402
from tiles import HEIGHT, SCALE, SIZES, TILES, WIDTH  # noqa: E402

OUT = Path(__file__).resolve().parents[3] / "game" / "body" / "data" / "textures" / "hair.png"
STEPS = 48
THINNEST = 1.5  # pixels
SOFT = {"short": 0.9, "baby": 0.7}  # hair on bare skin may melt into a shade instead: thick single strokes look like scales there
rng = np.random.default_rng(20)
T = np.linspace(0, 1, STEPS)


def smooth(low: float, high: float, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


class Tile:
    """Collects strands in tile space: x 0 to 1 across, y 0 (root) to 1 (tip); widths in units of tiles.py."""

    def __init__(self, name: str):
        self.name = name
        self.x0, self.y0, self.w, self.h = TILES[name]
        self.strands: list = []

    def add(self, x, y, high, width, inside: bool = True) -> None:
        """inside=False is for tiles that repeat or that keep their own margins."""
        if inside:
            x, y = 0.03 + 0.94 * np.clip(x, 0, 1), np.clip(y, 0.002, 0.985)
        px, py = x * self.w, y * self.h
        lean = np.arctan2(np.gradient(px), np.abs(np.gradient(py)) + 1e-6) / np.pi + 0.5
        chance = rng.random()
        points = np.stack([px, self.h - py, high * 4 + chance * 0.05], axis=1)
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
    fill(tile, 80, 2.6, wave=wave, turns=turns)
    for i in range(locks):
        lock(tile, (i + 0.5) / locks + rng.normal(0, 0.03), 0.75 / locks, 38, 1.25, end=(0.72, 1.0), wave=wave, turns=turns, phase=1.0 + i * 0.35)
    return tile


def middle(name: str, locks: int, wave: float, turns: float) -> Tile:
    tile = Tile(name)
    for i in range(locks):
        lock(tile, 0.5 + ((i + 0.5) / locks - 0.5) * 0.8, 0.62 / locks, 32, 1.2, start=(0, 0.06), end=(0.55, 1.0), gather=0.8, wave=wave, turns=turns, phase=1.0 + i * 0.9)
    return tile


def wisp(name: str, wave: float = 0.0) -> Tile:
    tile = Tile(name)
    lock(tile, 0.5, 0.40, 20, 1.05, start=(0, 0.15), end=(0.6, 1.0), gather=0.75, wave=wave, turns=1.5, loose=0.10)
    return tile


def ringlet(name: str, strands: int, turns: float, reach: float) -> Tile:
    """Some thin bundles wound round one invisible stick. They part and meet again, and a few hairs go their own way: as one
    closed band a curl would look like a wood shaving."""
    tile = Tile(name)
    bundles = [(p + rng.normal(0, 0.1), rng.uniform(0.80, 1.0), rng.normal(0, 0.35), rng.uniform(0.78, 1.0)) for p in (-0.95, -0.35, 0.30, 0.95)]
    for i in range(strands):
        place, ring, apart, end = bundles[i % len(bundles)]
        stray = rng.random() < 0.16
        s = place + rng.normal(0, 0.60 if stray else 0.13)
        t = np.linspace(0, end * rng.uniform(0.88, 1.0), 260)
        a = t * turns * 6.283 + s + apart * np.sin(t * 9 + place * 3)
        size = reach * ring * (rng.uniform(0.7, 1.15) if stray else rng.uniform(0.93, 1.04)) * smooth(-0.05, 0.12, t) * (1 - 0.45 * smooth(0.7, 1, t))
        x, high = 0.5 + size * np.sin(a) + 0.03 * np.sin(t * 7), 0.5 + 0.38 * np.cos(a) + 0.12 * rng.uniform(-1, 1)
        tile.add(x, t + 0.012 * s, high, (0.75 if stray else 1.0) * rng.uniform(0.7, 1.2) * (1 - 0.8 * smooth(0.75, 1, t / t[-1])))
    return tile


def coils(name: str, springs: int, radius: tuple[float, float], strands: int, long: tuple[float, float], fade: float) -> Tile:
    """Small corkscrews, each of several hairs that turn together, with room between them; fewer towards the rim."""
    tile = Tile(name)
    made = 0
    while made < springs:
        x0, y0, way = rng.random() * tile.w, rng.random() * tile.h, rng.normal(0, 0.8)
        if rng.random() < smooth(fade, 1.0, np.hypot(x0 / tile.w - 0.5, y0 / tile.h - 0.5) * 2):
            continue
        r, size, start, bend = rng.uniform(*radius), rng.uniform(*long), rng.random() * 6.3, rng.normal(0, 0.6)
        turns, level = size / (r * rng.uniform(2.6, 3.8)), rng.uniform(0, 0.5)
        t = np.linspace(0, 1, 110)
        ahead = way + bend * t
        ax, ay = np.cumsum(np.sin(ahead)) * size / len(t), np.cumsum(np.cos(ahead)) * size / len(t)
        a = start + t * turns * 6.283
        slim = r * (1 - 0.5 * smooth(0.6, 1, t)) * smooth(-0.1, 0.15, t)
        all_x = x0 + ax - ax[55] + slim * np.sin(a) * np.cos(ahead)
        all_y = y0 + ay - ay[55] - slim * np.sin(a) * np.sin(ahead)
        if min(all_x.min(), all_y.min(), tile.w - all_x.max(), tile.h - all_y.max()) < 3:
            continue
        made += 1
        for _ in range(strands):
            s, w = rng.uniform(-0.40, 0.40), rng.uniform(0.85, 1.12)
            x = x0 + ax - ax[55] + slim * w * np.sin(a + s) * np.cos(ahead) + 0.35 * r * s * np.sin(ahead)
            y = y0 + ay - ay[55] - slim * w * np.sin(a + s) * np.sin(ahead) + 0.35 * r * s * np.cos(ahead)
            tile.add(x / tile.w, y / tile.h, level + 0.25 + 0.25 * np.cos(a + s) + rng.uniform(-0.05, 0.05), rng.uniform(0.6, 1.0) * (1 - 0.7 * smooth(0.8, 1, t)), inside=False)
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
        for _ in range(100):
            s = np.clip(rng.normal(0, 0.42), -1, 1)
            y = t - s * 0.030 * np.sign(slope) * np.minimum(1, np.abs(slope) / 2)
            high = 0.02 + 0.30 * (over + 1) * 0.6 + 0.62 * (1 - s * s) * rng.uniform(0.7, 1)
            tile.add(centre + s * 0.155, y, high, np.full_like(t, rng.uniform(0.9, 1.4)), inside=False)
    return tile


def loc(name: str) -> Tile:
    """Felted hair wound round itself, with a little fuzz; repeats along its length."""
    tile = Tile(name)
    t = np.linspace(-0.04, 1.04, 300)
    for _ in range(180):
        a0, turns, out = rng.random() * 6.283, rng.integers(3, 6), rng.uniform(0.82, 1.0)
        a = a0 + t * turns * 6.283 + 0.5 * np.sin(t * 6.283 * 3 + a0)
        tile.add(0.5 + 0.40 * out * np.sin(a) + 0.012 * np.sin(t * 6.283 * 5 + 1), t, 0.5 + 0.45 * out * np.cos(a), np.full_like(t, rng.uniform(1.1, 2.0)), inside=False)
    for _ in range(260):
        side, y0 = rng.choice([-1, 1]), rng.random()
        s = np.linspace(0, 1, 24)
        x = 0.5 + side * (0.37 + rng.uniform(0.02, 0.11) * np.sin(s * 3.1416))
        tile.add(x, y0 + rng.uniform(-0.03, 0.03) * s, np.full_like(s, 0.3), np.full_like(s, 0.5), inside=False)
    return tile


def lash(name: str) -> Tile:
    """Three lashes from nearly one root, thick at the root and fine at the tip."""
    tile = Tile(name)
    for x0, x1, size in ((0.50, 0.16, 0.80), (0.46, 0.54, 0.97), (0.56, 0.86, 0.72)):
        tile.add(x0 + (x1 - x0) * T ** 1.4, T * size, np.full(STEPS, 0.6), 3.4 * (1 - T) ** 0.8 + 0.4)
    return tile


def at_size(tile: Tile, size: int) -> list:
    """The strands of a tile for one size of the picture: the first ones of a random order, as wide as it takes to be seen."""
    per_unit = SCALE / 2 ** size
    order, chosen = np.random.default_rng(7).random(len(tile.strands)), []
    for turn, (points, radius, values) in zip(order, tile.strands):
        wide = 2 * radius.max() * per_unit
        grow = max(1.0, SOFT.get(tile.name, THINNEST) / wide)
        if turn * grow <= 1.0 or turn <= np.sort(order)[1]:
            chosen.append((points, radius * grow, values))
    return chosen


def draw(tile: Tile, size: int) -> np.ndarray:
    w, h = tile.w * SCALE >> size, tile.h * SCALE >> size
    finer = 2 if size < 2 else 4
    pictures.wipe()
    pictures.add_curves(at_size(tile, size))
    big = pictures.render(w * finer, h * finer, (tile.w, tile.h))
    out = pictures.spread_colour(pictures.shrink(big, finer), (0.3, 0.5, 0.5))
    if size < 5:  # neighbours in the picture must not bleed in
        out[:, [0, -1], 3] = 0
        if tile.h < HEIGHT:
            out[[0, -1], :, 3] = 0
    return out


def bake() -> None:
    tiles = [
        dense("dense", 6, 0.0, 2), middle("middle", 4, 0.0, 2), wisp("wisp"),
        dense("wavy dense", 5, 0.035, 2.5), middle("wavy", 4, 0.055, 2.5), wisp("wavy wisp", 0.09),
        ringlet("ringlet", 80, 6, 0.40), ringlet("loose curl", 60, 3.5, 0.36),
        coils("coils", 52, (7.0, 12.0), 5, (45, 90), 0.30), coils("small coils", 34, (4.0, 7.0), 4, (22, 48), 0.30),
        short("short", 150, 0.07, 1.1), short("baby", 40, 0.12, 0.8, start=(0, 0.35), size=(0.4, 0.65), edge=0.2),
        short("beard", 210, 0.14, 1.15), short("brow", 13, 0.10, 0.85, start=(0, 0.30), size=(0.5, 0.72), edge=0.7),
        braid("braid", 5), loc("loc"), lash("lash"),
    ]
    pictures.clear()
    full = np.zeros((HEIGHT * SCALE, WIDTH * SCALE * 3 // 2, 4), np.float32)
    top = 0
    for size in range(SIZES):
        left = 0 if size == 0 else WIDTH * SCALE
        for tile in tiles:
            one = draw(tile, size)
            y, x = top + (tile.y0 * SCALE >> size), left + (tile.x0 * SCALE >> size)
            full[y:y + one.shape[0], x:x + one.shape[1]] = one
        top += 0 if size == 0 else HEIGHT * SCALE >> size
    pictures.write(OUT, np.clip(full, 0, 1))
    print("hair picture", OUT.stat().st_size, "bytes,", sum(len(t.strands) for t in tiles), "strands")


bake()
