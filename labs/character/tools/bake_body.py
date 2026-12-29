#!/usr/bin/env python3
"""Bake the CC0 MakeHuman/MPFB body data into data/body.bin (format mao.lab.body/2). Run only when the source changes:

    git clone https://github.com/makehumancommunity/mpfb2 <dir> && git -C <dir> checkout <SOURCE_COMMIT>
    uv run --with numpy,scipy,pillow,trimesh,embreex tools/bake_body.py <dir>

It reads DATA files only (mesh, targets, rig, weights, masks: all CC0 by the source's LICENSE.md, part C) and shares no
code with that project. What it does:

* keeps one topology and drops what a game character does not need (joint cubes, teeth, genitals, hair helper);
* cuts the skin away under the underwear and puts a cloth surface there, so no undressed body exists in the output:
  the asserts at "nothing private left" stop the bake if a single such vertex survives;
* uses the ADULT targets only. No child or baby target is ever read;
* writes points, sparse shape deltas, a linear operator for the finer cloth surface, skin weights and painting masks.
"""
from __future__ import annotations

import gzip
import hashlib
import json
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np
import scipy.sparse as sp
from PIL import Image

SOURCE_COMMIT = "30c159e4632ce72a6c0c6ec9650987cf432608cc"
OUT = Path(__file__).resolve().parent.parent / "data" / "body.bin"
SCALE = 0.1  # the source uses decimetres
BODY_END, SOURCE_POINTS = 13380, 19158
STEP = 5e-6  # metres; shape deltas are whole steps, or coarser ones when a shape moves further than 16 bits of them
FORBIDDEN = ("child", "baby", "genital", "penis", "pelvis", "bulge", "pregnant")

# --- the shapes a character can use: name -> source targets that are summed -----------------------------------------


def both(path: str) -> list[str]:
    """A left target and its right twin."""
    folder, name = path.split("/")
    return [f"{folder}/l-{name}", f"{folder}/r-{name}"]


def shape_list() -> dict[str, list[str]]:
    """A part is a source target, "path@l" or "path@r" for one side of it, or "path>z" for a push along z where it moves."""
    shapes: dict[str, list[str]] = {}
    for sex in ("female", "male"):
        for age in ("young", "old"):
            for muscle in ("min", "average", "max"):
                for weight in ("min", "average", "max"):
                    shapes[f"build.{sex}.{age}.{muscle}.{weight}"] = [
                        f"macrodetails/universal-{sex}-{age}-{muscle}muscle-{weight}weight"]
            for face, source in (("a", "african"), ("b", "asian"), ("c", "caucasian")):
                shapes[f"face.{sex}.{age}.{face}"] = [f"macrodetails/{source}-{sex}-{age}"]
            for way in ("min", "max"):
                shapes[f"height.{sex}.{age}.{way}"] = [
                    f"macrodetails/height/{sex}-{age}-averagemuscle-averageweight-{way}height"]
        for name in ("uncommon", "ideal"):
            shapes[f"frame.{sex}.{name}"] = [
                f"macrodetails/proportions/{sex}-young-averagemuscle-averageweight-{name}proportions"]
    for way in ("min", "max"):
        shapes[f"bust.{way}"] = [f"breast/female-young-averagemuscle-averageweight-{way}cup-averagefirmness"]

    def pair(name: str, less: list[str], more: list[str]) -> None:
        shapes[f"{name}-"], shapes[f"{name}+"] = less, more

    def scaled(name: str, path: str, two: bool = False, less: str = "decr", more: str = "incr") -> None:
        make = both if two else (lambda p: [p])
        pair(name, make(f"{path}-{less}"), make(f"{path}-{more}"))

    scaled("shoulders", "torso/measure-shoulder-dist")
    scaled("vshape", "torso/torso-vshape")
    scaled("hips", "hip/hip-scale-horiz")
    scaled("waist", "torso/measure-waist-circ")
    scaled("seat", "buttocks/buttocks-volume")
    scaled("belly", "stomach/stomach-tone", less="incr", more="decr")
    # muscle and fat of single parts, so that the two can be set without each other
    for part, path in {"upperarm": "arms/{}-upperarm", "forearm": "arms/{}-lowerarm", "thigh": "legs/{}-upperleg",
                       "calf": "legs/{}-lowerleg"}.items():
        for kind in ("muscle", "fat"):
            pair(f"{kind}.{part}", [path.format(side) + f"-{kind}-decr" for side in "lr"],
                 [path.format(side) + f"-{kind}-incr" for side in "lr"])
    pair("muscle.shoulder", [f"arms/{side}-upperarm-shoulder-muscle-decr" for side in "lr"],
         [f"arms/{side}-upperarm-shoulder-muscle-incr" for side in "lr"])
    scaled("muscle.chest", "torso/torso-muscle-pectoral")
    scaled("muscle.back", "torso/torso-muscle-dorsi")
    # lengths, girths and single places of the body
    for name, path in {
        "neck": "neck/neck-scale-horiz", "neck_length": "neck/neck-scale-vert", "neck_depth": "neck/neck-scale-depth",
        "neck_back": "neck/neck-back-scale-depth", "neck_double": "neck/neck-double",
        "torso_length": "torso/torso-scale-vert", "torso_depth": "torso/torso-scale-depth",
        "underbust": "torso/measure-underbust-circ", "hip_depth": "hip/hip-scale-depth", "hip_height": "hip/hip-scale-vert",
        "upperarm_length": "arms/measure-upperarm-length", "forearm_length": "arms/measure-lowerarm-length",
        "wrist": "hands/measure-wrist-circ", "thigh_length": "legs/upperlegs-height", "shin_length": "legs/lowerlegs-height",
        "thigh_girth": "legs/measure-thigh-circ", "knee": "legs/measure-knee-circ", "calf_girth": "legs/measure-calf-circ",
        "ankle": "feet/measure-ankle-circ",
    }.items():
        scaled(name, path)
    scaled("waist_height", "hip/hip-waist", less="down", more="up")
    scaled("navel", "stomach/stomach-navel", less="down", more="up")
    scaled("head_carry", "head/head-trans", less="backward", more="forward")
    for name, path in {"hands": "hands/hand-scale", "finger_length": "hands/hand-fingers-length",
                       "finger_girth": "hands/hand-fingers-diameter", "feet": "feet/foot-scale",
                       "foot_length": "feet/foot-scale-depth", "foot_width": "feet/foot-scale-horiz",
                       "foot_height": "feet/foot-scale-vert", "leg_line": "legs/leg-valgus"}.items():
        scaled(name, path, True)
    # the face, both sides together
    for name, path in {
        "head_width": "head/head-scale-horiz", "head_length": "head/head-scale-vert", "head_depth": "head/head-scale-depth",
        "head_back": "head/head-back-scale-depth", "head_fat": "head/head-fat", "forehead": "forehead/forehead-scale-vert",
        "forehead_round": "forehead/forehead-nubian", "temples": "forehead/forehead-temple",
        "nose_width": "nose/nose-scale-horiz", "nose_length": "nose/nose-scale-vert", "nose_depth": "nose/nose-scale-depth",
        "nose_bridge": "nose/nose-hump", "nose_root": "nose/nose-greek", "nose_volume": "nose/nose-volume",
        "nose_width_top": "nose/nose-width1", "nose_width_middle": "nose/nose-width2", "nose_width_low": "nose/nose-width3",
        "nose_tip_width": "nose/nose-point-width", "nostrils": "nose/nose-flaring", "nostril_width": "nose/nose-nostrils-width",
        "septum": "nose/nose-septumangle", "mouth_width": "mouth/mouth-scale-horiz", "mouth_size": "mouth/mouth-scale-vert",
        "cupid": "mouth/mouth-cupidsbow", "cupid_width": "mouth/mouth-cupidsbow-width",
        "philtrum": "mouth/mouth-philtrum-volume", "upper_lip_width": "mouth/mouth-upperlip-width",
        "lower_lip_width": "mouth/mouth-lowerlip-width", "jaw_width": "chin/chin-width", "jaw_bone": "chin/chin-bones",
        "jaw_drop": "chin/chin-jaw-drop", "jaw_forward": "chin/chin-prognathism", "chin_length": "chin/chin-height",
        "chin_forward": "chin/chin-prominent", "cleft": "chin/chin-cleft",
    }.items():
        scaled(name, path)
    for name, path in {"nose_height": "nose/nose-trans", "nose_tip": "nose/nose-point", "nose_base": "nose/nose-base",
                       "nostril_angle": "nose/nose-nostrils-angle", "mouth_height": "mouth/mouth-trans",
                       "mouth_corner": "mouth/mouth-angles"}.items():
        scaled(name, path, less="down", more="up")
    for name, path in {"nose_forward": "nose/nose-trans", "mouth_depth": "mouth/mouth-trans",
                       "forehead_depth": "forehead/forehead-trans", "brow_ridge": "eyebrows/eyebrows-trans"}.items():
        scaled(name, path, less="backward", more="forward")
    scaled("nose_curve", "nose/nose-curve", less="concave", more="convex")
    scaled("dimples", "mouth/mouth-dimples", less="out", more="in")
    scaled("mouth_folds", "mouth/mouth-laugh-lines", less="out", more="in")
    pair("upper_lip", ["mouth/mouth-upperlip-volume-decr", "mouth/mouth-upperlip-height-decr"],
         ["mouth/mouth-upperlip-volume-incr", "mouth/mouth-upperlip-height-incr"])
    pair("lower_lip", ["mouth/mouth-lowerlip-volume-decr", "mouth/mouth-lowerlip-height-decr"],
         ["mouth/mouth-lowerlip-volume-incr", "mouth/mouth-lowerlip-height-incr"])
    pair("head_square", ["head/head-oval"], ["head/head-square"])
    pair("head_diamond", ["head/head-round"], ["head/head-diamond"])
    pair("head_heart", ["head/head-triangular"], ["head/head-invertedtriangular"])
    # what sits on both sides of the face: one shape a side, so the two may differ
    sided = {
        "eye_size": ("eyes/{}-eye-scale", "decr", "incr"), "eye_open": ("eyes/{}-eye-height2", "decr", "incr"),
        "eye_open_inner": ("eyes/{}-eye-height1", "decr", "incr"), "eye_open_outer": ("eyes/{}-eye-height3", "decr", "incr"),
        "eye_tilt": ("eyes/{}-eye-corner2", "down", "up"), "eye_corner": ("eyes/{}-eye-corner1", "down", "up"),
        "eye_spacing": ("eyes/{}-eye-trans", "in", "out"), "eye_height": ("eyes/{}-eye-trans", "down", "up"),
        "eye_long_inner": ("eyes/{}-eye-push1", "in", "out"), "eye_long_outer": ("eyes/{}-eye-push2", "in", "out"),
        "eye_fold": ("eyes/{}-eye-epicanthus", "out", "in"), "eye_lid": ("eyes/{}-eye-eyefold", "up", "down"),
        "eye_lid_full": ("eyes/{}-eye-eyefold", "concave", "convex"),
        "eye_lid_angle": ("eyes/{}-eye-eyefold-angle", "down", "up"),
        "eye_bag": ("eyes/{}-eye-bag", "decr", "incr"), "eye_bag_height": ("eyes/{}-eye-bag-height", "decr", "incr"),
        "cheekbones": ("cheek/{}-cheek-bones", "decr", "incr"), "cheek_height": ("cheek/{}-cheek-trans", "down", "up"),
        "cheeks": ("cheek/{}-cheek-volume", "decr", "incr"), "cheek_inner": ("cheek/{}-cheek-inner", "decr", "incr"),
        "ear_size": ("ears/{}-ear-scale", "decr", "incr"), "ear_long": ("ears/{}-ear-scale-vert", "decr", "incr"),
        "ear_wide": ("ears/{}-ear-scale-depth", "decr", "incr"), "ear_out": ("ears/{}-ear-wing", "decr", "incr"),
        "ear_flap": ("ears/{}-ear-flap", "decr", "incr"), "ear_lobe": ("ears/{}-ear-lobe", "decr", "incr"),
        "ear_turn": ("ears/{}-ear-rot", "backward", "forward"), "ear_height": ("ears/{}-ear-trans", "down", "up"),
        "ear_place": ("ears/{}-ear-trans", "backward", "forward"),
        "ear_point": ("ears/{}-ear-shape", "round", "pointed"), "ear_corner": ("ears/{}-ear-shape", "square", "triangle"),
    }
    for side in "lr":
        for name, (path, less, more) in sided.items():
            pair(f"{name}.{side}", [f"{path.format(side)}-{less}"], [f"{path.format(side)}-{more}"])
        # the source has no shape for the depth of an eye: the area its up-shape moves is pushed along z instead
        pair(f"eye_depth.{side}", [f"eyes/{side}-eye-trans-up>-0.03"], [f"eyes/{side}-eye-trans-up>0.03"])
        pair(f"brow_height.{side}", [f"eyebrows/eyebrows-trans-down@{side}"], [f"eyebrows/eyebrows-trans-up@{side}"])
        pair(f"brow_angle.{side}", [f"eyebrows/eyebrows-angle-down@{side}"], [f"eyebrows/eyebrows-angle-up@{side}"])
    # small left/right differences that every real face has; -l and -r are the two directions
    for name, parts in {"skew_brow": ["brown-1"], "skew_eye": ["eye-1", "eye-4"], "skew_nose": ["nose-1", "nose-3"],
                        "skew_mouth": ["mouth-1", "mouth-2"], "skew_jaw": ["jaw-1", "jaw-2"],
                        "skew_cheek": ["cheek-1"], "skew_ear": ["ear-1", "ear-4"]}.items():
        pair(name, [f"asym/asym-{p}-l" for p in parts], [f"asym/asym-{p}-r" for p in parts])
    return shapes


# --- reading the source ----------------------------------------------------------------------------------------------


class Source:
    def __init__(self, root: Path):
        self.data = root / "src" / "mpfb" / "data"
        self.read: list[Path] = []
        points, uvs, self.faces, self.face_uvs, self.groups = [], [], [], [], []
        group = ""
        for line in self.open("3dobjs/base.obj").splitlines():
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                points.append([float(x) for x in p[1:4]])
            elif p[0] == "vt":
                uvs.append([float(x) for x in p[1:3]])
            elif p[0] == "g":
                group = p[1]
            elif p[0] == "f":
                corners = [c.split("/") for c in p[1:]]
                self.faces.append([int(c[0]) - 1 for c in corners])
                self.face_uvs.append([int(c[1]) - 1 for c in corners])
                self.groups.append(group)
        self.points, self.uvs = np.array(points), np.array(uvs)
        assert len(self.points) == SOURCE_POINTS

    def open(self, name: str) -> str:
        path = self.data / name
        self.read.append(path)
        raw = path.read_bytes()
        return (gzip.decompress(raw) if name.endswith(".gz") else raw).decode("utf-8")

    def json(self, name: str):
        return json.loads(self.open(name))

    def target(self, name: str) -> np.ndarray:
        assert not any(word in name for word in FORBIDDEN), "adult shapes only, and nothing private"
        if ">" in name:
            path, reach = name.split(">")
            moved = np.linalg.norm(self.target(path), axis=1)
            return (moved / moved.max())[:, None] * np.array([0, 0, float(reach)])
        if "@" in name:
            path, side = name.split("@")
            x = self.points[:, 0] * (1 if side == "l" else -1) / 0.04
            t = np.clip(0.5 + 0.5 * x, 0, 1)
            return self.target(path) * (t * t * (3 - 2 * t))[:, None]
        delta = np.zeros((SOURCE_POINTS, 3))
        for line in self.open(f"targets/{name}.target.gz").splitlines():
            p = line.split()
            if len(p) == 4 and not p[0].startswith("#"):
                delta[int(p[0])] = [float(x) for x in p[1:]]
        return delta

    def mask(self, name: str, point_uv: np.ndarray) -> np.ndarray:
        path = self.data / "textures" / f"mpfb_{name}.jpg"
        self.read.append(path)
        image = np.asarray(Image.open(path).convert("L"), dtype=float) / 255
        h, w = image.shape
        x = np.clip((point_uv[:, 0] * w).astype(int), 0, w - 1)
        y = np.clip(((1 - point_uv[:, 1]) * h).astype(int), 0, h - 1)
        return image[y, x]

    def quads(self, group: str) -> np.ndarray:
        return np.array([f for f, g in zip(self.faces, self.groups) if g == group and len(f) == 4])


# --- surfaces as linear operators: a finer point is a fixed mix of source points, so every shape carries over ---------


def catmull_clark(quads: np.ndarray, count: int) -> tuple[sp.csr_matrix, np.ndarray]:
    """One Catmull-Clark step over an open quad mesh. Returns (operator from `count` points, new quads)."""
    used = np.unique(quads)
    face_op = sp.csr_matrix((np.full(quads.size, 0.25), (np.repeat(np.arange(len(quads)), 4), quads.ravel())),
                            shape=(len(quads), count))
    edges: dict[tuple[int, int], list[int]] = {}
    for f, q in enumerate(quads):
        for a, b in zip(q, np.roll(q, -1)):
            edges.setdefault((min(a, b), max(a, b)), []).append(f)
    keys = list(edges)
    edge_index = {k: i for i, k in enumerate(keys)}
    mid = sp.lil_matrix((len(keys), count))
    edge_op = sp.lil_matrix((len(keys), count))
    face_rows = face_op.tolil()
    for i, k in enumerate(keys):
        mid[i, k[0]] = mid[i, k[1]] = 0.5
        if len(edges[k]) == 2:
            edge_op[i] = 0.5 * mid[i] + 0.25 * (face_rows[edges[k][0]] + face_rows[edges[k][1]])
        else:
            edge_op[i] = mid[i]
    at_point: dict[int, tuple[list[int], list[int], list[int]]] = {int(v): ([], [], []) for v in used}
    for i, k in enumerate(keys):
        for v in k:
            at_point[int(v)][0].append(i)
            if len(edges[k]) == 1:
                at_point[int(v)][2].append(i)
    for f, q in enumerate(quads):
        for v in q:
            at_point[int(v)][1].append(f)
    vertex_op = sp.lil_matrix((len(used), count))
    mid = mid.tocsr()
    for row, v in enumerate(used):
        es, fs, open_edges = at_point[int(v)]
        me = sp.csr_matrix(([1.0], ([0], [int(v)])), shape=(1, count))
        if open_edges:
            vertex_op[row] = 0.5 * me + 0.5 / len(open_edges) * sp.csr_matrix(mid[open_edges].sum(axis=0))
        else:
            n = len(fs)
            vertex_op[row] = (n - 3) / n * me + 2 / n / len(es) * sp.csr_matrix(mid[es].sum(axis=0)) \
                + 1 / n / n * sp.csr_matrix(face_op[fs].sum(axis=0))
    row_of = {int(v): i for i, v in enumerate(used)}
    nv, ne = len(used), len(keys)
    out = []
    for f, q in enumerate(quads):
        ring = [nv + edge_index[(min(a, b), max(a, b))] for a, b in zip(q, np.roll(q, -1))]
        for c in range(4):
            out.append([row_of[int(q[c])], ring[c], nv + ne + f, ring[c - 1]])
    return sp.vstack([vertex_op.tocsr(), edge_op.tocsr(), face_op]).tocsr(), np.array(out)


def clip(op: sp.csr_matrix, tris: np.ndarray, field: np.ndarray) -> tuple[sp.csr_matrix, np.ndarray]:
    """Keeps the part of a triangle mesh where field > 0; cut points are mixes of the two edge ends."""
    rows: list[tuple[int, int, float]] = []
    index: dict = {}

    def point(a: int, b: int | None = None) -> int:
        key = a if b is None else (min(a, b), max(a, b))
        if key not in index:
            index[key] = len(rows)
            if b is None:
                rows.append((a, a, 1.0))
            else:
                a, b = key
                rows.append((a, b, float(field[a] / (field[a] - field[b]))))
        return index[key]

    out = []
    for t in tris:
        ring = []
        for a, b in zip(t, np.roll(t, -1)):
            if field[a] > 0:
                ring.append(point(int(a)))
            if (field[a] > 0) != (field[b] > 0):
                ring.append(point(int(a), int(b)))
        out += [[ring[0], ring[i], ring[i + 1]] for i in range(1, len(ring) - 1)]
    data = np.array(rows)
    n = len(rows)
    pick = sp.csr_matrix((np.concatenate([1 - data[:, 2], data[:, 2]]),
                          (np.tile(np.arange(n), 2), np.concatenate([data[:, 0], data[:, 1]]).astype(int))),
                         shape=(n, op.shape[0]))
    return (pick @ op).tocsr(), np.array(out)


def triangles(quads: np.ndarray) -> np.ndarray:
    return np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])


def smooth_over(values: np.ndarray, tris: np.ndarray, count: int, rounds: int) -> np.ndarray:
    i, j = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]).T
    a = sp.csr_matrix((np.ones(len(i)), (i, j)), shape=(count, count))
    a = ((a + a.T) > 0).astype(float)
    degree = np.asarray(a.sum(axis=1)).ravel()
    mean = sp.diags(1 / np.maximum(degree, 1)) @ a
    for _ in range(rounds):
        values = np.where(degree[:, None] > 0, 0.5 * values + 0.5 * (mean @ values), values)
    return values


# --- the underwear, as a field over the reference body (decimetres; > 0 is covered) ----------------------------------


def smooth_min(*parts: np.ndarray, k: float = 0.18) -> np.ndarray:
    return -k * np.log(sum(np.exp(-p / k) for p in parts))


def underwear(p: np.ndarray, arm: np.ndarray) -> np.ndarray:
    """A plain sleeveless top and shorts, the same for everyone."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    scoop = np.where(z > 0.15, 4.72, 5.0)
    neck = np.maximum(scoop - y + 0.9 * np.maximum(x - 0.42, 0) ** 1.4 * 2.2, x - 0.86)
    armhole = 1.62 - x - 0.16 * np.clip(y - 4.0, 0, 2) + np.clip(3.6 - y, 0, 1) * 0.6
    top = smooth_min(y - 2.55, neck, armhole, 0.55 - arm)
    shorts = smooth_min(1.50 - y + 0.05 * z, y + 1.25 - 0.10 * x, 0.55 - arm)
    return np.maximum(top, shorts)


def lips_shut(src: "Source", p: np.ndarray) -> np.ndarray:
    """Moves the two inner lip edges 1 mm towards each other; the source's face rests with its lips apart."""
    def moved(lip: str) -> np.ndarray:
        parts = [src.target(f"mouth/mouth-{lip}-{what}") for what in ("volume-incr", "volume-decr", "height-incr", "height-decr")]
        return np.max([np.linalg.norm(d, axis=1) for d in parts], axis=0) > 1e-4
    upper, lower = moved("upperlip"), moved("lowerlip")
    x, y = np.abs(p[:, 0]) / 0.27, p[:, 1]
    along = np.clip(1 - x ** 2, 0, 1)
    delta = np.zeros_like(p)
    delta[:, 1] = along * 0.01 * (np.where(lower & ~upper, np.clip((y - 6.45) / 0.14, 0, 1), 0)
                                  - np.where(upper & ~lower, np.clip((6.77 - y) / 0.15, 0, 1), 0))
    return delta


def ambient(points: np.ndarray, normals: np.ndarray, tris: np.ndarray, rays: int = 160) -> np.ndarray:
    import trimesh
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    caster = RayMeshIntersector(trimesh.Trimesh(points, tris, process=False))
    rng = np.random.default_rng(1)
    open_sky = np.zeros(len(points))
    for _ in range(rays):
        d = rng.normal(size=points.shape)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        d = normals + d * 0.98
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        start = points + normals * 0.012
        at, ray, _ = caster.intersects_location(start, d, multiple_hits=False)
        far = np.ones(len(points))
        reach = np.linalg.norm(at - start[ray], axis=1)
        far[ray] = np.clip(reach / 2.5, 0, 1) ** 0.8
        open_sky += far
    return open_sky / rays


def vertex_normals(points: np.ndarray, tris: np.ndarray) -> np.ndarray:
    n = np.zeros_like(points)
    c = points[tris]
    face = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


# --- the bake --------------------------------------------------------------------------------------------------------


def bake(root: Path) -> None:
    commit = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
    assert commit == SOURCE_COMMIT, f"source is at {commit}, expected {SOURCE_COMMIT}"
    src = Source(root)
    shapes = {name: sum(src.target(t) for t in parts) for name, parts in shape_list().items()}
    average = [shapes[f"build.{s}.young.average.average"] for s in ("female", "male")]
    reference = src.points + sum(average) / 2
    shapes["lips_shut"] = lips_shut(src, reference)

    point_uv = np.zeros((SOURCE_POINTS, 2))
    for f, t in zip(src.faces, src.face_uvs):
        point_uv[f] = src.uvs[t]
    masks = {n: src.mask(n, point_uv) for n in ("lips", "ears", "eyelids", "fingernails", "toenails", "inside-mouth",
                                               "aureolae")}
    # skin weights
    rig = src.json("rigs/standard/rig.game_engine.json")
    cubes = src.json("mesh_metadata/basemesh_vertex_groups.json")
    order: list[str] = []

    def visit(name: str) -> None:
        order.append(name)
        for child in sorted(b for b in rig if rig[b]["parent"] == name):
            visit(child)

    visit("Root")
    weights = np.zeros((SOURCE_POINTS, len(order)))
    for bone, rows in src.json("rigs/standard/weights.game_engine.json")["weights"].items():
        for i, w in rows:
            weights[i, order.index(bone)] = w
    weights /= np.maximum(weights.sum(axis=1, keepdims=True), 1e-9)

    # where arm and leg shapes apply; soft borders, so separate muscle and weight join smoothly
    def share(*names: str) -> np.ndarray:
        return weights[:, [i for i, b in enumerate(order) if b.rsplit("_", 1)[0] in names]].sum(axis=1)

    fingers = [f"{f}_{n:02d}" for f in ("thumb", "index", "middle", "ring", "pinky") for n in (1, 2, 3)]
    arm = share("upperarm", "lowerarm", "hand", *fingers) + 0.35 * share("clavicle")
    leg = share("thigh", "calf", "foot", "ball")
    head = share("head") + 0.6 * share("neck")
    region = np.stack([arm, leg, head], axis=1)
    all_tris = np.array([t for f in src.faces for t in ([f[0], f[1], f[2]], [f[0], f[2], f[3 % len(f)]])])
    region = smooth_over(region, all_tris, SOURCE_POINTS, 14)
    arm_only = share("upperarm", "lowerarm", "hand", *fingers)

    # skin without the mouth cavity and without anything under the underwear
    body = src.quads("body")
    body_all = body
    cover = underwear(reference, arm_only)
    keep = (cover[body].max(axis=1) < 0.22) & (masks["inside-mouth"][body].min(axis=1) < 0.5)
    body = body[keep]
    skin_ids = np.unique(body)
    # nothing private left: the chest by the source's own mask (its JPEG noise stays below 0.1), the lower body by place
    assert masks["aureolae"][:BODY_END].max() > 0.5 and masks["aureolae"][skin_ids].max() < 0.1, "nothing private left"
    lower = (reference[skin_ids, 1] > -0.6) & (reference[skin_ids, 1] < 1.0) & (arm_only[skin_ids] < 0.5)
    assert not lower.any(), "nothing private left"
    assert skin_ids.max() < BODY_END

    tights, skirt = src.quads("helper-tights"), src.quads("helper-skirt")
    lash_groups = [f"helper-{s}-eyelashes-{n}" for s in "lr" for n in (1, 2)]
    lashes = np.concatenate([src.quads(g) for g in lash_groups])
    eye_l, eye_r = np.unique(src.quads("helper-l-eye")), np.unique(src.quads("helper-r-eye"))

    def cube(name: str) -> np.ndarray:
        return np.concatenate([np.arange(a, b + 1) for a, b in cubes[name]])

    joints = [(b, cube(rig[b]["head"]["cube_name"])) for b in order]
    joints += [(f"tip:{n}", cube(f"joint-{n}")) for n in
               ["head-2", "mouth", "l-eye", "r-eye"] + [f"{s}-finger-{f}-4" for s in "lr" for f in range(1, 6)]
               + [f"{s}-toe-2-4" for s in "lr"]]

    # stored source points: skin, tights, skirt, lashes, eyes, then one mean point per joint
    kept = np.concatenate([skin_ids, np.unique(tights), np.unique(skirt), np.unique(lashes), eye_l, eye_r])
    assert len(np.unique(kept)) == len(kept)
    new_index = np.full(SOURCE_POINTS, -1)
    new_index[kept] = np.arange(len(kept))
    gather = sp.vstack([sp.csr_matrix((np.ones(len(kept)), (np.arange(len(kept)), kept)),
                                      shape=(len(kept), SOURCE_POINTS)),
                        sp.csr_matrix((np.concatenate([np.full(len(c), 1 / len(c)) for _, c in joints]),
                                       (np.repeat(np.arange(len(joints)), [len(c) for _, c in joints]),
                                        np.concatenate([c for _, c in joints]))), shape=(len(joints), SOURCE_POINTS))]).tocsr()
    stored = gather.shape[0]

    # finer cloth surfaces and the underwear, as mixes of stored points
    cloth_op, cloth_quads = catmull_clark(new_index[tights], stored)
    skirt_op, skirt_quads = catmull_clark(new_index[skirt], stored)
    stored_ref = gather @ reference
    stored_arm = gather @ arm_only
    cloth_ref = cloth_op @ stored_ref
    wear_op, wear_tris = clip(cloth_op, triangles(cloth_quads), underwear(cloth_ref, cloth_op @ stored_arm))

    # painting masks on the skin
    ref = reference
    normal = vertex_normals(ref[:BODY_END], triangles(body_all))
    eyes = np.concatenate([src.quads("helper-l-eye"), src.quads("helper-r-eye")])
    sky = ambient(ref, np.vstack([normal, np.zeros((SOURCE_POINTS - BODY_END, 3))]),
                  np.concatenate([triangles(body_all), triangles(eyes)]))[:BODY_END]
    paint = np.zeros((stored, 4))
    ids = new_index[skin_ids]
    paint[ids, 0] = masks["lips"][skin_ids]
    paint[ids, 1] = np.maximum(masks["fingernails"], masks["toenails"])[skin_ids]
    paint[ids, 2] = masks["ears"][skin_ids]
    paint[ids, 3] = sky[skin_ids]

    op = sp.vstack([cloth_op, skirt_op, wear_op]).tocsr()
    all_op = sp.vstack([gather, op @ gather]).tocsr()
    n_cloth, n_skirt = cloth_op.shape[0], skirt_op.shape[0]

    # skin weights: the four strongest bones of every point
    w = all_op @ weights
    top = np.argsort(-w, axis=1)[:, :4]
    top_w = np.take_along_axis(w, top, axis=1)
    top_w /= np.maximum(top_w.sum(axis=1, keepdims=True), 1e-9)
    region_all = np.clip(all_op @ region, 0, 1)

    lash_uv = np.zeros((stored, 2))
    lash_ids = np.unique(lashes)
    lash_uv[new_index[lash_ids]] = point_uv[lash_ids]

    sections: dict[str, np.ndarray] = {
        "points": (gather @ src.points).astype("<f4") * SCALE,
        "reference": (all_op @ reference).astype("<f4") * SCALE,
        "bones": top.astype("u1"),
        "bone_weights": np.round(top_w * 65535).astype("<u2"),
        "region": np.round(region_all * 255).astype("u1"),
        "paint": np.round(np.clip(paint, 0, 1) * 255).astype("u1"),
        "lash_uv": lash_uv.astype("<f4"),
        "op_start": op.indptr.astype("<i4"),
        "op_index": op.indices.astype("<u2"),
        "op_weight": op.data.astype("<f4"),
        "skin_triangles": triangles(new_index[body]).astype("<u2"),
        "underwear_triangles": (wear_tris + stored + n_cloth + n_skirt).astype("<u2"),
        "cloth_quads": (cloth_quads + stored).astype("<u2"),
        "skirt_quads": (skirt_quads + stored + n_cloth).astype("<u2"),
        "lash_triangles": triangles(new_index[lashes]).astype("<u2"),
        "eye_left": new_index[eye_l].astype("<u2"),
        "eye_right": new_index[eye_r].astype("<u2"),
    }
    # sparse shape deltas: rows as gaps, and all x, then all y, then all z of a shape, which packs far better
    starts, scales, ids_out, delta_out = [0], [], [], []
    for name, delta in shapes.items():
        d = (gather @ delta) * SCALE
        step = max(np.abs(d).max() / 32767, STEP)
        q = np.round(d / step).astype("<i2")
        rows = np.flatnonzero(np.abs(d).max(axis=1) > 2e-5)
        ids_out.append(np.diff(rows, prepend=0).astype("<u2"))
        delta_out.append(q[rows].T.ravel())
        starts.append(starts[-1] + len(rows))
        scales.append(step)
    sections["shape_start"] = np.array(starts, "<i4")
    sections["shape_scale"] = np.array(scales, "<f4")
    sections["shape_index"] = np.concatenate(ids_out)
    flat = np.concatenate(delta_out)
    # low and high bytes apart: the high ones are nearly all the same
    sections["shape_low"] = (flat & 255).astype("u1")
    sections["shape_high"] = (flat >> 8).astype("i1")
    assert stored + op.shape[0] < 65536

    header = {
        "format": "mao.lab.body/2",
        "source": "github.com/makehumancommunity/mpfb2 " + SOURCE_COMMIT,
        "licence": "CC0-1.0",
        "counts": {"stored": stored, "cloth": n_cloth, "skirt": n_skirt, "underwear": wear_op.shape[0],
                   "skin": len(skin_ids)},
        "shapes": list(shapes),
        "bones": order,
        "parents": [order.index(rig[b]["parent"]) if rig[b]["parent"] else -1 for b in order],
        "joints": [n for n, _ in joints],
        "joint_first": len(kept),
        "sections": {},
    }
    blob = b""
    for name, a in sections.items():
        header["sections"][name] = {"type": a.dtype.str.lstrip("<|"), "offset": len(blob), "count": int(a.size)}
        blob += a.tobytes()
        blob += b"\0" * (-len(blob) % 4)
    text = json.dumps(header, separators=(",", ":")).encode()
    raw = struct.pack("<I", len(text)) + text + blob
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_bytes(gzip.compress(raw, 9, mtime=0))
    print(json.dumps(header["counts"]), "shapes", len(shapes), "underwear triangles", len(wear_tris),
          "skin triangles", len(sections["skin_triangles"]))
    print("raw", len(raw), "stored", OUT.stat().st_size, "sha256", hashlib.sha256(OUT.read_bytes()).hexdigest())
    print("source files read:", len(set(src.read)))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    bake(Path(sys.argv[1]))
