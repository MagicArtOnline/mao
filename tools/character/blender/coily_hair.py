"""Curls, coils and rounded coily hair."""
from __future__ import annotations

import numpy as np

from flows import face_guard, fan, front_of, hairline, rooted, short_cover, sky, swirl, swirl_line
from groom import ARCH, FLAT, Groom
from head import SKULL, scalp, smooth, unit


def curls(g: Groom, end: float, lift: float, counts=(180, 295, 100), keep=None, tile: str = "ringlet", wide: float = 0.021, size: float | None = None, line: float | None = 0.015) -> None:
    """Ringlets that spring off the head, over a closed layer of waves."""
    where = lambda p: (scalp(p) > 0.002) & (keep(p) if keep else True)
    for layer, count in enumerate(counts):
        for p, n in rooted(g, count, 61 + layer, where, line if layer == 0 else None):
            high, front, chance, off = float(smooth(0.70, 0.845, p[1])), front_of(p), g.rng.random(), g.rng.normal(0, 0.22, 3)
            # with a parting hair falls to its side of it; without one it falls every way
            away = (1.0 if p[0] > line else -1.0) if line is not None else float(np.clip(p[0] / 0.04 + g.rng.normal(0, 0.8), -1, 1))
            up = (0.004 + lift * (0.35 + 0.65 * high)) * (0.35, 0.85, 1.15)[layer] * g.rng.uniform(0.7, 1.25)
            length = 0.5 if size is None else size * g.rng.uniform(0.75, 1.2)

            behind, down = float(smooth(0.050, 0.005, p[2])) if line is not None else 0.0, fan(p)

            def flow(q, t, away=away, front=front, off=off, behind=behind, down=down):
                on_top = smooth(0.79, 0.83, q[1])
                over = np.array([away * 0.9, 0.25 * (1 - 2 * t), 0.35 * front * (1 - t) - 0.35]) * (1 - behind) + down * behind
                return unit(np.array([away * 0.10, -1, -0.45 * front])) * (1 - on_top) + unit(over) * on_top + off * (1 - 0.8 * smooth(0.15, 0.5, t))

            stop_at = end + 0.05 * chance * high + 0.012 * chance
            path = g.grow(p, n, length, flow, lambda t: 0.001 + up * smooth(0, 0.3, t), hold=0.3, step=0.006, guard=face_guard(away, 0.064 + 0.012 * chance) if line is not None else None, stop=lambda q: q[1] < stop_at)
            if len(path) < 4:
                continue
            if layer == 0:
                g.strip(path, 8, 0.024, "wavy dense", ARCH, 0, g.rng.normal(0, 0.2), root=0.8, early=1.35)
            else:
                g.strip(path, 7, wide * g.rng.uniform(0.75, 1.2), tile if chance > 0.35 else "loose curl", ARCH, layer, g.rng.normal(0, 0.45), root=0.6, tip=0.9)
    hairline(g, 120, 0.014, lambda q, t: swirl(q) + np.array([np.sin(q[0] * 900) * 0.6, 0, 0]))


def curly(g: Groom) -> None:
    curls(g, 0.605, 0.024)


def curly_top(g: Groom) -> None:
    curls(g, 0.772, 0.024, counts=(170, 380, 90), keep=lambda p: p[:, 1] > 0.787, size=0.062, line=None)
    short_cover(g, 1100, 0.008, swirl, 0.0016, width=0.011, keep=lambda p: p[:, 1] < 0.797)
    hairline(g, 90, 0.006, swirl_line, 0.0008, where=lambda p: p[:, 1] < 0.785)


def cloud(g: Groom, high: float, puffs: int, size: float, tile: str = "coils", keep=None, seed: int = 71, lumps: float = 0.10) -> None:
    """Coily hair: overlapping tufts of small springs in a rounded shape, closed below and open at the rim."""
    where = lambda p: (scalp(p) > 0.001) & (keep(p) if keep else True)
    for shell, (share, wide, count) in enumerate(((0.40, 1.25, 0.24), (0.74, 1.0, 0.30), (0.97, 0.8, 0.46))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, int(puffs * count), seed + shell, where)):
            edge = float(smooth(-0.002, 0.034 if high > 0.02 else 0.016, scalp(p)))
            away = unit(p - SKULL + sky(-0.012))
            out = unit(n * 0.45 + away * 0.55 + sky(0.18 * high / 0.05))
            lump = 1 + lumps * np.sin(p[0] * 71 + 1) * np.sin(p[1] * 63) * np.sin(p[2] * 67 + 2)
            beside = 0.28 + 0.72 * float(smooth(0.715, 0.800, p[1]))  # close round the ears and at the nape, not hanging in the air
            far = high * share * (0.22 + 0.78 * edge) * beside * lump * g.rng.uniform(0.93, 1.08)
            middle = p + out * far
            along = unit(np.cross(out, g.rng.normal(size=3)))
            tilt = g.rng.normal(0, (0.3, 0.5, 0.9)[shell])  # the outer tufts stand up more, so the rim is soft from every side
            along = unit(along + out * tilt)
            long = size * wide * (0.42 + 0.58 * edge) * g.rng.uniform(0.85, 1.15)
            t = np.linspace(-0.5, 0.5, 3)[:, None]
            path = middle + along * long * t - out * long * 0.5 * t * t  # bends over the round shape
            s = g.strip(path, 3, long, tile, FLAT, min(2, shell), 0, root=1, tip=1)
            s.side = np.repeat(unit(np.cross(along, out))[None], 3, axis=0)


def coily_round(g: Groom) -> None:
    cloud(g, 0.058, 3000, 0.028, lumps=0.06)
    hairline(g, 420, 0.006, swirl_line, 0.001, tile="small coils", width=0.0075, depth=0.006)


def coily_short(g: Groom) -> None:
    cloud(g, 0.016, 2700, 0.018, "small coils", lumps=0.03)
    hairline(g, 420, 0.006, swirl_line, 0.0008, tile="small coils", width=0.0075, depth=0.006)
