"""Small helpers for triangle and quad meshes."""
from __future__ import annotations

from collections import defaultdict

import numpy as np
import scipy.sparse as sp


def triangles(quads: np.ndarray) -> np.ndarray:
    t = np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
    return t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]


def rims(faces: np.ndarray) -> list[list[int]]:
    """The open edges of a mesh as rings of points."""
    uses: dict[tuple[int, int], int] = defaultdict(int)
    for face in faces.tolist():
        ring = [v for i, v in enumerate(face) if v != face[i - 1]]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            uses[(min(a, b), max(a, b))] += 1
    beside = defaultdict(list)
    for (a, b), n in uses.items():
        if n == 1:
            beside[a].append(b)
            beside[b].append(a)
    rings, seen = [], set()
    for start in beside:
        if start in seen:
            continue
        ring = [start]
        seen.add(start)
        while following := [v for v in beside[ring[-1]] if v not in seen]:
            ring.append(following[0])
            seen.add(following[0])
        rings.append(ring)
    return rings


def neighbours(tris: np.ndarray, count: int) -> sp.csr_matrix:
    i, j = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]).T
    a = sp.csr_matrix((np.ones(len(i)), (i, j)), shape=(count, count))
    return ((a + a.T) > 0).astype(float).tocsr()


def averaging(tris: np.ndarray, count: int) -> sp.csr_matrix:
    a = neighbours(tris, count)
    return (sp.diags(1 / np.maximum(np.asarray(a.sum(axis=1)).ravel(), 1)) @ a).tocsr()


def normals(points: np.ndarray, tris: np.ndarray) -> np.ndarray:
    face = np.cross(points[tris[:, 1]] - points[tris[:, 0]], points[tris[:, 2]] - points[tris[:, 0]])
    n = np.zeros_like(points)
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def smooth(low: float, high: float, v: np.ndarray) -> np.ndarray:
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)
