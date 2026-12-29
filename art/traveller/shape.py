"""Small arithmetic on meshes that all parts share."""
from __future__ import annotations

import numpy as np


def triangles(quads: np.ndarray) -> np.ndarray:
    return np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])


def normals(points: np.ndarray, tris: np.ndarray) -> np.ndarray:
    c = points[tris]
    face = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    out = np.zeros_like(points)
    for k in range(3):
        np.add.at(out, tris[:, k], face)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def smooth(low, high, at):
    """0 before low, 1 after high, soft between; also with low above high."""
    t = np.clip((np.asarray(at, float) - low) / (np.asarray(high, float) - low), 0, 1)
    return t * t * (3 - 2 * t)


def compact(tris: np.ndarray, *rows: np.ndarray) -> tuple[np.ndarray, ...]:
    """Only the points that triangles use."""
    used, index = np.unique(tris, return_inverse=True)
    return (index.reshape(-1, 3), *(r[used] for r in rows))

