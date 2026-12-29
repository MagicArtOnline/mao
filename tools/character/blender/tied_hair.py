"""Hair drawn to one place: a tail, a bun."""
from __future__ import annotations

import numpy as np

from flows import hairline
from groom import ARCH, DOWN, FLAT, SHORTENS, STAYS, Groom
from head import scalp, smooth, unit


def sideburn(p) -> np.ndarray:
    """The short hair in front of the ear, which no band catches: drawn back it would run through the ear."""
    return (p[:, 1] < 0.738) & (p[:, 2] > 0.040)


def drawn_to(g: Groom, knot: np.ndarray, lift: float, keep=None, counts=(190, 200, 60), tiles=("dense", "middle", "wisp"), line=None) -> None:
    """All hair lies close and runs to a knot."""
    g.cut = STAYS
    for layer, count in enumerate(counts):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 31 + layer, lambda p: (scalp(p) > 0.001) & ~sideburn(p) & (keep(p) if keep else True))):
            way = np.linalg.norm(knot - p)
            if way < 0.018:
                continue
            up = (0.0015 + lift * smooth(0.02, 0.10, way)) * (0.5, 0.9, 1.15)[layer] * g.rng.uniform(0.8, 1.2)
            off = g.rng.normal(0, 0.04, 3)

            def flow(q, t, off=off, p=p):
                # round the ear, not through it
                ear = smooth(0.038, 0.018, np.hypot(q[1] - 0.722, q[2] - 0.052)) if abs(q[0]) > 0.055 else 0
                part = np.array([np.sign(p[0] - line) * 0.9, 0, 0]) * smooth(0.25, 0.0, t) if line is not None else 0
                return unit(knot - q) + off + part + np.array([0, 1.4 * ear, -0.2 * ear])

            path = g.grow(p, n, way * 1.45, flow, lambda t: 0.001 + up * np.sin(min(1, t * 1.6) * 1.5708), hold=0.7, step=0.006, stop=lambda q: np.linalg.norm(q - knot) < 0.011)
            if len(path) >= 4:
                g.strip(path, 7, (0.020, 0.016, 0.008)[layer], tiles[layer], ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.10), root=0.8, tip=0.55)
    # a closed row of roots along the edge, and fine hairs that run in with them
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, 110, 37, lambda p: (np.abs(scalp(p) - 0.003) < 0.0028) & ~sideburn(p) & (keep(p) if keep else True), 0.7)):
        way = np.linalg.norm(knot - p)
        path = g.grow(p, n, min(0.075, way), lambda q, t: unit(knot - q) + g.rng.normal(0, 0.03, 3), lambda t: 0.0012 + 0.6 * lift * smooth(0, 0.6, t), hold=0.7, step=0.005)
        g.strip(path, 6, 0.017, "middle", ARCH, 1, 0, root=0.8, tip=0.7)
    hairline(g, 340, 0.026, lambda q, t: DOWN + 0.2 * unit(knot - q) if sideburn(q[None])[0] else knot - q, depth=0.007)
    g.cut = SHORTENS


def tail(g: Groom, start: np.ndarray, out: np.ndarray, length: float, wide: float, tiles=("dense", "middle", "wisp"), count: int = 76, curl: float = 0.0) -> None:
    """A free bundle: full from the band on, it rises a little, falls and thins to a brush of locks."""
    side = unit(np.cross([0, 1.0, 0], out))
    t = np.linspace(0, 1, 28)
    for i in range(count):
        a, ring, chance = i * 2.39996, np.sqrt((i + 0.5) / count), g.rng.random()
        size = length * (0.74 + 0.30 * chance)
        belly = 0.40 + 0.60 * smooth(0, 0.22, t) - 0.68 * smooth(0.45, 1, t)
        axis = start + out * (0.025 * np.sin(np.minimum(1, t * 4.0) * 1.5708) - 0.024 * smooth(0.22, 0.7, t))[:, None] + DOWN * (size * t - 0.022 * np.sin(np.minimum(1, t * 4.5) * 3.1416))[:, None]
        axis = axis + (side * 0.010 * np.sin(t * 4.2 + 0.4)[:, None] + out * 0.008 * np.sin(t * 5.0)[:, None]) * smooth(0.15, 0.6, t)[:, None]
        bundle = 0.0060 * np.stack([np.sin(3 * a + t * 5), 0 * t, np.cos(2 * a + t * 4)], axis=1) * smooth(0.2, 0.9, t)[:, None]
        path = axis + (side * np.cos(a) + out * np.sin(a) * 0.9) * ring * (wide * belly)[:, None] + bundle
        path += curl * np.stack([np.sin(t * 14 + a), 0 * t, np.cos(t * 12 + a)], axis=1) * smooth(0.1, 0.5, t)[:, None]
        for k in range(4, len(path)):
            _, n, far = g.head.near(path[k])
            if far < 0.005 + 0.006 * chance:
                path[k] += n * (0.005 + 0.006 * chance - far)
        layer = 0 if ring < 0.7 and i % 2 == 0 else 2 if i % 4 == 2 and ring > 0.6 else 1
        s = g.strip(path, 11, (0.024, 0.017, 0.009)[layer], tiles[layer], ARCH if layer < 2 else FLAT, layer, 0, root=0.7, tip=0.55, early=1.2)
        turn_out(s, axis)


def turn_out(s, axis: np.ndarray) -> None:
    """Lays a strip round a bundle's middle line instead of round the head."""
    way = unit(np.gradient(s.points, axis=0))
    middle = np.stack([np.interp(np.linspace(0, 1, len(s.points)), np.linspace(0, 1, len(axis)), axis[:, k]) for k in range(3)], axis=1)
    s.side = unit(np.cross(way, s.points - middle + 1e-5))


def band(g: Groom, at: np.ndarray, out: np.ndarray, size: float, turns: int = 2) -> None:
    """A lock of the same hair wound round the knot."""
    side = unit(np.cross([0, 1.0, 0], out) + 1e-6)
    up = np.cross(out, side)
    a = np.linspace(0, 6.283 * turns, 13 * turns)
    path = at + (side * np.cos(a)[:, None] + up * np.sin(a)[:, None]) * size + out * np.linspace(-0.004, 0.004, len(a))[:, None]
    s = g.strip(path, 13 * turns, 0.012, "dense", ARCH, 0, root=1, tip=1)
    s.side = np.repeat(out[None], len(path), axis=0)


def tied_back(g: Groom) -> None:
    out = unit(np.array([0, 0.05, -1.0]))
    knot = np.array([0, 0.728, -0.052])
    drawn_to(g, knot, 0.007)
    g.cut = STAYS
    band(g, knot + out * 0.008, out, 0.0105)
    g.cut = SHORTENS
    tail(g, knot, out, 0.33, 0.028)
    face_strands(g)


def face_strands(g: Groom, count: int = 18, length: float = 0.075) -> None:
    """A few fine strands at the temples that the band did not catch."""
    g.cut = STAYS
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 47, lambda p: (np.abs(scalp(p) - 0.003) < 0.004) & (np.abs(p[:, 0]) > 0.040) & (p[:, 2] > 0.055), 0.2)):
        side, off = np.sign(p[0]), g.rng.normal(0, 0.12, 3)
        path = g.grow(p, n, length * g.rng.uniform(0.4, 1.0), lambda q, t: np.array([side * 0.35 * (1 - 2 * t), -1, 0.30 * (1 - 2.2 * t)]) + off,
                      lambda t: 0.001 + 0.004 * np.sin(t * 2.4), hold=0.35, step=0.005)
        g.strip(path, 7, 0.0085, "wisp", FLAT, 2, g.rng.normal(0, 0.3), root=1, tip=0.4)
    g.cut = SHORTENS


def knot_high(g: Groom) -> None:
    """A bun on the crown."""
    out = unit(np.array([0, 0.95, -0.55]))
    knot = np.array([0, 0.846, -0.014])
    drawn_to(g, knot, 0.007)
    g.cut = STAYS
    bun(g, knot + out * 0.016, out, 0.026)


def bun(g: Groom, at: np.ndarray, out: np.ndarray, size: float) -> None:
    """Locks wound round each other into a ball."""
    side = unit(np.cross([1.0, 0, 0.2], out))
    up = np.cross(out, side)
    for i in range(34):
        tilt, a0 = g.rng.uniform(-1.0, 1.0), g.rng.random() * 6.283
        a = a0 + np.linspace(0, g.rng.uniform(2.2, 3.6), 12)
        high = tilt + 0.55 * np.sin(np.linspace(0, 3.1416, 12) + i)
        high = np.clip(high, -1.05, 1.05)
        r = size * np.sqrt(np.maximum(0.05, 1.15 - high ** 2 * 0.8)) * g.rng.uniform(0.92, 1.04)
        path = at + (side * np.cos(a)[:, None] + up * np.sin(a)[:, None]) * r[:, None] + out * (high * size * 0.72)[:, None]
        s = g.strip(path, 9, 0.018 if i % 4 else 0.010, "dense" if i % 4 else "middle", ARCH, 0 if i % 2 else 1, root=0.9, tip=0.7)
        turn_out(s, np.repeat(at[None], 9, axis=0))
