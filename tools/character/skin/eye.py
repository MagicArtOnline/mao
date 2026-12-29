"""eye.png: the iris as seen from the front (red = bright threads, green = how much of the inner colour, blue = deep gaps) and, in
alpha, the small vessels of the white over the whole front of the eyeball."""
from __future__ import annotations

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, map_coordinates

from surface import smooth

SIZE, FINE = 512, 3
ROUND, DEEP = 3072, 384  # the iris unrolled: angle, and from the middle to the edge


def strands(seed: int, wide: float, long: float) -> np.ndarray:
    a = np.random.default_rng(seed).standard_normal((DEEP, ROUND))
    a = gaussian_filter(a, (long, wide), mode=("nearest", "wrap"))
    return a / a.std()


def bend(a: np.ndarray, by: np.ndarray) -> np.ndarray:
    r, t = np.mgrid[0:DEEP, 0:ROUND]
    return map_coordinates(a, [r, t + by], order=1, mode="grid-wrap")


def iris() -> np.ndarray:
    r = np.linspace(0, 1, DEEP)[:, None]
    wave = 9 * strands(1, 70, 60) + 4 * strands(2, 22, 26)
    # threads are ridges where two fields cross zero; three sizes over each other
    threads = sum(w * np.exp(-(np.abs(bend(strands(s, wide, long), wave)) / 0.42) ** 2) for s, wide, long, w in ((3, 13, 90, 0.55), (4, 6, 60, 0.40), (5, 3.0, 45, 0.25)))
    threads *= 0.75 + 0.25 * np.clip(strands(6, 60, 30), -1, 1)
    # the collar: an uneven ring at two fifths, where threads knot
    edge = 0.45 + 0.035 * strands(7, 60, 400) + 0.018 * strands(8, 18, 400)
    collar = np.exp(-((r - edge) / 0.045) ** 2)
    inner = 1 - smooth(-0.07, 0.10, r - edge + 0.03 * strands(9, 8, 30))
    # gaps between the threads just outside the collar
    gaps = smooth(1.05, 1.9, strands(10, 34, 26)) * np.exp(-((r - edge - 0.12) / 0.11) ** 2) + 0.7 * smooth(1.2, 2.0, strands(11, 24, 18)) * np.exp(-((r - 0.80) / 0.10) ** 2)
    rings = 0.05 * smooth(0.60, 0.72, r) * np.sin(r * 85 + 1.6 * strands(12, 160, 400)) * smooth(-0.6, 0.6, strands(13, 120, 400))
    bright = 0.18 + 0.62 * threads + 0.22 * collar + rings - 0.35 * gaps
    unrolled = np.clip(np.stack([bright, inner, gaps], axis=2), 0, 1)
    n = SIZE * FINE
    y, x = np.mgrid[0:n, 0:n]
    x, y = (x + 0.5) / n * 2 - 1, 1 - (y + 0.5) / n * 2
    at = [np.clip(np.hypot(x, y), 0, 1) * (DEEP - 1), (np.arctan2(y, x) / (2 * np.pi) % 1) * ROUND]
    flat = np.stack([map_coordinates(unrolled[..., k], at, order=1, mode="grid-wrap") for k in range(3)], axis=2)
    return flat.reshape(SIZE, FINE, SIZE, FINE, 3).mean(axis=(1, 3))


def vessels() -> np.ndarray:
    """Thin vessels that wander from both corners towards the iris, fork and fade."""
    rng, n = np.random.default_rng(20), SIZE * FINE
    total = np.zeros((n, n))

    def grow(x, y, way, wide, left, strength, depth):
        layer = Image.new("L", (n, n))
        pen, places = ImageDraw.Draw(layer), [(x, y)]
        for step in range(left):
            way += rng.normal(0, 0.16)
            x, y = x + np.cos(way) * n * 0.011, y + np.sin(way) * n * 0.011
            if np.hypot(x / n * 2 - 1, y / n * 2 - 1) < 0.53:
                break
            places.append((x, y))
            if depth < 2 and rng.random() < 0.10:
                grow(x, y, way + rng.choice((-1, 1)) * rng.uniform(0.3, 0.8), max(1, wide - 1), left - step, strength * 0.7, depth + 1)
        for i in range(len(places) - 1):
            pen.line([places[i], places[i + 1]], fill=int(255 * strength * (1 - i / max(1, len(places)))), width=wide)
        total[:] = np.maximum(total, np.asarray(layer.filter(ImageFilter.GaussianBlur(1.6)), float) / 255)

    for side in (0, 1):
        for _ in range(13):
            y = n * np.clip(rng.normal(0.5, 0.17), 0.1, 0.9)
            grow(n * (0.01 if side == 0 else 0.99), y, (0 if side == 0 else np.pi) + rng.normal(0, 0.35), int(rng.integers(2, 5)), int(rng.integers(12, 34)), rng.uniform(0.4, 1.0), 0)
    return total.reshape(SIZE, FINE, SIZE, FINE).mean(axis=(1, 3))


def picture() -> np.ndarray:
    return np.concatenate([iris(), vessels()[..., None]], axis=2)
