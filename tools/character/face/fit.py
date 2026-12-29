"""
Lays the ICT head on the old average head once: landmarks first, then a wrap that slowly gets softer. The result says for each
point of the new head where it was on the old one. Everything that is written for the old average head (shapes, bones, hair,
painting) reaches the new head through that place.
"""
from __future__ import annotations

from collections import defaultdict

import numpy as np
import scipy.sparse as sp
import scipy.sparse.linalg as sl
import trimesh
from scipy.spatial import cKDTree
from trimesh.proximity import closest_point
from trimesh.ray.ray_pyembree import RayMeshIntersector

from face import ict
from face.cage import Cage
from face.meshes import normals, rims, triangles

PICTURE = 900
# The same places seen on both heads, as pixels of two flat pictures of 900 by 900: the front (0.16 m high) and the left ear (0.09 m).
FRONT = (np.array([0, 0, 0]), np.array([0, 0.70, 0]), 0.16, 0)
FRONT_PAIRS = [
    ((379, 514), (388, 556)), ((450, 518), (450, 562)), ((390, 464), (390, 518)),  # wing foot, under the nose, nostril
    ((450, 427), (450, 490)), ((450, 240), (450, 258)),  # nose tip, nose root
    ((307, 648), (305, 669)), ((409, 586), (406, 622)), ((450, 590), (450, 630)), ((354, 606), (359, 642)),  # mouth corner, upper lip
    ((450, 696), (450, 733)), ((391, 692), (395, 726)), ((348, 678), (350, 708)),  # lower lip
    ((450, 636), (450, 668)), ((450, 642), (450, 674)), ((391, 634), (390, 667)), ((391, 641), (390, 674)),  # where the lips meet
    ((450, 735), (450, 766)), ((450, 800), (450, 815)),  # below the lip, chin
]
EAR = (np.array([0.08, 0.01, -0.02]), np.array([0.08, 0.715, 0.035]), 0.09, 90)
EAR_PAIRS = [
    ((265, 193), (300, 260)), ((385, 267), (392, 295)), ((394, 385), (434, 420)), ((345, 570), (395, 590)), ((262, 662), (298, 718)),
    ((120, 735), (220, 760)), ((60, 690), (175, 735)), ((180, 262), (195, 330)), ((170, 340), (195, 400)), ((98, 540), (203, 590)),
    ((140, 580), (215, 636)), ((200, 565), (265, 605)),
]
EYE_CORNERS = [(3742, (0.0157, 0.7257)), (3721, (0.0444, 0.7284))]
# stiffness and weight of the landmarks, step by step
STEPS = [(300, 10), (100, 10), (40, 10), (15, 10), (8, 8), (4, 8), (2, 6), (1, 5), (1, 5), (0.6, 5), (0.6, 5), (0.4, 5)]
OUTSIDE = 0.12  # share of open sky from which a point counts as outer skin


def directions(count: int) -> np.ndarray:
    k = np.arange(count) + 0.5
    down, turn = np.arccos(1 - 2 * k / count), np.pi * (1 + 5 ** 0.5) * k
    return np.stack([np.sin(down) * np.cos(turn), np.cos(down), np.sin(down) * np.sin(turn)], axis=1)


def open_sky(points: np.ndarray, tris: np.ndarray, others: np.ndarray | None = None, reach: float = 0.0, count: int = 400) -> np.ndarray:
    """Share of the sky each point sees; with a reach, far walls count only partly."""
    n = normals(points, tris)
    caster = RayMeshIntersector(trimesh.Trimesh(points, tris if others is None else np.concatenate([tris, others]), process=False))
    whole, seen = np.zeros(len(points)), np.zeros(len(points))
    for d in directions(count):
        facing = n @ d
        up = np.flatnonzero(facing > 0.05)
        start = points[up] + n[up] * 3e-4
        free = np.ones(len(up))
        if reach == 0:
            free -= caster.intersects_any(start, np.tile(d, (len(up), 1)))
        else:
            at, ray, _ = caster.intersects_location(start, np.tile(d, (len(up), 1)), multiple_hits=False)
            free[ray] = np.clip(np.linalg.norm(at - start[ray], axis=1) / reach, 0, 1) ** 0.8
        whole[up] += facing[up]
        seen[up] += facing[up] * free
    return seen / np.maximum(whole, 1e-9)


def lid_edges(cage: Cage) -> dict[tuple[str, bool], np.ndarray]:
    """The four lid edges of the old head from the nose outwards: the sides of its lash strips that lie on the eyes."""
    parent = {int(v): int(v) for v in np.unique(cage.lashes)}

    def root(v: int) -> int:
        while parent[v] != v:
            v = parent[v]
        return v

    for face in cage.lashes.tolist():
        for v in face[1:]:
            parent[root(v)] = root(face[0])
    result = {}
    for group in {root(v) for v in parent}:
        strip = np.array([f for f in cage.lashes.tolist() if root(f[0]) == group])
        uses = defaultdict(int)
        for v in strip.ravel().tolist():
            uses[v] += 1
        ring = rims(strip)[0]
        turn = next(i for i, v in enumerate(ring) if uses[v] == 1)
        ring = ring[turn:] + ring[:turn] + [ring[turn]]
        corners = [i for i, v in enumerate(ring) if uses[v] == 1]
        sides = sorted((ring[a:b + 1] for a, b in zip(corners, corners[1:])), key=len)[2:]
        side = "l" if cage.points[ring[0], 0] > 0 else "r"
        centre = cage.points[cage.eyes[side]].mean(axis=0)
        near = min(sides, key=lambda s: np.linalg.norm(cage.points[s] - centre, axis=1).mean())
        line = cage.points[sorted(near, key=lambda v: abs(cage.points[v, 0]))]
        result[(side, bool(line[:, 1].mean() > centre[1]))] = line
    return result


def along(line: np.ndarray, t: np.ndarray) -> np.ndarray:
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    return np.stack([np.interp(t * run[-1], run, line[:, k]) for k in range(3)], axis=1)


def lid_rings(points: np.ndarray, faces: np.ndarray) -> list[tuple[str, bool, list[int]]]:
    """The rims of the two eye openings of the new head, each cut into an upper and a lower row from the nose outwards."""
    rows = []
    for ring in rims(faces):
        p = points[ring]
        if len(ring) != 42 or abs(p[:, 0].mean()) < 0.02:
            continue
        inner, outer = int(np.argmin(np.abs(p[:, 0]))), int(np.argmax(np.abs(p[:, 0])))
        ring, outer = ring[inner:] + ring[:inner], (outer - inner) % len(ring)
        for row in (ring[:outer + 1], [ring[0]] + ring[outer:][::-1]):
            rows.append(("l" if p[:, 0].mean() > 0 else "r", bool(points[row][:, 1].mean() > p[:, 1].mean()), row))
    assert len(rows) == 4
    return rows


def landmarks(source: ict.Ict, cage: Cage, skin: np.ndarray, head: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    points = source.points[:ict.SKIN_POINTS]
    new, old = trimesh.Trimesh(points, skin, process=False), trimesh.Trimesh(cage.points, head, process=False)
    cast_new, cast_old = RayMeshIntersector(new), RayMeshIntersector(old)
    nearest = cKDTree(points)

    def pick(caster, centre, high, turn, pixel):
        a = np.radians(turn)
        right, to_eye = np.array([np.cos(a), 0, -np.sin(a)]), np.array([np.sin(a), 0, np.cos(a)])
        start = centre + (pixel[0] / PICTURE - 0.5) * high * right - (pixel[1] / PICTURE - 0.5) * high * np.array([0, 1, 0]) + to_eye
        at, _, tri = caster.intersects_location(start[None], -to_eye[None], multiple_hits=False)
        assert len(at), f"no surface at {pixel}"
        return at[0], tri[0]

    chosen, places = [], []

    def add(point: int, place: np.ndarray) -> None:
        twin = int(nearest.query(points[point] * [-1, 1, 1])[1])
        chosen.append(point)
        places.append(place)
        if twin != point:
            chosen.append(twin)
            places.append(place * [-1, 1, 1])

    for (centre_new, centre_old, high, turn), pairs in ((FRONT, FRONT_PAIRS), (EAR, EAR_PAIRS)):
        for a, b in pairs:
            at, tri = pick(cast_new, centre_new, high, turn, a)
            corner = min(skin[tri], key=lambda v: np.linalg.norm(points[v] - at))
            add(int(corner), pick(cast_old, centre_old, high, turn, b)[0] + points[corner] - at)
    for point, (x, y) in EYE_CORNERS:
        pixel = ((x / 0.16 + 0.5) * PICTURE, (0.5 - (y - 0.70) / 0.16) * PICTURE)
        add(point, pick(cast_old, FRONT[1], 0.16, 0, pixel)[0])
    edges = lid_edges(cage)
    for side, upper, row in lid_rings(points, source.faces[:ict.SKIN_FACES]):
        run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points[row], axis=0), axis=1))]
        chosen += row[1:-1]
        places += list(along(edges[(side, upper)], run / run[-1])[1:-1])
    return np.array(chosen), np.array(places)


def alignment(a: np.ndarray, b: np.ndarray) -> tuple[float, np.ndarray, np.ndarray]:
    """Size, nod and shift that lay a on b; no turn to the side, so the head stays symmetric."""
    ca, cb = a.mean(axis=0), b.mean(axis=0)
    a, b = a - ca, b - cb
    nod = np.arctan2((a[:, 1] * b[:, 2] - a[:, 2] * b[:, 1]).sum(), (a[:, 1] * b[:, 1] + a[:, 2] * b[:, 2]).sum())
    turn = np.array([[1, 0, 0], [0, np.cos(nod), -np.sin(nod)], [0, np.sin(nod), np.cos(nod)]])
    size = ((a @ turn.T) * b).sum() / (a ** 2).sum()
    shift = cb - size * turn @ ca
    return float(size), turn, np.array([0, shift[1], shift[2]])


class Fit:
    """`home`: where each new skin point lies on the old average head. `place`: the new average head in the body's space."""

    def __init__(self, source: ict.Ict, cage: Cage):
        skin, head = triangles(source.faces[:ict.SKIN_FACES]), triangles(cage.head)
        points = source.points[:ict.SKIN_POINTS]
        chosen, places = landmarks(source, cage, skin, head)
        self.size, self.turn, self.shift = alignment(points[chosen], places)
        start = self.place(points)
        self.outer = open_sky(points, skin) > OUTSIDE
        old = trimesh.Trimesh(cage.points, head, process=False)
        old_normals = old.face_normals
        rim = np.zeros(len(cage.points), bool)
        rim[[v for ring in rims(cage.head) for v in ring]] = True
        n = len(points)
        edges = np.unique(np.sort(np.concatenate([skin[:, [0, 1]], skin[:, [1, 2]], skin[:, [2, 0]]]), axis=1), axis=0)
        near = 1 / np.maximum(np.linalg.norm(start[edges[:, 0]] - start[edges[:, 1]], axis=1), 3e-4)
        w = sp.coo_matrix((np.r_[near, near], (edges.T.ravel(), edges[:, ::-1].T.ravel())), (n, n)).tocsr()
        curve = sp.identity(n) - sp.diags(1 / np.asarray(w.sum(axis=1)).ravel()) @ w
        bend = curve.T @ curve
        hold = sp.coo_matrix((np.ones(len(chosen)), (np.arange(len(chosen)), chosen)), (len(chosen), n)).tocsr()
        move = np.zeros((n, 3))
        for step, (stiff, pull) in enumerate(STEPS):
            now = start + move
            nearest, far, tri = closest_point(old, now)
            fits = ((normals(now, skin) * old_normals[tri]).sum(axis=1) > 0.5) & (far < (0.02 if step < 4 else 0.010 if step < 8 else 0.006))
            fits &= (rim[head[tri]].sum(axis=1) < 2) & (now[:, 1] > 0.56) & self.outer
            c = sp.diags(fits.astype(float))
            left = stiff * bend + c + pull * hold.T @ hold + 1e-6 * sp.identity(n)
            right = c @ (nearest - start) + pull * hold.T @ (places - start[chosen])
            move = sl.splu(left.tocsc()).solve(np.asarray(right))
        self.home = start + move
        self.error = float(np.sqrt((far[fits] ** 2).mean()))
        self.landmark_error = float(np.sqrt(((self.home[chosen] - places) ** 2).sum(axis=1).mean()))

    def place(self, points: np.ndarray) -> np.ndarray:
        return self.size * points @ self.turn.T + self.shift

    def move(self, deltas: np.ndarray) -> np.ndarray:
        return self.size * deltas @ self.turn.T
