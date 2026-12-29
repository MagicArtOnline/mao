"""What all styles share: which way hair lies, where roots are, the soft edge of the hair."""
from __future__ import annotations

import numpy as np

from groom import FLAT, Groom
from head import scalp, smooth, unit

CROWN = np.array([0.006, 0.846, 0.000])


def sky(v: float) -> np.ndarray:
    return np.array([0, v, 0])


def top_of(p) -> float:
    """1 on top of the head, 0 at the sides and the back."""
    return float(smooth(0.785, 0.822, p[1]))


def front_of(p) -> float:
    return float(smooth(0.045, 0.115, p[2]))


def fan(p) -> np.ndarray:
    """Behind the crown hair falls every way from it, like water from a hill."""
    return unit(np.array([(p[0] - CROWN[0]) * 1.1, -0.012, min(-0.004, p[2] - CROWN[2] - 0.022)]))


def swirl(p, forward: float = 1.0) -> np.ndarray:
    """How short hair lies: from the crown forward on top, down and a little back elsewhere."""
    t = smooth(0.79, 0.83, p[1]) * smooth(-0.02, 0.03, p[2])
    side = np.sign(p[0]) * smooth(0.01, 0.05, abs(p[0]))
    down = np.array([0.25 * side, -1.0, -0.35 + 0.5 * front_of(p) * smooth(0.77, 0.79, p[1])])
    return unit(down * (1 - t) + np.array([0.25 + 0.3 * side, -0.25, forward]) * t)


def hairline(g: Groom, count: int, length: float, flow, lift: float = 0.0015, width: float = 0.013, tile: str = "baby", depth: float = 0.008, where=None) -> None:
    """Fine short hairs along the edge of the scalp, so that no hairline ends in a hard line."""
    keep = lambda p: (np.abs(scalp(p) - 0.25 * depth) < depth) & (where(p) if where else True)
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 77, keep, 0.5)):
        path = g.grow(p, n, length * g.rng.uniform(0.7, 1.2), flow, lambda t: 0.0006 + lift * t, hold=0.9, step=0.004)
        g.strip(path, 3, width * g.rng.uniform(0.8, 1.2), tile, FLAT, 2, g.rng.normal(0, 0.1), root=0.9, tip=0.8)


def parting(g: Groom, line: float, apart: float = 0.0045) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Roots close on both sides of a parting, from the forehead to the crown, so that only a fine line of skin shows."""
    points, normals = [], []
    for z in np.arange(0.135, 0.004, -apart):
        for side in (1, -1):
            hit = g.head.tree.ray_cast((line * smooth(-0.01, 0.04, z) + CROWN[0] * smooth(0.04, -0.01, z) + side * 0.0016, 0.95, z), (0, -1, 0))
            if hit[0] is not None and scalp(np.array(hit[0])) > 0.001:
                points.append(np.array(hit[0]))
                normals.append(np.array(hit[1]))
    return np.array(points), np.array(normals)


def edge_row(g: Groom, count: int, seed: int = 19):
    """A closed row at the forehead and temples, or skin shows between locks that part there."""
    return zip(*g.head.spread(g.head.scalp_triangles, count, seed, lambda p: (np.abs(scalp(p) - 0.006) < 0.003) & (p[:, 2] > 0.045), 0.6))


def rooted(g: Groom, count: int, seed: int, keep, line: float | None, apart: float = 0.0045):
    """Roots all over the scalp, and for the closed layer (line given) also along the parting."""
    p, n = g.head.spread(g.head.scalp_triangles, count, seed, keep)
    if line is not None:
        p2, n2 = parting(g, line, apart)
        p, n = np.concatenate([p, p2]), np.concatenate([n, n2])
    return zip(p, n)


def face_guard(away: float, wide: float = 0.069):
    """Keeps long hair beside the face instead of over it."""
    def guard(q):
        need = wide * smooth(0.800, 0.765, q[1]) * smooth(0.055, 0.085, q[2])
        if need > 0 and q[0] * away < need:
            q = q.copy()
            q[0] = away * need
        return q
    return guard


def short_cover(g: Groom, count: int, length, flow, lift: float, width: float = 0.013, tile: str = "short", keep=None, seed: int = 3, rank: int = 1, spread: float = 0.16) -> None:
    where = lambda p: (scalp(p) > 0.001) & (keep(p) if keep else True)
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, seed, where)):
        edge = float(smooth(0, 0.022, scalp(p)))
        size = (length(p) if callable(length) else length) * g.rng.uniform(0.8, 1.2) * (0.55 + 0.45 * edge)
        off = g.rng.normal(0, spread, 3)
        path = g.grow(p, n, size, lambda q, t: flow(q) + off, lambda t: 0.0008 + lift * edge * (0.25 + 0.75 * t), hold=0.7, step=min(0.004, size / 3))
        g.strip(path, 3, width * g.rng.uniform(0.85, 1.15), tile, FLAT, rank, g.rng.normal(0, 0.16), root=0.95, tip=0.9)


def swirl_line(q, t=0.0):
    return swirl(q)
