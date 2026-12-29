"""Paints on the unrolled average head. A place is (turn round the skull in radians, height in metres); `Canvas.x` measures the
turn in metres along the skin at the front of the face."""
from __future__ import annotations

import numpy as np

from surface import AXIS, HIGH, LOW, TOP, WIDE, smooth

REACH = 0.1  # metres from the axis to the front of the face


class Canvas:
    def __init__(self):
        turn = ((np.arange(WIDE) + 0.5) / WIDE - 0.5) * 2 * np.pi
        self.x, self.y = np.meshgrid(turn * REACH, TOP - (np.arange(HIGH) + 0.5) / HIGH * (TOP - LOW))

    def spot(self, cx, cy, rx, ry, lean=0.0) -> np.ndarray:
        """A soft round patch on both sides (cx above 0) or in the middle. rx, ry: where it has faded to a third."""
        x = np.abs(self.x) - cx if cx else self.x
        y = self.y - cy - lean * x
        return np.exp(-((x / rx) ** 2 + (y / ry) ** 2))

    def furrow(self, points, wide: float, deep: float, seed: int, bulge: float = 0.35) -> np.ndarray:
        """A furrow through places (x, y): thin at both ends, uneven, with the skin raised beside it. 1 is the deepest."""
        rng = np.random.default_rng(seed)
        line = bow(points)
        low, high = line.min(axis=0) - 5 * wide, line.max(axis=0) + 5 * wide
        inside = (self.x[0] > low[0]) & (self.x[0] < high[0])
        rows = (self.y[:, 0] > low[1]) & (self.y[:, 0] < high[1])
        result = np.zeros(self.x.shape)
        if not inside.any() or not rows.any():
            return result
        box = np.ix_(rows, inside)
        x, y = self.x[box], self.y[box]
        best, along, steps = np.full(x.shape, 9.0), np.zeros(x.shape), len(line) - 1
        for i in range(steps):
            a, d = line[i], line[i + 1] - line[i]
            t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / max(d @ d, 1e-12), 0, 1)
            far = np.hypot(x - a[0] - d[0] * t, y - a[1] - d[1] * t)
            along = np.where(far < best, (i + t) / steps, along)
            best = np.minimum(best, far)
        rough = np.interp(along, np.linspace(0, 1, 11), rng.uniform(0.55, 1.0, 11))
        ends = smooth(0, 0.28, along) * (1 - smooth(0.68, 1, along))
        w = wide * (0.55 + 0.45 * ends)
        shape = 0.65 * np.exp(-(best / w) ** 2) + 0.35 * np.exp(-(best / (2.4 * w)) ** 2) - bulge * np.exp(-((best - 3.0 * w) / (1.3 * w)) ** 2)
        result[box] = deep * ends * rough * shape
        return result


def bow(points, n: int = 48) -> np.ndarray:
    """A smooth line through a few places."""
    p = np.array(points, float)
    t, at = np.linspace(0, len(p) - 1, n), np.arange(len(p))
    line = np.stack([np.interp(t, at, p[:, k]) for k in range(2)], axis=1)
    for _ in range(8):
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
    return line
