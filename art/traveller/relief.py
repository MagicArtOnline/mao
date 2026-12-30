"""Folds, pleats and seams as they are drawn on a piece of cloth: height over the calm sheet in metres, how light the cloth
is there, and the wedges of shade beside the folds, 0 none .. 1 full.

Places are told in shares of the sheet, u round the body and v down, distances in metres. On a closed sheet u may run past 0 and 1.
"""
from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from shape import smooth

Place = tuple[float, float]


@dataclass
class Ground:
    """The places that are asked for: shares and metres of the sheet."""
    u: np.ndarray
    v: np.ndarray
    wide: float
    long: float
    closed: bool


@dataclass
class Relief:
    parts: list = field(default_factory=list)

    def at(self, g: Ground) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        height, tone, dark = np.zeros_like(g.u), np.zeros_like(g.u), np.zeros_like(g.u)
        for part in self.parts:
            h, t, d = part(g)
            height, tone, dark = height + h, tone + t, np.maximum(dark, d)
        return height, tone, dark

    def __add__(self, other: "Relief") -> "Relief":
        return Relief(self.parts + other.parts)


def _beside(g: Ground, line: np.ndarray, reach: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Which places lie near a line given in metres, how far beside it (its right side counts up) and how far along it, 0..1."""
    x, y = g.u * g.wide, g.v * g.long
    low, high = line.min(axis=0) - reach, line.max(axis=0) + reach
    near = np.flatnonzero((x > low[0]) & (x < high[0]) & (y > low[1]) & (y < high[1]))
    p = np.stack([x.ravel()[near], y.ravel()[near]], axis=1)[:, None]
    a, way = line[None, :-1], np.diff(line, axis=0)[None]
    share = np.clip(((p - a) * way).sum(-1) / (way ** 2).sum(-1), 0, 1)
    off = p - (a + way * share[..., None])
    far = np.linalg.norm(off, axis=-1)
    k = np.argmin(far, axis=1)
    row = np.arange(len(k))
    side = np.sign(way[0, k, 0] * off[row, k, 1] - way[0, k, 1] * off[row, k, 0])
    return near, far[row, k] * side, (k + share[row, k]) / way.shape[1]


def _curve(start: Place, end: Place, bend: float, g: Ground, shift: float = 0.0) -> np.ndarray:
    a, b = (np.array([(p[0] + shift) * g.wide, p[1] * g.long]) for p in (start, end))
    middle = (a + b) / 2 + np.array([a[1] - b[1], b[0] - a[0]]) * bend
    t = np.linspace(0, 1, 17)[:, None]
    return a * (1 - t) ** 2 + middle * 2 * t * (1 - t) + b * t ** 2


def _rounds(g: Ground) -> tuple[float, ...]:
    return (-1.0, 0.0, 1.0) if g.closed else (0.0,)


def pinch(start: Place, end: Place, wide: float, deep: float, bend: float = 0.0, side: int = 1):
    """A fold where cloth is pulled or pressed: a sharp crease from the place that pulls, with a full roll on one side of it, running out."""
    def draw(g: Ground):
        out, dark = np.zeros(g.u.size), np.zeros(g.u.size)
        for shift in _rounds(g):
            near, off, t = _beside(g, _curve(start, end, bend, g, shift), wide * 2.5)
            full = smooth(0, 0.28, t) * (1 - t) ** 0.6 * 1.25
            s = off * side / (wide * (0.35 + 0.65 * full))
            crease = np.exp(-np.abs(s) / 0.26)
            roll = np.exp(-((s - 0.85) / 0.55) ** 2) + 0.30 * np.exp(-((s + 0.75) / 0.45) ** 2)
            out[near] += deep * full * (roll - crease)
            # the roll throws a wedge of shade over the crease, widest where the cloth is pulled
            reach = off * -side / (wide * 0.62 * full + 1e-6)
            dark[near] = np.maximum(dark[near], smooth(-0.55, -0.30, reach) * smooth(1.0, 0.72, reach) * smooth(0.04, 0.22, full) * min(deep / 0.006, 1))
        return out.reshape(g.u.shape), 0.0, dark.reshape(g.u.shape)
    return draw


def pleats(rows: list[tuple[float, float, float, float]], last: float = 1.0):
    """Round folds side by side with sharp valleys between them, fuller towards the hem. Each: where it begins at the hem, how far that
    valley has moved at the top, the share of the way down at which the fold begins, and its height at the hem."""
    at, moved, begins, heights = np.array(rows).T

    def draw(g: Ground):
        away = ((1 - g.v) ** 1.4)[..., None]
        edges = np.concatenate([at + moved * away, np.full(g.u.shape + (1,), last)], axis=-1)
        k = np.clip((g.u[..., None] >= edges).sum(axis=-1) - 1, 0, len(at) - 1)
        low, high = (np.take_along_axis(edges, (k + i)[..., None], axis=-1)[..., 0] for i in (0, 1))
        x = np.clip((g.u - low) / np.maximum(high - low, 1e-6), 0, 1)
        dome = 1 - np.abs(2 * x ** 0.85 - 1) ** 2.4  # its crown leans a little, as falling cloth does
        rises = heights * np.clip((g.v[..., None] - begins) / (1 - begins), 0, 1) ** 1.1
        beside = np.concatenate([rises[..., :1], (rises[..., 1:] + rises[..., :-1]) / 2, rises[..., -1:]], axis=-1)  # two folds share the valley between them
        rise, left, right = (np.take_along_axis(what, (k + i)[..., None], axis=-1)[..., 0] for what, i in ((rises, 0), (beside, 0), (beside, 1)))
        full = rise / heights[k]
        # a wedge of shade on the far side of each valley, from a point at the top to a third of the fold at the hem
        reach = x / np.maximum(0.36 * full, 1e-6)
        dark = smooth(1.0, 0.80, reach) * smooth(0.03, 0.15, full) * (k > 0)
        return rise * dome - 0.55 * (left + (right - left) * x), 0.0, dark
    return draw


def seam(*places: Place, stitched: bool = False):
    """Two pieces sewn together: a fine groove between raised edges; stitched adds a row of threads beside it."""
    def draw(g: Ground):
        height, tone = np.zeros(g.u.size), np.zeros(g.u.size)
        for shift in _rounds(g):
            for a, b in zip(places, places[1:]):
                line = _curve(a, b, 0.0, g, shift)
                near, off, t = _beside(g, line, 0.014)
                height[near] += 0.0011 * np.exp(-(off / 0.0055) ** 2) - 0.0021 * np.exp(-(off / 0.0016) ** 2)
                tone[near] -= 0.55 * np.exp(-(off / 0.0018) ** 2)
                if stitched:
                    run = t * np.linalg.norm(line[-1] - line[0])
                    thread = np.exp(-((off - 0.0058) / 0.0010) ** 2) * smooth(-0.35, 0.05, np.sin(run * 2 * np.pi / 0.0075))
                    height[near] += 0.0005 * thread
                    tone[near] += 0.45 * thread
        return height.reshape(g.u.shape), tone.reshape(g.u.shape), 0.0
    return draw


def mirrored(make, start: Place, end: Place, *rest, **more) -> list:
    """The same fold on both halves of a sheet that is alike left and right."""
    side = more.pop("side", 1)
    other = [(1 - p[0], p[1]) for p in (start, end)]
    bend = more.pop("bend", 0.0)
    return [make(start, end, *rest, bend=bend, side=side, **more), make(*other, *rest, bend=-bend, side=-side, **more)]
