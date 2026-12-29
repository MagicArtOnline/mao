"""The average head unrolled round the axis of the skull: which piece of skin lies under every pixel of the head pictures.

The pictures are placed by `home`, the point's place on the old average head, because the shader knows that place on every person.
Shape (normals, curvature, shade) comes from the new head, home + offset. Lengths are metres, y is up, z is forward."""
from __future__ import annotations

import gzip
import json
import struct
from dataclasses import dataclass
from pathlib import Path

import numpy as np

DATA = Path(__file__).resolve().parents[3] / "game" / "body" / "data"
WIDE, HIGH = 2048, 1024
AXIS = 0.045  # z of the axis; it, LOW and TOP are also in shaders/skin.gdshader
LOW, TOP = 0.575, 0.855


def smooth(low, high, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


class Baked:
    def __init__(self, name: str):
        self.raw = gzip.decompress((DATA / name).read_bytes())
        size = struct.unpack_from("<I", self.raw)[0]
        self.header, self.start = json.loads(self.raw[4:4 + size]), 4 + size

    def read(self, name: str) -> np.ndarray:
        s = self.header["sections"][name]
        return np.frombuffer(self.raw, "<" + s["type"], s["count"], self.start + s["offset"])


@dataclass
class Unrolled:
    home: np.ndarray  # per pixel: place on the old average head
    rest: np.ndarray  # place on the new one
    normal: np.ndarray
    lips: np.ndarray
    lid_edge: np.ndarray
    ears: np.ndarray
    sky: np.ndarray
    curve: np.ndarray  # 1 / radius in 1/m, above 0 where the skin bulges
    here: np.ndarray  # False where no skin is


def curvature(p: np.ndarray, n: np.ndarray, triangles: np.ndarray) -> np.ndarray:
    """Mean curvature per point: how fast the normal turns along the edges, then evened out a little."""
    edges = np.concatenate([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    d = p[edges[:, 1]] - p[edges[:, 0]]
    k = ((n[edges[:, 1]] - n[edges[:, 0]]) * d).sum(1) / np.maximum((d * d).sum(1), 1e-9)
    count = np.maximum(np.bincount(edges[:, 0], minlength=len(p)), 1)
    value = np.bincount(edges[:, 0], np.clip(k, -400, 400), len(p)) / count
    for _ in range(3):
        value = 0.5 * value + 0.5 * np.bincount(edges[:, 0], value[edges[:, 1]], len(p)) / count
    return value


def unroll() -> Unrolled:
    face, body = Baked("face.bin"), Baked("body.bin")
    first, skin = face.header["first"], face.header["counts"]["skin"]
    home = face.read("home").reshape(-1, 3).astype(float)
    rest = home + face.read("offset").reshape(-1, 3)
    paint = face.read("paint").reshape(-1, 4) / 255.0
    triangles = face.read("triangles_full").reshape(-1, 3).astype(int) - first
    triangles = triangles[((triangles >= 0) & (triangles < skin)).all(axis=1)]
    n = np.zeros_like(rest)
    c = rest[triangles]
    flat = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    for k in range(3):
        np.add.at(n, triangles[:, k], flat)
    n = unit(n)
    # below the seam lies the body's own skin; it is added so that the picture runs on down the neck
    old = body.read("reference").reshape(-1, 3).astype(float)
    below = face.read("body_triangles").reshape(-1, 3).astype(int)
    below = below[(below < len(old)).all(axis=1)]
    below = below[(old[below][:, :, 1] > LOW - 0.03).all(axis=1) & (np.abs(old[below][:, :, 0]) < 0.12).all(axis=1)]
    old_n = np.zeros_like(old)
    c = old[below]
    flat = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    for k in range(3):
        np.add.at(old_n, below[:, k], flat)
    old_paint = np.zeros((len(old), 4))
    stored = body.read("paint").reshape(-1, 4) / 255.0
    old_paint[:len(stored)] = stored
    old_paint[len(stored):, 3] = 1
    values = np.concatenate([
        np.concatenate([home, rest, n, paint, curvature(rest, n, triangles)[:, None]], axis=1),
        np.concatenate([old, old, unit(old_n), old_paint, np.full((len(old), 1), 15.0)], axis=1)])
    all_triangles = np.concatenate([triangles, below + len(home)])
    depth = np.full((HIGH, WIDE), -1.0)
    picture = np.zeros((HIGH, WIDE, values.shape[1]))
    place = values[:, :3]
    turn, far = np.arctan2(place[:, 0], place[:, 2] - AXIS), np.hypot(place[:, 0], place[:, 2] - AXIS)
    u, v = (turn / (2 * np.pi) + 0.5) * WIDE - 0.5, (TOP - place[:, 1]) / (TOP - LOW) * HIGH - 0.5
    for t in all_triangles:
        tu, tv = u[t].copy(), v[t]
        if tu.max() - tu.min() > WIDE / 2:
            tu[tu < WIDE / 2] += WIDE
        x0, x1, y0, y1 = int(np.ceil(tu.min())), int(np.floor(tu.max())), max(0, int(np.ceil(tv.min()))), min(HIGH - 1, int(np.floor(tv.max())))
        area = (tu[1] - tu[0]) * (tv[2] - tv[0]) - (tu[2] - tu[0]) * (tv[1] - tv[0])
        if x1 < x0 or y1 < y0 or abs(area) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        a = ((tu[1] - x) * (tv[2] - y) - (tu[2] - x) * (tv[1] - y)) / area
        b = ((tu[2] - x) * (tv[0] - y) - (tu[0] - x) * (tv[2] - y)) / area
        inside = (a >= -1e-6) & (b >= -1e-6) & (a + b <= 1 + 1e-6)
        if not inside.any():
            continue
        x, y, w = x[inside] % WIDE, y[inside], np.stack([a[inside], b[inside], 1 - a[inside] - b[inside]], axis=1)
        d = w @ far[t]
        nearer = d > depth[y, x]
        depth[y[nearer], x[nearer]] = d[nearer]
        picture[y[nearer], x[nearer]] = w[nearer] @ values[t]
    here = depth > 0
    return Unrolled(picture[..., :3], picture[..., 3:6], unit(picture[..., 6:9]), picture[..., 9], picture[..., 10], picture[..., 11], picture[..., 12], picture[..., 13], here)
