"""The old head from data/body.bin: a coarse mesh that carries the CC0 source's shapes, bones and masks. The new head is bound to it."""
from __future__ import annotations

import gzip
import json
import struct
from pathlib import Path

import numpy as np

HEAD_FROM = 0.50


class Cage:
    def __init__(self, path: Path):
        raw = gzip.decompress(path.read_bytes())
        size = struct.unpack_from("<I", raw)[0]
        header = json.loads(raw[4:4 + size])

        def read(name: str) -> np.ndarray:
            s = header["sections"][name]
            return np.frombuffer(raw, "<" + s["type"], s["count"], 4 + size + s["offset"])

        def quads(name: str) -> np.ndarray:
            t = read(name).reshape(-1, 3).astype(int)
            half = len(t) // 2
            return np.concatenate([t[:half], t[half:, 2:]], axis=1)

        self.header = header
        self.stored = header["counts"]["stored"]
        self.points = read("reference").reshape(-1, 3).astype(float)
        every = quads("skin_triangles")
        self.skin = every
        self.head = every[(self.points[every][:, :, 1] > HEAD_FROM).all(axis=1) & (np.abs(self.points[every][:, :, 0]) < 0.2).all(axis=1)]
        self.lashes = quads("lash_triangles")
        self.paint = read("paint").reshape(-1, 4) / 255.0
        self.region = read("region").reshape(-1, 3) / 255.0
        self.eyes = {"l": read("eye_left").astype(int), "r": read("eye_right").astype(int)}
        self.weights = np.zeros((len(self.points), len(header["bones"])))
        bones, amounts = read("bones").reshape(-1, 4).astype(int), read("bone_weights").reshape(-1, 4) / 65535.0
        for k in range(4):
            np.add.at(self.weights, (np.arange(len(self.points)), bones[:, k]), amounts[:, k])
        self._delta = (read("shape_start"), read("shape_scale"), read("shape_index"), read("shape_low"), read("shape_high"))

    def shape(self, name: str) -> np.ndarray:
        """One source shape as moves of the stored points."""
        starts, scales, index, low, high = self._delta
        s = self.header["shapes"].index(name)
        first, rows = starts[s], starts[s + 1] - starts[s]
        flat = high[3 * first:3 * (first + rows)].astype(int) * 256 + low[3 * first:3 * (first + rows)]
        out = np.zeros((self.stored, 3))
        out[np.cumsum(index[first:first + rows].astype(int))] = flat.reshape(3, rows).T * scales[s]
        return out
