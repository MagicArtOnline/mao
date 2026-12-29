"""Ties points of the new head to the old one: each follows the smooth surface that the old, coarse mesh stands for."""
from __future__ import annotations

from collections import defaultdict

import numpy as np
import scipy.sparse as sp
import trimesh
from trimesh.proximity import closest_point

from face.cage import Cage

SPLITS = 3
MOST = 14


class Surface:
    """Catmull-Clark subdivision of the old head, kept as shares of its own points."""

    def __init__(self, cage: Cage):
        self.cage = cage
        count = len(cage.points)
        shares = sp.identity(count, format="csr")
        quads = cage.head
        self.grid = [quads]
        for _ in range(SPLITS):
            quads, step = split(quads, shares.shape[0])
            shares = step @ shares
        self.shares = shares.tocsr()
        self.quads = quads  # quads of one old quad follow each other: 4 ** SPLITS of them

    def at(self, points: np.ndarray) -> sp.csr_matrix:
        """Shares of the old points for the places nearest to the given points."""
        head = self.cage.head
        tris = np.concatenate([head[:, [0, 1, 2]], head[:, [0, 2, 3]]])
        near, _, tri = closest_point(trimesh.Trimesh(self.cage.points, tris, process=False), points)
        rows, cols, data = [], [], []
        size = 2 ** SPLITS
        for i, (p, t) in enumerate(zip(near, tri)):
            corners = self.cage.points[head[t % len(head)]]
            u, v = place_in(corners, p)
            block = self.quads[(t % len(head)) * size * size:(t % len(head) + 1) * size * size]
            x, y = min(int(u * size), size - 1), min(int(v * size), size - 1)
            quad = block[order(x, y)]
            fu, fv = turned(u * size, v * size, x, y)
            for c, w in zip(quad, ((1 - fu) * (1 - fv), fu * (1 - fv), fu * fv, (1 - fu) * fv)):
                rows.append(i)
                cols.append(c)
                data.append(w)
        return few(sp.csr_matrix((data, (rows, cols)), shape=(len(points), self.shares.shape[0])) @ self.shares)


def few(shares: sp.csr_matrix, most: int = MOST) -> sp.csr_matrix:
    """Only the largest shares of each row, summing to 1."""
    shares = shares.tocsr()
    rows, cols, data = [], [], []
    for i in range(shares.shape[0]):
        a, b = shares.indptr[i], shares.indptr[i + 1]
        keep = np.argsort(-shares.data[a:b])[:most]
        w = shares.data[a:b][keep]
        rows += [i] * len(keep)
        cols += shares.indices[a:b][keep].tolist()
        data += (w / w.sum()).tolist()
    return sp.csr_matrix((data, (rows, cols)), shape=shares.shape)


def split(quads: np.ndarray, count: int) -> tuple[np.ndarray, sp.csr_matrix]:
    """One Catmull-Clark step. Each quad becomes four, first corner first, each starting at the old corner."""
    edges: dict[tuple[int, int], int] = {}
    owners = defaultdict(list)
    for f, q in enumerate(quads.tolist()):
        for k in range(4):
            e = (min(q[k], q[(k + 1) % 4]), max(q[k], q[(k + 1) % 4]))
            edges.setdefault(e, len(edges))
            owners[e].append(f)
    n, m = len(quads), len(edges)
    face_row = sp.csr_matrix((np.full(4 * n, 0.25), (np.repeat(np.arange(n), 4), quads.ravel())), shape=(n, count))
    keys = np.array(list(edges))
    middle = sp.csr_matrix((np.full(2 * m, 0.5), (np.repeat(np.arange(m), 2), keys.ravel())), shape=(m, count))
    inside = np.array([len(owners[tuple(e)]) == 2 for e in keys.tolist()])
    beside = sp.csr_matrix((np.concatenate([[1 / len(owners[tuple(e)])] * len(owners[tuple(e)]) for e in keys.tolist()]),
                            (np.concatenate([[i] * len(owners[tuple(e)]) for i, e in enumerate(keys.tolist())]), np.concatenate([owners[tuple(e)] for e in keys.tolist()]))), shape=(m, n)) @ face_row
    edge_row = sp.diags(np.where(inside, 0.5, 1.0)) @ middle + sp.diags(np.where(inside, 0.5, 0.0)) @ beside
    faces_of = sp.csr_matrix((np.ones(4 * n), (quads.ravel(), np.repeat(np.arange(n), 4))), shape=(count, n))
    edges_of = sp.csr_matrix((np.ones(2 * m), (keys.ravel(), np.repeat(np.arange(m), 2))), shape=(count, m))
    valence = np.asarray(edges_of.sum(axis=1)).ravel()
    rim = edges_of @ sp.diags((~inside).astype(float))
    on_rim = np.asarray(rim.sum(axis=1)).ravel() > 0
    v = np.maximum(valence, 1)
    ones = sp.identity(count, format="csr")
    free = sp.diags(1 / v ** 2) @ faces_of @ face_row + sp.diags(2 / v ** 2) @ edges_of @ middle + sp.diags((v - 3) / v) @ ones
    held = 0.5 * ones + sp.diags(0.5 / np.maximum(np.asarray(rim.sum(axis=1)).ravel(), 1)) @ rim @ middle
    loose = valence == 0
    corner = sp.diags((~on_rim & ~loose).astype(float)) @ free + sp.diags(on_rim.astype(float)) @ held + sp.diags(loose.astype(float)) @ ones
    e_at, f_at = count, count + m
    out = []
    for f, q in enumerate(quads.tolist()):
        mid = [e_at + edges[(min(q[k], q[(k + 1) % 4]), max(q[k], q[(k + 1) % 4]))] for k in range(4)]
        out += [[q[k], mid[k], f_at + f, mid[k - 1]] for k in range(4)]
    return np.array(out), sp.vstack([corner, edge_row, face_row]).tocsr()


def _layout() -> tuple[dict, dict]:
    """Which small quad covers cell (x, y) of an old quad, and where its corners lie: found by splitting a unit square."""
    corners = [np.array([[0, 0], [1, 0], [1, 1], [0, 1]], float)]
    for _ in range(SPLITS):
        following = []
        for q in corners:
            mid = [(q[k] + q[(k + 1) % 4]) / 2 for k in range(4)]
            following += [np.array([q[k], mid[k], q.mean(axis=0), mid[k - 1]]) for k in range(4)]
        corners = following
    size = 2 ** SPLITS
    cells = {tuple((q.mean(axis=0) * size).astype(int)): i for i, q in enumerate(corners)}
    return cells, {i: q * size for i, q in enumerate(corners)}


_CELLS, _CORNERS = _layout()


def order(x: int, y: int) -> int:
    return _CELLS[(x, y)]


def turned(u: float, v: float, x: int, y: int) -> tuple[float, float]:
    q = _CORNERS[_CELLS[(x, y)]]
    d = np.array([u, v]) - q[0]
    return float(np.clip(d @ (q[1] - q[0]), 0, 1)), float(np.clip(d @ (q[3] - q[0]), 0, 1))


def place_in(c: np.ndarray, p: np.ndarray) -> tuple[float, float]:
    """The two coordinates of p in a quad (c0, c1, c2, c3), by a few Newton steps."""
    u = v = 0.5
    for _ in range(8):
        at = (1 - u) * (1 - v) * c[0] + u * (1 - v) * c[1] + u * v * c[2] + (1 - u) * v * c[3] - p
        du, dv = (1 - v) * (c[1] - c[0]) + v * (c[2] - c[3]), (1 - u) * (c[3] - c[0]) + u * (c[2] - c[1])
        a, b, d = du @ du, du @ dv, dv @ dv
        det = max(a * d - b * b, 1e-18)
        u, v = np.clip([u - (d * (du @ at) - b * (dv @ at)) / det, v - (a * (dv @ at) - b * (du @ at)) / det], 0, 1)
    return float(u), float(v)
