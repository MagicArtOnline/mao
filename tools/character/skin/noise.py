"""Repeating and spatial noise as arrays."""
from __future__ import annotations

import numpy as np
from scipy.ndimage import gaussian_filter


def tile_noise(n: int, across: float, seed: int, octaves: int = 1) -> np.ndarray:
    """Soft repeating noise with about `across` lumps over the picture, mean 0, spread 1."""
    rng = np.random.default_rng(seed)
    total, weight = np.zeros((n, n)), 0.0
    for o in range(octaves):
        size = n / (across * 2 ** o) * 0.42
        layer = gaussian_filter(rng.standard_normal((n, n)), size, mode="wrap")
        total += layer / layer.std() * 0.55 ** o
        weight += 0.55 ** (2 * o)
    return total / np.sqrt(weight)


def scattered(n: int, across: int, seed: int, stretch: tuple[float, float] = (1, 1)):
    """For every pixel the nearest and second nearest of across x across scattered points: distances in cells, the way to the
    nearest one, and two chances that belong to it."""
    rng = np.random.default_rng(seed)
    points, chance = rng.random((across, across, 2)) * 0.9 + 0.05, rng.random((across, across, 2))
    grid = (np.arange(n) + 0.5) / n * across
    x, y = np.meshgrid(grid, grid)
    cx, cy = x.astype(int), y.astype(int)
    first, second = np.full((n, n), 9.0), np.full((n, n), 9.0)
    way, who = np.zeros((n, n, 2)), np.zeros((n, n, 2))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            q = points[(cy + dy) % across, (cx + dx) % across]
            ox, oy = x - (cx + dx + q[..., 0]), y - (cy + dy + q[..., 1])
            d = np.hypot(ox * stretch[0], oy * stretch[1])
            nearer = d < first
            second = np.where(nearer, first, np.minimum(second, d))
            first = np.where(nearer, d, first)
            way[nearer] = np.stack([ox, oy], axis=2)[nearer]
            who[nearer] = chance[(cy + dy) % across, (cx + dx) % across][nearer]
    return first, second, way, who


def space_noise(p: np.ndarray, per_metre: float, seed: int) -> np.ndarray:
    """Smooth noise at places in space, 0 to 1: no seam where the unrolled picture closes."""
    table = np.random.default_rng(seed).random(4096)
    q = p * per_metre + 1000
    i, f = np.floor(q).astype(int), q % 1
    f = f * f * (3 - 2 * f)
    total = np.zeros(p.shape[:-1])
    for k in range(8):
        c = np.array([k & 1, k >> 1 & 1, k >> 2 & 1])
        at = i + c
        total += np.prod(np.where(c, f, 1 - f), axis=-1) * table[(at[..., 0] * 73856093 ^ at[..., 1] * 19349663 ^ at[..., 2] * 83492791) % 4096]
    return total
