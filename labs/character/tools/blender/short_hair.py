"""Short hair: cropped, combed to a side, forward or back."""
from __future__ import annotations

import numpy as np

from flows import face_guard, front_of, hairline, rooted, short_cover, swirl, swirl_line, top_of
from groom import ARCH, FLAT, Groom
from head import scalp, smooth, unit


def cropped(g: Groom) -> None:
    short_cover(g, 1500, lambda p: 0.013 + 0.012 * top_of(p), swirl, 0.004, width=0.014)
    short_cover(g, 700, lambda p: 0.014 + 0.016 * top_of(p), swirl, 0.0075, width=0.013, seed=8, spread=0.28)
    hairline(g, 150, 0.010, swirl)


def buzz(g: Groom) -> None:
    short_cover(g, 1900, 0.0075, swirl, 0.0018, width=0.011)
    hairline(g, 160, 0.006, swirl, 0.0008)


def side_part(g: Groom, line: float = 0.030, top_length: float = 0.135, sides: float = 0.036, wave: str = "", lift: float = 0.017, lean: float = 0.45) -> None:
    def flow_of(p):
        away = 1.0 if p[0] > line else -1.0
        top, front = top_of(p), front_of(p)
        off = g.rng.normal(0, 0.10, 3)

        def flow(q, t):
            over = np.array([away * (1.0 - 0.2 * front), 0.45 * front * (1 - 2.2 * t) - 0.7 * t, -lean - 0.6 * front * t])
            side = np.array([0, -1, -0.55])
            return unit(side) * (1 - top) + unit(over) * top + off
        return flow, away, top, front

    for (count, high, tile, wide, shape, seed, rank) in ((260, 0.45, wave + "dense", 0.021, ARCH, 1, 0), (240, 0.8, wave.strip() + ("" if wave else "middle"), 0.017, ARCH, 2, 1), (110, 1.0, wave + "wisp", 0.009, FLAT, 4, 2)):
        for p, n in rooted(g, count, seed, lambda p: (scalp(p) > 0.002) & (p[:, 1] > 0.735), line if rank == 0 else None):
            flow, away, top, front = flow_of(p)
            size = (sides * (1 - top) + top_length * top * (0.7 if away > 0 else 1.0)) * g.rng.uniform(0.85, 1.15)
            up = (0.003 + lift * top * (0.6 + 0.5 * front)) * high * g.rng.uniform(0.8, 1.2)
            path = g.grow(p, n, size, flow, lambda t: 0.001 + up * smooth(0, 0.45, t), hold=0.5, step=0.005, guard=face_guard(away, 0.066))
            g.strip(path, 7 if top > 0.3 else 4, wide * (0.75 + 0.25 * top), tile, shape, rank, g.rng.normal(0, 0.12), root=0.8, early=1.2)
    short_cover(g, 620, 0.016, swirl, 0.0035, keep=lambda p: p[:, 1] < 0.785)
    hairline(g, 120, 0.016, lambda q, t: flow_of(q)[0](q, t) if q[1] > 0.77 else swirl(q))


def swept_back(g: Groom, keep=lambda p: (p[:, 1] > 0.768) | (p[:, 2] < 0.015), length: float = 0.13, lift: float = 0.016, sides: bool = True) -> None:
    where = lambda p: (scalp(p) > 0.002) & (keep(p) if keep else True)
    for layer, (count, tile, wide) in enumerate(((200, "dense", 0.021), (230, "middle", 0.017), (90, "wisp", 0.009))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 81 + layer, where)):
            top, front = top_of(p), front_of(p)
            off = g.rng.normal(0, 0.10, 3)
            up = (0.003 + lift * top * (0.55 + 0.55 * front)) * (0.5, 0.85, 1.1)[layer] * g.rng.uniform(0.8, 1.2)
            size = (0.055 + (length - 0.055) * top) * g.rng.uniform(0.85, 1.12)
            path = g.grow(p, n, size, lambda q, t: np.array([0.35 * q[0] / 0.07, 0.35 * front * (1 - 2.5 * t) - 0.25 - 0.9 * smooth(0.02, -0.03, q[2]), -1.0]) + off,
                          lambda t: 0.001 + up * smooth(0, 0.3, t), hold=0.5, step=0.0055)
            g.strip(path, 7, wide, tile, ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.12), root=0.8)
    if sides:
        short_cover(g, 420, 0.018, swirl, 0.003, keep=lambda p: (p[:, 1] < 0.782) & (p[:, 2] > 0.0))
    hairline(g, 110, 0.016, lambda q, t: np.array([0.2 * np.sign(q[0]), 0.5 if q[1] > 0.77 else -0.5, -1.0]))


def shaved_sides(g: Groom) -> None:
    swept_back(g, keep=lambda p: (p[:, 1] > 0.797) | ((p[:, 2] < 0.0) & (p[:, 1] > 0.785)), length=0.15, lift=0.021, sides=False)
    short_cover(g, 1200, 0.0065, swirl, 0.0013, width=0.0105, keep=lambda p: p[:, 1] < 0.803)


def fringe_short(g: Groom) -> None:
    """Short layers combed forward to a soft fringe."""
    for layer, (count, tile, wide) in enumerate(((260, "dense", 0.019), (260, "middle", 0.016), (130, "wisp", 0.008))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 91 + layer, lambda p: scalp(p) > 0.002)):
            top, _front, off = top_of(p), front_of(p), g.rng.normal(0, 0.16, 3)
            up = (0.003 + 0.012 * top) * (0.5, 0.9, 1.2)[layer] * g.rng.uniform(0.8, 1.25)
            size = (0.030 + 0.034 * top) * g.rng.uniform(0.8, 1.2)
            path = g.grow(p, n, size, lambda q, t: swirl(q, 0.9) + np.array([0.55 * top, 0, 0]) + off, lambda t: 0.001 + up * smooth(0, 0.45, t), hold=0.5, step=0.005,
                          stop=lambda q: q[2] > 0.10 and q[1] < 0.768)
            if len(path) >= 4:
                g.strip(path, 5, wide, tile, ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.15), root=0.8)
    hairline(g, 110, 0.012, swirl_line)
