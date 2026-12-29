"""Braids, locs and rows of flat braids."""
from __future__ import annotations

import numpy as np

from flows import face_guard, fan, front_of, hairline, rooted, short_cover, sky, swirl_line
from groom import ARCH, DOWN, FLAT, LEADS, RIDES, TUBE, Groom
from head import SKULL, scalp, smooth, unit
from long_hair import lane
from tied_hair import band, drawn_to, turn_out


def plait(g: Groom, axis: np.ndarray, out: np.ndarray, width: float, turns: float, tile: str = "dense", points: int = 34) -> None:
    """A thick braid from three real bundles that pass over each other; it thins towards its end."""
    p = Groom.resample(axis, points)
    t = np.linspace(0, 1, points)
    way = unit(np.gradient(p, axis=0))
    outs = unit(np.stack([np.interp(t, np.linspace(0, 1, len(out)), out[:, k]) for k in range(3)], axis=1))
    side = unit(np.cross(way, outs))
    outs = np.cross(side, way)
    thin = 1 - 0.45 * t
    for k in range(3):
        a = 6.283 * (t * turns + k / 3)
        path = p + side * (np.sin(a) * width * 0.27 * thin)[:, None] + outs * (np.cos(2 * a) * width * 0.13 * thin)[:, None]
        s = g.strip(path, points, width * 0.60, tile, TUBE, 0, root=0.9, tip=0.9)
        s.width = width * 0.60 * thin
        s.side = side.copy()


def tuft(g: Groom, at: np.ndarray, way: np.ndarray, width: float, length: float) -> None:
    for i in range(7):
        a = i * 0.9
        out = unit(np.array([np.cos(a), 0.0, np.sin(a)]))
        t = np.linspace(0, 1, 6)[:, None]
        path = at + way * t * length + out * width * 0.35 * np.sin(t * 2.4)
        s = g.strip(path, 4, width * 0.8, "middle", FLAT, 1, root=0.6, tip=0.6)
        turn_out(s, np.repeat(at[None], 4, axis=0) + way * t[:4] * length)


def falling(g: Groom, start: np.ndarray, first: np.ndarray, length: float, clear: float, step: float = 0.01) -> tuple[np.ndarray, np.ndarray]:
    """A line that leaves a knot and lies down over neck and back. Returns points and directions away from the body."""
    p, way, path, outs = start, unit(first), [start], [unit(first)]
    for _ in range(int(length / step)):
        way = unit(way * 0.72 + DOWN * 0.28)
        q = p + way * step
        _, n, far = g.head.near(q)
        q = q + n * (clear - far) if far < clear else q - n * min(0.004, (far - clear) * 0.25)
        way = unit(q - p)
        p = q
        path.append(p)
        outs.append(n)
    out = np.array(outs)
    for _ in range(8):
        out[1:-1] = unit(out[:-2] + out[1:-1] + out[2:])
    path = np.array(path)
    for _ in range(6):
        path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
    return path, out


def one_braid(g: Groom) -> None:
    out = unit(np.array([0, 0.05, -1.0]))
    knot = np.array([0, 0.716, -0.048])
    drawn_to(g, knot, 0.008, line=0.018)
    path, outs = falling(g, knot, out + 0.4 * DOWN, 0.40, 0.017)
    g.cut = LEADS
    plait(g, path, outs, 0.040, 5.2)
    g.cut = RIDES
    band(g, path[-1], unit(path[-1] - path[-3]), 0.0085, 2)
    tuft(g, path[-1], unit(path[-1] - path[-4]), 0.020, 0.055)


def cornrows(g: Groom) -> None:
    """Rows of flat braids from the forehead over the head to the nape, with bare lines between them."""
    rows = 11
    for i in range(rows):
        u = (i + 0.5) / rows * 2 - 1
        across = np.array([1.0, 0, 0])
        lean = u * 1.32
        plane = np.array([np.sin(lean), np.cos(lean), 0])
        path = []
        for a in np.linspace(-0.25, 3.05, 64):
            way = plane * np.sin(max(a, 0.02)) + np.array([0, 0, np.cos(a)]) + sky(0.10 * np.sin(a))
            if a > 1.9:
                way = way + np.array([-np.sin(lean) * (a - 1.9) * 0.45, -(a - 1.9) * 0.9, 0])
            hit = g.head.tree.ray_cast((SKULL + unit(way) * 0.3).tolist(), (-unit(way)).tolist())
            q = np.array(hit[0])
            if scalp(q) > 0.001 and g.head.near(q)[2] < 0.01:
                path.append(q + np.array(hit[1]) * 0.0020)
        if len(path) < 6:
            continue
        path = np.array(path)
        for _ in range(3):
            path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
        s = g.strip(path, 18, 0.0125, "braid", ARCH, 0, root=0.55, tip=0.9)
        s.width = 0.0125 * (0.55 + 0.45 * smooth(0, 0.12, np.linspace(0, 1, 18)))
        end = path[-1]
        hang, _ = falling(g, end, unit(path[-1] - path[-4]) + 0.3 * across * u * 0, 0.11 + 0.02 * g.rng.random(), 0.006)
        hang[:, 0] *= 1 - 0.45 * smooth(0, 0.8, np.linspace(0, 1, len(hang)))  # the ends hang together
        s = g.strip(hang, 7, 0.0095, "braid", TUBE, 0, root=1, tip=0.7)
    hairline(g, 170, 0.009, lambda q, t: np.array([0, 0.3, -1.0]), 0.0008, tile="baby", width=0.007, where=lambda p: p[:, 1] > 0.772)


def cords(g: Groom, count: int, size: float, tile: str, end: float, lift: float, line: float = 0.0, spread: float = 0.09, tied: bool = False, points: int = 12) -> None:
    """Locs or many small braids: round cords that hang from their own roots."""
    for p, n in rooted(g, count, 53, lambda p: (scalp(p) > 0.004) & ((np.abs(p[:, 0] - line) > 0.007) | (p[:, 1] < 0.80)), line, size * 1.15):
        chance, high, front = g.rng.random(), float(smooth(0.70, 0.845, p[1])), front_of(p)
        away = 1.0 if p[0] + (chance - 0.5) * 0.015 > line else -1.0
        off = g.rng.normal(0, spread, 3)
        up = size * 0.55 + lift * (0.25 + 0.75 * high) * (0.35 + chance)

        behind, down = float(smooth(0.050, 0.005, p[2])), fan(p)
        chest, wide = p[2] + 0.02 * (chance - 0.5) > 0.062, 0.055 + 0.050 * g.rng.random() if p[2] > 0.05 else 0.105

        def flow(q, t, away=away, front=front, off=off, behind=behind, down=down, chest=chest, wide=wide):
            on_top = smooth(0.78, 0.83, q[1])
            over = unit(np.array([away * 0.8, 0.1, -0.55 - 0.5 * front])) * (1 - behind) + down * behind
            fall = np.array([away * 0.04, -1, -0.45 * front * smooth(0.70, 0.76, q[1]) - 0.05])
            if end < 0.55:
                low = smooth(0.715, 0.66, q[1])
                fall = unit(fall) * (1 - low) + unit(lane(q, away, chest, wide)) * low
            return unit(fall) * (1 - on_top) + unit(over) * on_top + off

        stop_at = end + 0.03 * chance
        path = g.grow(p, n, 0.60, flow, lambda t: 0.001 + up * (0.55 * smooth(0, 0.05, t) + 0.45 * smooth(0.12, 0.32, t)), hold=0.35, step=0.0085, guard=face_guard(away, 0.068 + 0.012 * chance), stop=lambda q: q[1] < stop_at)
        if len(path) < 4:
            continue
        for _ in range(12):
            path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
        s = g.strip(g.relax(path, lambda t: size * 0.6), points, size, tile, TUBE, 0 if chance < 0.6 else 1, root=0.7, tip=0.85, early=1.25)
        s.width[-1] *= 0.45  # round ends
    # short coils between the roots, or the crown looks bare
    short_cover(g, 420, 0.007, swirl_line, 0.0008, width=0.013, tile="small coils", rank=2)
    hairline(g, 120, 0.009, swirl_line, 0.0008)


def locs(g: Groom) -> None:
    cords(g, 160, 0.0100, "loc", 0.590, 0.016, points=10)


def small_braids(g: Groom) -> None:
    cords(g, 132, 0.0084, "braid", 0.400, 0.012, line=0.02, spread=0.05, points=11)
