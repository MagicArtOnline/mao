"""Writes a skinned character as one glTF binary: meshes with any number of surfaces and blend shapes on one skeleton.

Written here instead of taken from a modelling program because the game needs bones that rest without rotation.
"""
from __future__ import annotations

import json
import struct
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

FLOAT, U16, U32, U8 = 5126, 5123, 5125, 5121
SHAPES = {1: "SCALAR", 2: "VEC2", 3: "VEC3", 4: "VEC4", 16: "MAT4"}


@dataclass
class Surface:
    material: str
    points: np.ndarray
    normals: np.ndarray
    triangles: np.ndarray
    uv: np.ndarray
    weights: np.ndarray  # points x bones, any number of them; the four strongest are kept
    colour: np.ndarray | None = None  # four numbers from 0 to 1 a point, for the shaders
    uv2: np.ndarray | None = None
    uv3: np.ndarray | None = None  # on the picture of the folds (patches.py)
    shapes: dict[str, tuple[np.ndarray, np.ndarray]] = field(default_factory=dict)  # name: moves of points and of normals


def joined(parts: list[Surface]) -> Surface:
    """Several pieces of one material as one surface."""
    start = np.cumsum([0] + [len(p.points) for p in parts])
    names = list(dict.fromkeys(k for p in parts for k in p.shapes))

    bones = max(p.weights.shape[1] for p in parts)
    for p in parts:  # bones that were added later carry nothing of the earlier pieces
        p.weights = np.pad(p.weights, ((0, 0), (0, bones - p.weights.shape[1])))
        p.uv2 = np.zeros((len(p.points), 2)) if p.uv2 is None else p.uv2

    def all_of(field_: str):
        return None if any(getattr(p, field_) is None for p in parts) else np.concatenate([getattr(p, field_) for p in parts])

    def shape(name: str, k: int) -> np.ndarray:
        return np.concatenate([p.shapes[name][k] if name in p.shapes else np.zeros_like(p.points) for p in parts])
    return Surface(parts[0].material, all_of("points"), all_of("normals"), np.concatenate([p.triangles + s for p, s in zip(parts, start)]), all_of("uv"), all_of("weights"),
                   all_of("colour"), all_of("uv2"), all_of("uv3"), {n: (shape(n, 0), shape(n, 1)) for n in names})


def strongest(weights: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    best = np.argsort(-weights, axis=1, kind="stable")[:, :4]
    w = np.take_along_axis(weights, best, axis=1)
    w = w / w.sum(axis=1, keepdims=True)
    best = np.where(w > 0, best, 0)
    return best, w


class Writer:
    def __init__(self):
        self.blob, self.views, self.accessors = bytearray(), [], []

    def put(self, values: np.ndarray, kind: int, target: int | None = None, span: bool = False, normalized: bool = False) -> int:
        dtype = {FLOAT: "<f4", U16: "<u2", U32: "<u4", U8: "u1"}[kind]
        assert np.isfinite(values).all(), "a number that is none"
        data = np.ascontiguousarray(values, dtype=dtype)
        self.blob += b"\0" * (-len(self.blob) % 4)
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": data.nbytes}
        if target:
            view["target"] = target
        self.views.append(view)
        self.blob += data.tobytes()
        accessor = {"bufferView": len(self.views) - 1, "componentType": kind, "count": len(data), "type": SHAPES[data.shape[1] if data.ndim > 1 else 1]}
        if span:
            accessor |= {"min": data.min(axis=0).tolist(), "max": data.max(axis=0).tolist()}
        if normalized:
            accessor["normalized"] = True
        self.accessors.append(accessor)
        return len(self.accessors) - 1

    def sparse(self, moves: np.ndarray) -> int:
        """Moves of a few points among many."""
        moves = moves.astype("<f4")
        rows = np.flatnonzero(np.abs(moves).max(axis=1) > 1e-6)
        if len(rows) == 0:
            rows = np.array([0])
        index, value = self.put(rows, U16 if len(moves) < 65536 else U32), self.put(moves[rows], FLOAT)
        for a in (value, index):  # sparse data names its views itself
            self.accessors[a]["_view"] = self.accessors[a]["bufferView"]
        entry = {"componentType": FLOAT, "count": len(moves), "type": "VEC3", "min": np.minimum(moves.min(axis=0), 0).tolist(), "max": np.maximum(moves.max(axis=0), 0).tolist(),
                 "sparse": {"count": len(rows), "indices": {"bufferView": self.accessors[index]["_view"], "componentType": self.accessors[index]["componentType"]},
                            "values": {"bufferView": self.accessors[value]["_view"]}}}
        del self.accessors[-2:]
        self.accessors.append(entry)
        return len(self.accessors) - 1


def write(path: Path, bones: list[str], parents: list[int], joints: np.ndarray, meshes: dict[str, list[Surface]], extras: dict) -> None:
    out = Writer()
    nodes = []
    for b, name in enumerate(bones):
        at = joints[b] - (joints[parents[b]] if parents[b] >= 0 else 0)
        nodes.append({"name": name, "translation": [round(float(v), 6) for v in at]})
        kids = [c for c, p in enumerate(parents) if p == b]
        if kids:
            nodes[-1]["children"] = kids
    materials = sorted({s.material for surfaces in meshes.values() for s in surfaces})
    back = np.tile(np.eye(4), (len(bones), 1, 1))
    back[:, 3, :3] = -joints  # columns first, as glTF wants it
    skin = {"joints": list(range(len(bones))), "skeleton": 0, "inverseBindMatrices": out.put(back.reshape(-1, 16), FLOAT)}
    gl_meshes, tops = [], [0]
    for name, surfaces in meshes.items():
        shapes = list(dict.fromkeys(k for s in surfaces for k in s.shapes))
        parts = []
        for s in surfaces:
            index, weight = strongest(s.weights)
            wide = len(bones) > 255
            attributes = {
                "POSITION": out.put(s.points, FLOAT, 34962, span=True), "NORMAL": out.put(s.normals, FLOAT, 34962),
                "TEXCOORD_0": out.put(s.uv, FLOAT, 34962), "JOINTS_0": out.put(index, U16 if wide else U8, 34962), "WEIGHTS_0": out.put(weight, FLOAT, 34962)}
            if s.uv2 is not None:
                attributes["TEXCOORD_1"] = out.put(s.uv2, FLOAT, 34962)
            if s.uv3 is not None:
                attributes["TEXCOORD_2"] = out.put(s.uv3, FLOAT, 34962)
            if s.colour is not None:
                attributes["COLOR_0"] = out.put(np.round(np.clip(s.colour, 0, 1) * 255), U8, 34962, normalized=True)
            part = {"attributes": attributes, "indices": out.put(s.triangles.ravel(), U32, 34963), "material": materials.index(s.material)}
            if shapes:
                still = np.zeros_like(s.points)
                part["targets"] = [{"POSITION": out.sparse(s.shapes.get(k, (still, still))[0]), "NORMAL": out.sparse(s.shapes.get(k, (still, still))[1])} for k in shapes]
            parts.append(part)
        mesh = {"name": name, "primitives": parts}
        if shapes:
            mesh |= {"weights": [0.0] * len(shapes), "extras": {"targetNames": shapes}}
        gl_meshes.append(mesh)
        nodes.append({"name": name, "mesh": len(gl_meshes) - 1, "skin": 0, "extras": extras})
        tops.append(len(nodes) - 1)
    document = {
        "asset": {"version": "2.0", "generator": "art/traveller"}, "scene": 0, "scenes": [{"name": "traveller", "nodes": tops}],
        "nodes": nodes, "meshes": gl_meshes, "skins": [skin], "materials": [{"name": m} for m in materials],
        "accessors": out.accessors, "bufferViews": out.views, "buffers": [{"byteLength": len(out.blob)}]}
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob = bytes(out.blob) + b"\0" * (-len(out.blob) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
