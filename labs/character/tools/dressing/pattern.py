"""Flat pattern pieces: drawing their outlines, cutting them into triangles, and grading one cut to other bodies.

Every form gets its own outlines but the same triangles, so point 512 of the shirt is the same place of the shirt on every body. That is what
lets the game mix clothes made on different forms."""
from __future__ import annotations

from dataclasses import dataclass, field
from typing import Callable

import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt


def curve(*points, bend=0.0, steps=24):
    """A smooth line through points; with two points and a bend, a bow to the left of the way."""
    p = np.array(points, float)
    if len(p) == 2:
        if bend == 0:
            return p
        t = np.linspace(0, 1, steps)[:, None]
        way = p[1] - p[0]
        return p[0] + way * t + np.array([-way[1], way[0]]) * bend * 4 * t * (1 - t)
    # centripetal Catmull-Rom, with ends that run on
    q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = [p[0]]
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        t0, t1 = 0, np.linalg.norm(b - a) ** 0.5
        t2 = t1 + np.linalg.norm(c - b) ** 0.5
        t3 = t2 + np.linalg.norm(d - c) ** 0.5
        for t in np.linspace(t1, t2, steps)[1:]:
            a1, a2, a3 = ((t1 - t) * a + (t - t0) * b) / (t1 - t0), ((t2 - t) * b + (t - t1) * c) / (t2 - t1), ((t3 - t) * c + (t - t2) * d) / (t3 - t2)
            b1, b2 = ((t2 - t) * a1 + (t - t0) * a2) / (t2 - t0), ((t3 - t) * a2 + (t - t1) * a3) / (t3 - t1)
            out.append(((t2 - t) * b1 + (t - t1) * b2) / (t2 - t1))
    return np.array(out)


def length(line):
    return np.linalg.norm(np.diff(line, axis=0), axis=1).sum()


def divide(line, count):
    """The line as count equal steps."""
    far = np.append(0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1)))
    at = np.linspace(0, far[-1], count + 1)
    return np.stack([np.interp(at, far, line[:, k]) for k in range(line.shape[1])], 1)


@dataclass
class Piece:
    """A piece of cloth: its edges in order round the outline (anticlockwise), and where each of its points starts round the form."""
    name: str
    edges: dict[str, np.ndarray]
    place: Callable[[np.ndarray], np.ndarray]
    stiff: float = 0.0


@dataclass
class Garment:
    pieces: list[Piece]
    # (piece, edge, piece, edge): sewn from the start of the first to the END of the second, as two outlines meet; with a fifth word both run
    # the same way, as when one piece is turned over
    seams: list[tuple[str, ...]]
    hem: list[tuple[str, str]] = field(default_factory=list)


@dataclass
class Cut:
    """The triangles of a garment: the coarse ones the game draws, and the fine ones the cloth is worked out with."""
    flat: np.ndarray
    start: np.ndarray
    piece: np.ndarray
    coarse_count: int
    coarse: np.ndarray
    fine: np.ndarray
    sewn: np.ndarray
    edge: dict[tuple[str, str], np.ndarray]
    names: list[str]
    stiff: np.ndarray
    # the two coarse points each of the later points lies between
    between: np.ndarray


class Cutter:
    """Cuts a garment once, on the first form, and grades the cut to all others."""

    def __init__(self, first: Garment, size: float):
        self.size = size
        self.counts = {}
        self.plans = {}
        joined = {}
        for a, b, c, d, *_ in first.seams:
            joined[(a, b)] = (c, d)
            joined[(c, d)] = (a, b)
        lines = {(p.name, e): length(line) for p in first.pieces for e, line in p.edges.items()}
        for key, far in lines.items():
            far = max(far, lines.get(joined.get(key), 0))
            self.counts[key] = max(1, round(far / size))
        for p in first.pieces:
            outline = self._outline(p)
            inner, triangles = self._fill(outline)
            points = np.concatenate([outline, inner])
            self.plans[p.name] = (points, triangles)

    def _outline(self, p):
        return np.concatenate([divide(line, self.counts[(p.name, e)])[:-1] for e, line in p.edges.items()])

    def _fill(self, outline):
        n, h = len(outline), self.size
        low, high = outline.min(0), outline.max(0)
        rows = np.arange(low[1], high[1] + h, h * 0.866)
        grid = np.array([(x + (r % 2) * h / 2, y) for r, y in enumerate(rows) for x in np.arange(low[0] - h, high[0] + h, h)])
        a, b = outline, np.roll(outline, -1, 0)
        way = b - a
        to = grid[:, None] - a[None]
        t = np.clip((to * way).sum(-1) / np.maximum((way * way).sum(-1), 1e-12), 0, 1)
        far = np.linalg.norm(to - t[..., None] * way, axis=-1).min(1)
        inside = np.zeros(len(grid), bool)
        for (x0, y0), (x1, y1) in zip(a, b):
            cross = (y0 > grid[:, 1]) != (y1 > grid[:, 1])
            with np.errstate(divide="ignore", invalid="ignore"):
                inside ^= cross & (grid[:, 0] < (x1 - x0) * (grid[:, 1] - y0) / (y1 - y0) + x0)
        grid = grid[inside & (far > 0.62 * h)]
        for _ in range(3):
            points = np.concatenate([outline, grid])
            found, _, faces, origin, *_ = delaunay_2d_cdt([Vector(p) for p in points], [(i, (i + 1) % n) for i in range(n)], [], 1, 1e-7)
            if len(found) != len(points):
                raise RuntimeError("a pattern outline crosses itself")
            triangles = np.array([f[:] for f in faces])
            total, count = np.zeros_like(points), np.zeros(len(points))
            for i, j in ((0, 1), (1, 2), (2, 0)):
                for x, y in ((i, j), (j, i)):
                    np.add.at(total, triangles[:, x], points[triangles[:, y]])
                    np.add.at(count, triangles[:, x], 1)
            grid = (total / np.maximum(count, 1)[:, None])[n:]
        c = points[triangles]
        side = (c[:, 1, 0] - c[:, 0, 0]) * (c[:, 2, 1] - c[:, 0, 1]) - (c[:, 1, 1] - c[:, 0, 1]) * (c[:, 2, 0] - c[:, 0, 0])
        triangles[side < 0] = triangles[side < 0][:, ::-1]
        return points[n:], triangles

    @staticmethod
    def _grade(points, triangles, outline):
        """Carries the inner points of a cut along with its outline, as evenly as possible."""
        n = len(outline)
        if len(points) == n:
            return outline
        m = len(points)
        weight = np.zeros((m, m))
        for i, j in ((0, 1), (1, 2), (2, 0)):
            weight[triangles[:, i], triangles[:, j]] = weight[triangles[:, j], triangles[:, i]] = 1
        moved = outline - points[:n]
        inner = np.diag(weight.sum(1))[n:, n:] - weight[n:, n:]
        return np.concatenate([outline, points[n:] + np.linalg.solve(inner, weight[n:, :n] @ moved)])

    def cut(self, garment: Garment) -> Cut:
        flat, piece, triangles, edge, stiff, places, at = [], [], [], {}, [], [], 0
        for k, p in enumerate(garment.pieces):
            plan, own = self.plans[p.name]
            outline = self._outline(p)
            points = self._grade(plan, own, outline)
            first = 0
            for e in p.edges:
                count = self.counts[(p.name, e)]
                edge[(p.name, e)] = at + (first + np.arange(count + 1)) % len(outline)
                first += count
            flat.append(points)
            piece.append(np.full(len(points), k))
            stiff.append(np.full(len(points), p.stiff))
            triangles.append(own + at)
            at += len(points)
        flat, piece, stiff, coarse = np.concatenate(flat), np.concatenate(piece), np.concatenate(stiff), np.concatenate(triangles)
        # one more point in the middle of every side gives the fine triangles; the first points stay the coarse ones
        sides = np.sort(np.concatenate([coarse[:, [0, 1]], coarse[:, [1, 2]], coarse[:, [2, 0]]]), 1)
        pairs, back = np.unique(sides, axis=0, return_inverse=True)
        middle = at + back.reshape(3, -1)
        fine = np.concatenate([np.stack([coarse[:, 0], middle[0], middle[2]], 1), np.stack([middle[0], coarse[:, 1], middle[1]], 1),
                               np.stack([middle[2], middle[1], coarse[:, 2]], 1), np.stack([middle[0], middle[1], middle[2]], 1)])
        flat = np.concatenate([flat, flat[pairs].mean(1)])
        piece, stiff = np.concatenate([piece, piece[pairs[:, 0]]]), np.concatenate([stiff, stiff[pairs[:, 0]]])
        number = {tuple(p): at + i for i, p in enumerate(pairs.tolist())}
        for key, line in edge.items():
            both = np.empty(2 * len(line) - 1, int)
            both[::2] = line
            both[1::2] = [number[(min(a, b), max(a, b))] for a, b in zip(line, line[1:])]
            edge[key] = both
        sewn = []
        for a, b, c, d, *turned in garment.seams:
            sewn.append(np.stack([edge[(a, b)], edge[(c, d)][::1 if turned else -1]], 1))
        start = np.empty((len(flat), 3))
        for k, p in enumerate(garment.pieces):
            start[piece == k] = p.place(flat[piece == k])
        return Cut(flat, start, piece, at, coarse, fine, np.concatenate(sewn), edge, [p.name for p in garment.pieces], stiff, pairs)
