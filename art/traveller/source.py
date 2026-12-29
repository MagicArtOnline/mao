"""Reads the MakeHuman base body: mesh, adult shape targets, joints and skin weights. Only data files are read, all CC0 (SOURCES.md)."""
from __future__ import annotations

import gzip
import json
import subprocess
from pathlib import Path

import numpy as np

COMMIT = "30c159e4632ce72a6c0c6ec9650987cf432608cc"
METRES = 0.1  # the source counts in decimetres
BODY_POINTS = 13380  # what follows are helpers
FORBIDDEN = ("child", "baby", "genital", "penis", "pelvis", "bulge", "pregnant", "breast")


class Source:
    def __init__(self, root: Path):
        commit = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        assert commit == COMMIT, f"the source is at {commit}, expected {COMMIT}"
        self.data = root / "src" / "mpfb" / "data"
        points, self.quads = [], {}
        group = ""
        for line in self._text("3dobjs/base.obj").splitlines():
            word, *rest = line.split() or [""]
            if word == "v":
                points.append([float(x) for x in rest[:3]])
            elif word == "g":
                group = rest[0]
            elif word == "f" and len(rest) == 4:
                self.quads.setdefault(group, []).append([int(c.split("/")[0]) - 1 for c in rest])
        self.points = np.array(points)
        self.quads = {k: np.array(v) for k, v in self.quads.items()}
        self.rig = json.loads(self._text("rigs/standard/rig.game_engine.json"))
        self.cubes = json.loads(self._text("mesh_metadata/basemesh_vertex_groups.json"))
        self.bones: list[str] = []
        self._visit("Root")
        self.parents = [self.bones.index(self.rig[b]["parent"]) if self.rig[b]["parent"] else -1 for b in self.bones]
        self.weights = np.zeros((len(self.points), len(self.bones)))
        for bone, rows in json.loads(self._text("rigs/standard/weights.game_engine.json"))["weights"].items():
            for i, w in rows:
                self.weights[i, self.bones.index(bone)] = w
        self.weights /= np.maximum(self.weights.sum(axis=1, keepdims=True), 1e-9)

    def _text(self, name: str) -> str:
        raw = (self.data / name).read_bytes()
        return (gzip.decompress(raw) if name.endswith(".gz") else raw).decode("utf-8")

    def _visit(self, name: str) -> None:
        self.bones.append(name)
        for child in sorted(b for b in self.rig if self.rig[b]["parent"] == name):
            self._visit(child)

    def target(self, name: str) -> np.ndarray:
        assert not any(word in name for word in FORBIDDEN), "adult shapes only, and nothing private"
        moves = np.zeros_like(self.points)
        for line in self._text(f"targets/{name}.target.gz").splitlines():
            p = line.split()
            if len(p) == 4 and not p[0].startswith("#"):
                moves[int(p[0])] = [float(x) for x in p[1:]]
        return moves

    def cube(self, name: str) -> np.ndarray:
        return np.concatenate([np.arange(a, b + 1) for a, b in self.cubes[name]])

    def joints(self, points: np.ndarray) -> np.ndarray:
        return np.array([points[self.cube(self.rig[b]["head"]["cube_name"])].mean(axis=0) for b in self.bones])
