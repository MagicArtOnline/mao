"""Draws the two skin pictures the skin shader reads.

    blender -b --factory-startup -t 3 -P tools/blender/skin.py

data/textures/skin.png  a repeating patch of fine skin, 4 cm wide: slope across, slope down, hollow. Worked out at four times
                        the size, so that the small picture keeps the slopes of detail it could not hold as heights.
data/textures/face.png  the front of the average face: creases, blood, oil, pores (inside the lips: their fine folds).
"""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from head import smooth  # noqa: E402
from pictures import shrink, write  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "data" / "textures"
SIZE, FINE = 512, 4
LEFT, RIGHT, LOW, HIGH = -0.10, 0.10, 0.59, 0.81  # the rectangle of face.png in metres; also in shaders/skin.gdshader


# --- the repeating patch ---------------------------------------------------------------------------------------------


def cells(n: int, across: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Distances to the nearest and second nearest of across x across scattered points, repeating, and a chance per nearest point."""
    rng = np.random.default_rng(seed)
    points, chance = rng.random((across, across, 2)) * 0.9 + 0.05, rng.random((across, across))
    grid = (np.arange(n) + 0.5) / n * across
    x, y = np.meshgrid(grid, grid)
    cx, cy = x.astype(int), y.astype(int)
    first, second, who = np.full((n, n), 9.0), np.full((n, n), 9.0), np.zeros((n, n))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            q = points[(cy + dy) % across, (cx + dx) % across]
            d = np.hypot(cx + dx + q[..., 0] - x, cy + dy + q[..., 1] - y)
            nearer = d < first
            second = np.where(nearer, first, np.minimum(second, d))
            who = np.where(nearer, chance[(cy + dy) % across, (cx + dx) % across], who)
            first = np.where(nearer, d, first)
    return first, second, who


def patch() -> np.ndarray:
    n = SIZE * FINE
    height = np.zeros((n, n))
    for across, deep, seed in ((44, 1.0, 1), (92, 0.45, 2)):  # the net of fine furrows, coarse and fine
        first, second, _ = cells(n, across, seed)
        height -= deep * np.exp(-((second - first) / 0.16) ** 2)
        height += 0.35 * deep * (1 - np.minimum(1, first)) ** 2
    first, _, chance = cells(n, 30, 3)
    pit = np.exp(-(first / (0.13 + 0.12 * chance)) ** 2) * (chance > 0.35)
    height -= 2.4 * pit
    metres = 0.04 / n
    height *= 0.000028  # the deepest pore is about 0.07 mm
    slope = [(np.roll(height, -1, a) - np.roll(height, 1, a)) / (2 * metres) for a in (1, 0)]
    hollow = (height - height.min()) / (height.max() - height.min())
    small = shrink(np.stack([slope[0], slope[1], hollow], axis=2), FINE)
    return np.concatenate([np.clip(0.5 + small[..., :2] * 0.5, 0, 1), small[..., 2:]], axis=2)


# --- the face --------------------------------------------------------------------------------------------------------


def field() -> tuple[np.ndarray, np.ndarray]:
    x, y = np.meshgrid(LEFT + (np.arange(SIZE) + 0.5) / SIZE * (RIGHT - LEFT), HIGH - (np.arange(SIZE) + 0.5) / SIZE * (HIGH - LOW))
    return x, y


def bow(points: list[tuple[float, float]], n: int = 40) -> np.ndarray:
    """A smooth line through a few places."""
    p = np.array(points)
    t, at = np.linspace(0, len(p) - 1, n), np.arange(len(p))
    line = np.stack([np.interp(t, at, p[:, k]) for k in range(2)], axis=1)
    for _ in range(6):
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
    return line


def crease(x, y, line: np.ndarray, wide: float, deep: float, rng) -> np.ndarray:
    """A furrow that thins to both ends and is uneven, with a soft hollow round it."""
    best, along = np.full(x.shape, 9.0), np.zeros(x.shape)
    steps = len(line) - 1
    for i in range(steps):
        a, b = line[i], line[i + 1]
        d = b - a
        t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / (d @ d), 0, 1)
        far = np.hypot(x - a[0] - d[0] * t, y - a[1] - d[1] * t)
        along = np.where(far < best, (i + t) / steps, along)
        best = np.minimum(best, far)
    rough = np.interp(along, np.linspace(0, 1, 9), rng.uniform(0.6, 1.0, 9))
    ends = smooth(0, 0.22, along) * smooth(1, 0.70, along) if deep > 0 else 1
    w = wide * (0.5 + 0.5 * ends)
    return abs(deep) * ends * rough * (0.7 * np.exp(-(best / w) ** 2) + 0.3 * np.exp(-(best / (3.2 * w)) ** 2))


def spot(x, y, cx, cy, rx, ry) -> np.ndarray:
    return np.exp(-(((np.abs(x) - cx) / rx) ** 2 + ((y - cy) / ry) ** 2))


def soft_noise(seed: int, across: int) -> np.ndarray:
    small = np.random.default_rng(seed).random((across + 1, across + 1))
    at = np.linspace(0, across - 1e-6, SIZE)
    i, f = at.astype(int), smooth(0, 1, at % 1)
    rows = small[i] * (1 - f)[:, None] + small[i + 1] * f[:, None]
    return rows[:, i] * (1 - f) + rows[:, i + 1] * f


def face() -> np.ndarray:
    x, y = field()
    rng = np.random.default_rng(12)
    lines = np.zeros(x.shape)

    def draw(points, wide, deep, both=True):
        for side in (1, -1) if both else (1,):
            line = bow([(side * px + rng.normal(0, 0.0004), py + rng.normal(0, 0.0004)) for px, py in points])
            lines[:] = np.maximum(lines, crease(x, y, line, wide, deep, rng))

    for k, high in enumerate((0.7715, 0.7785, 0.7862)):  # forehead
        half = (0.034, 0.040, 0.030)[k]
        draw([(-half, high - 0.0015), (-half * 0.5, high + 0.0012), (0, high - 0.0006), (half * 0.55, high + 0.0014), (half, high - 0.001)], 0.0007, (0.55, 0.65, 0.45)[k], False)
    draw([(0.0065, 0.750), (0.0072, 0.757), (0.0060, 0.764)], 0.0007, 0.55)  # between the brows
    for angle, reach, deep in ((0.62, 0.0125, 0.45), (0.22, 0.0150, 0.60), (-0.16, 0.0145, 0.55), (-0.55, 0.0120, 0.40)):  # beside the eyes
        start = 0.0035
        draw([(0.0490 + np.cos(angle) * r, 0.7275 + np.sin(angle) * r - 6 * r * r) for r in np.linspace(start, reach, 4)], 0.00055, deep)
    draw([(0.0185, 0.7215), (0.0245, 0.7168), (0.0320, 0.7150), (0.0395, 0.7170)], 0.0008, 0.45)  # under the eyes
    draw([(0.0190, 0.7000), (0.0225, 0.6920), (0.0275, 0.6810), (0.0315, 0.6690)], 0.0011, 1.0)  # nose to mouth
    draw([(0.0288, 0.6560), (0.0300, 0.6480), (0.0296, 0.6400)], 0.0009, 0.55)  # below the corners of the mouth
    draw([(-0.013, 0.6432), (0, 0.6447), (0.013, 0.6432)], 0.0013, 0.35, False)  # above the chin

    uneven = 0.8 + 0.4 * soft_noise(3, 24)
    blood = 0.75 * spot(x, y, 0.040, 0.702, 0.020, 0.016) + 0.55 * spot(x, y, 0, 0.699, 0.014, 0.012) + 0.45 * spot(x, y, 0.0165, 0.6955, 0.0055, 0.006)
    blood += 0.25 * spot(x, y, 0, 0.632, 0.015, 0.010) + 0.45 * spot(x, y, 0.031, 0.7200, 0.017, 0.0045) + 0.35 * spot(x, y, 0.031, 0.7375, 0.018, 0.006)
    blood += 0.30 * spot(x, y, 0, 0.6605, 0.032, 0.013)  # the skin round the lips, so they do not end in a pale rim
    oil = 0.8 * spot(x, y, 0, 0.775, 0.030, 0.020) + 1.0 * spot(x, y, 0, 0.715, 0.011, 0.030) + 0.6 * spot(x, y, 0, 0.632, 0.014, 0.012) + 0.45 * spot(x, y, 0.046, 0.713, 0.014, 0.010)
    pores = 0.35 + 0.65 * np.clip(spot(x, y, 0, 0.702, 0.022, 0.020) + spot(x, y, 0.028, 0.698, 0.016, 0.018) + 0.6 * spot(x, y, 0, 0.775, 0.045, 0.018) + 0.6 * spot(x, y, 0, 0.632, 0.020, 0.014), 0, 1)
    pores *= 1 - 0.8 * np.clip(spot(x, y, 0.031, 0.7284, 0.020, 0.012), 0, 1)

    # fine folds that cross the lips, spreading a little towards the corners
    mouth = smooth(1.25, 1.05, np.hypot(x / 0.0275, (y - 0.6600) / 0.0125))
    run = x / 0.0011 * (1 + 0.05 * np.sin(x * 900)) + 9 * x * (y - 0.6605) / 0.0125 * 6
    folds = np.abs(np.sin(run * np.pi * 0.5 + 2.5 * soft_noise(5, 60))) ** 0.6 * (0.6 + 0.4 * soft_noise(6, 90))
    pores = pores * (1 - mouth) + folds * mouth
    return np.clip(np.stack([lines, blood * uneven, oil * (0.85 + 0.3 * soft_noise(4, 30)), pores], axis=2), 0, 1)


for name, picture in (("skin", patch()), ("face", face())):
    path = OUT / f"{name}.png"
    write(path, picture, "RGBA" if picture.shape[2] == 4 else "RGB")
    data = path.read_bytes()
    print(f"{name}.png {len(data)} bytes, sha256 {hashlib.sha256(data).hexdigest()}")
