"""The average head for the hair scripts, read from data/body.bin (format mao.lab.body/1). Lengths are metres, y is up, z is forward."""
from __future__ import annotations

import gzip
import json
import struct
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

BODY = Path(__file__).resolve().parents[3] / "game" / "body" / "data" / "body.bin"
SKULL = np.array([0, 0.752, 0.045])  # as FaceMap.Skull


def smooth(low, high, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def scalp(p: np.ndarray) -> np.ndarray:
    """The hairline of FaceMap.Scalp (model/FaceMap.cs): above 0 is scalp, growing inwards, in metres."""
    x, y, z = np.abs(p[..., 0]), p[..., 1], p[..., 2]
    ways = [  # front angle from the middle of the forehead round to the nape, and the height of the line there
        (0.0, 0.7975), (0.30, 0.7985), (0.55, 0.7960), (0.75, 0.7880), (0.90, 0.7760), (1.00, 0.7600), (1.06, 0.7380), (1.12, 0.7120),
        (1.24, 0.7080), (1.30, 0.7380), (1.40, 0.7460), (1.75, 0.7460), (1.90, 0.7280), (2.05, 0.7080), (2.30, 0.6940), (2.80, 0.6860), (3.15, 0.6880)]
    turn = np.arctan2(x, z - SKULL[2])
    return y - np.interp(turn, [w[0] for w in ways], [w[1] for w in ways])


def beard(p: np.ndarray) -> np.ndarray:
    """1 where a beard grows, as FaceMap.Beard."""
    x, y, z = np.abs(p[..., 0]), p[..., 1], p[..., 2]
    cheek = 0.654 + 1.15 * np.maximum(0, x - 0.026)
    jaw = (1 - smooth(-0.005, 0.005, y - cheek)) * smooth(0.606, 0.622, y - 0.22 * np.maximum(0, 0.105 - z)) * smooth(0.044, 0.060, z)
    upper = (1 - smooth(0.024, 0.034, x)) * (1 - smooth(0.6825, 0.6865, y + 0.36 * x)) * smooth(0.646, 0.656, y) * smooth(0.12, 0.13, z)
    lips = smooth(0.92, 1.12, np.sqrt((x / 0.0265) ** 2 + ((y - 0.6602) / 0.0125) ** 2))
    return np.maximum(jaw, upper) * lips


class Head:
    """Skin of head, neck and shoulders with quick questions about nearness."""

    def __init__(self, path: Path = BODY):
        raw = gzip.decompress(path.read_bytes())
        size = struct.unpack_from("<I", raw)[0]
        header = json.loads(raw[4:4 + size])

        def read(name: str) -> np.ndarray:
            s = header["sections"][name]
            return np.frombuffer(raw, "<" + s["type"], s["count"], 4 + size + s["offset"])

        self.points = read("reference").reshape(-1, 3).astype(float)
        self.triangles = read("skin_triangles").reshape(-1, 3).astype(int)
        self.ears = read("paint").reshape(-1, 4)[:, 2] / 255.0
        wear = read("underwear_triangles").reshape(-1, 3).astype(int)
        near = self.points[:, 1] > 0.30
        body = np.concatenate([self.triangles, wear])
        self.body = body[near[body].all(axis=1)]
        self.tree = BVHTree.FromPolygons([Vector(p) for p in self.points], [tuple(t) for t in self.body.tolist()])
        c = self.points[self.triangles]
        face = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
        normal = np.zeros_like(self.points)
        for k in range(3):
            np.add.at(normal, self.triangles[:, k], face)
        self.normals = unit(normal)
        # smooth normals without ears, so hair above and behind an ear does not follow its folds
        head = self.triangles[(self.points[self.triangles][:, :, 1] > 0.58).all(axis=1) & (self.ears[self.triangles].max(axis=1) < 0.25)]
        self.scalp_triangles = head[(scalp(self.points[head]) > -0.004).any(axis=1) & (np.abs(self.points[head][:, :, 0]) < 0.11).all(axis=1)]
        self.beard_triangles = head[(self.points[head][:, :, 2] > 0.02).all(axis=1) & (self.points[head][:, :, 1] < 0.73).all(axis=1)]
        self.beard_triangles = self.beard_triangles[[self._outside(t) for t in self.beard_triangles]]
        self.face_triangles = head[(self.points[head][:, :, 2] > 0.05).all(axis=1)]

    def _outside(self, triangle: np.ndarray) -> bool:
        """False for the inside of the mouth: from there a look outwards meets the cheek."""
        p = self.points[triangle].mean(axis=0) + unit(self.normals[triangle].mean(axis=0)) * 0.0005
        return self.tree.ray_cast(p.tolist(), unit(np.array([p[0], 0.0, p[2] - 0.03])).tolist(), 0.03)[0] is None

    def near(self, p: np.ndarray) -> tuple[np.ndarray, np.ndarray, float]:
        """Closest point of the skin, its outward normal, and the signed distance of p."""
        at, normal, _, distance = self.tree.find_nearest(Vector(p))
        n = np.array(normal)
        d = p - np.array(at)
        return np.array(at), n, float(distance if d @ n >= 0 else -distance)

    def spread(self, triangles: np.ndarray, count: int, seed: int, keep, even: float = 0.6) -> tuple[np.ndarray, np.ndarray]:
        """About `count` points evenly over a surface, where keep(points) allows it. Returns points and normals."""
        rng = np.random.default_rng(seed)
        c = self.points[triangles]
        area = np.linalg.norm(np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]), axis=1) / 2
        n = count * 14
        t = rng.choice(len(triangles), n, p=area / area.sum())
        u, v = rng.random(n), rng.random(n)
        flip = u + v > 1
        u[flip], v[flip] = 1 - u[flip], 1 - v[flip]
        w = np.stack([1 - u - v, u, v], axis=1)[:, :, None]
        p, normals = (c[t] * w).sum(axis=1), unit((self.normals[triangles[t]] * w).sum(axis=1))
        good = keep(p)
        p, normals = p[good], normals[good]
        if not len(p):
            return p, normals
        apart = even * np.sqrt(area.sum() * good.mean() / count)
        cells: dict[tuple, list[int]] = {}
        chosen: list[int] = []
        for i, q in enumerate(p):
            key = tuple((q // apart).astype(int))
            around = [j for dx in (-1, 0, 1) for dy in (-1, 0, 1) for dz in (-1, 0, 1) for j in cells.get((key[0] + dx, key[1] + dy, key[2] + dz), ())]
            if around and (np.linalg.norm(p[around] - q, axis=1) < apart).any():
                continue
            cells.setdefault(key, []).append(i)
            chosen.append(i)
            if len(chosen) == count:
                break
        return p[chosen], normals[chosen]
