"""Shade that is painted on, worked out once from the shapes: dark where layers lie on each other, and under the fringe."""
from __future__ import annotations

import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh

from glb import Surface

NEAR = 0.10  # metres: what is farther away darkens nothing
RAYS = 72


def scene(surfaces: list[Surface]) -> rtcore_scene.EmbreeScene:
    out = rtcore_scene.EmbreeScene()
    TriangleMesh(out, np.concatenate([s.points[s.triangles] for s in surfaces]).astype(np.float32))
    return out


def ball(count: int) -> np.ndarray:
    k = np.arange(count) + 0.5
    y, a = 1 - 2 * k / count, np.pi * (1 + 5 ** 0.5) * k
    r = np.sqrt(1 - y * y)
    return np.stack([r * np.cos(a), y, r * np.sin(a)], axis=1)


def openness(s: Surface, around: rtcore_scene.EmbreeScene) -> np.ndarray:
    """0 closed in .. 1 open, for every point: how much of its half of the sky is free nearby."""
    free, total = np.zeros(len(s.points)), np.zeros(len(s.points))
    for way in ball(RAYS):
        turned = s.normals @ way
        ask = np.flatnonzero(turned > 0.1)
        start = (s.points[ask] + s.normals[ask] * 0.0022).astype(np.float32)
        far = around.run(start, np.tile(way, (len(ask), 1)).astype(np.float32), query="DISTANCE")
        free[ask] += turned[ask] * np.clip(far / NEAR, 0, 1)
        total[ask] += turned[ask]
    return free / np.maximum(total, 1e-6)


def evened(s: Surface, values: np.ndarray, rounds: int) -> np.ndarray:
    a = np.concatenate([s.triangles[:, [0, 1]], s.triangles[:, [1, 2]], s.triangles[:, [2, 0]]])
    a = np.concatenate([a, a[:, ::-1]])
    count = np.bincount(a[:, 0], minlength=len(values)) + 1
    for _ in range(rounds):
        values = (np.bincount(a[:, 0], values[a[:, 1]], len(values)) + values) / count
    return values


def deepen(s: Surface, strength: np.ndarray) -> None:
    """Draws the valleys of the folds: dark where the cloth bends inwards."""
    middle = np.stack([evened(s, s.points[:, k], 2) for k in range(3)], axis=1)
    bent = ((middle - s.points) * s.normals).sum(axis=1)  # metres a point lies below what is round it
    s.colour[:, 3] *= 1 - strength * np.clip((evened(s, bent, 1) - 0.0004) / 0.0035, 0, 1)


def paint(s: Surface, around: rtcore_scene.EmbreeScene, strength: float) -> None:
    """Into the colour's fourth number; what was drawn there by hand stays."""
    value = evened(s, openness(s, around), 2)
    s.colour[:, 3] *= 1 - strength * (1 - np.clip((value - 0.10) / 0.72, 0, 1))


def under_fringe(face: Surface, hair: rtcore_scene.EmbreeScene, strength: float) -> None:
    way = np.array([0.10, 0.62, 0.78]) / np.linalg.norm([0.10, 0.62, 0.78])
    far = hair.run((face.points + face.normals * 0.001).astype(np.float32), np.tile(way, (len(face.points), 1)).astype(np.float32), query="DISTANCE")
    hidden = evened(face, ((far < 0.06) & (face.points[:, 2] > 0.05)).astype(float), 1)
    face.colour[:, 3] *= 1 - strength * hidden
