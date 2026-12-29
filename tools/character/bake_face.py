"""
Bakes the head: data/face.bin, from data/body.bin and a checkout of the ICT Face Model Light (MIT).

  git clone https://github.com/USC-ICT/ICT-FaceKit   (at the commit in face/ict.py)
  uv run --with numpy,scipy,trimesh,embreex,rtree tools/character/bake_face.py --ict ICT-FaceKit

The new head replaces the skin of the old one above a ring round the neck. Each of its points is tied to the old, coarse head,
which stays as a hidden carrier of every body and face slider; on top come its own faces and expressions. See README.
"""
from __future__ import annotations

import argparse
import gzip
import json
import struct
from pathlib import Path

import numpy as np
import scipy.sparse as sp
import scipy.sparse.csgraph
from scipy.spatial import cKDTree

from face import ict
from face.bind import Surface, few
from face.cage import Cage
from face.fit import Fit, lid_rings, open_sky
from face.meshes import rims, smooth, triangles
from face.thin import thin

FORMAT = "mao.lab.face/1"
MODES, FINE_MODES = 60, 12
SKIN_TARGETS, INSIDE_TARGETS = [14600, 5900, 5200, 1700], [5200, 1500, 900, 60]
LODS = ("near", "light", "middle", "far")
NECK_RING = 650  # a point of the old head on the ring where the new head begins
SEAM_GAP, SNAP, FADE = 0.004, 0.0012, 0.060
TONGUE_FROM_TEETH, TONGUE_FLAT = 0.003, 0.60
SKIN, FLESH, TONGUE, TEETH = 0, 1, 2, 3  # in this order: a face between two kinds must not pass through a third
LID_EDGE, LID_LASH, LID_OUT = 3, 4, 8  # rings round the eye opening, counted from the rim that is hidden in the socket
LIP_OUTLINE = list(range(48, 60))  # of the 68 landmarks
EXPRESSION_LEAST = 2e-5
DELTA_STEP = 1e-5


def ring_from(faces: np.ndarray, start: int, points: np.ndarray) -> list[int] | None:
    """The closed row of edges through a point, sideways round the neck."""
    beside: dict[int, set[int]] = {}
    uses: dict[int, set[int]] = {}
    for f, q in enumerate(faces.tolist()):
        for k in range(4):
            beside.setdefault(q[k], set()).update((q[k - 1], q[(k + 1) % 4]))
            uses.setdefault(q[k], set()).add(f)
    side = max(beside[start], key=lambda v: points[v, 0] - points[start, 0])
    ring = [start, side]
    while len(ring) < 200:
        a, b = ring[-2:]
        turned = {v for f in uses[a] & uses[b] for v in faces[f]}
        ahead = [v for v in beside[b] if v not in turned]
        if len(ahead) != 1:
            return None
        if ahead[0] == start:
            return ring
        ring.append(ahead[0])
    return None


def above(faces: np.ndarray, ring: list[int], top: int) -> np.ndarray:
    """Which faces lie on the same side of a ring as a point, found by walking from face to face."""
    wall = {frozenset((a, b)) for a, b in zip(ring, ring[1:] + ring[:1])}
    over: dict[frozenset, list[int]] = {}
    for f, q in enumerate(faces.tolist()):
        for k in range(4):
            over.setdefault(frozenset((q[k], q[(k + 1) % 4])), []).append(f)
    found = np.zeros(len(faces), bool)
    todo = [int(np.flatnonzero((faces == top).any(axis=1))[0])]
    found[todo] = True
    while todo:
        q = faces[todo.pop()].tolist()
        for k in range(4):
            e = frozenset((q[k], q[(k + 1) % 4]))
            for g in () if e in wall else over[e]:
                if not found[g]:
                    found[g] = True
                    todo.append(g)
    return found


def zip_rings(low: list[int], high: list[int], points: np.ndarray, middle_z: float) -> np.ndarray:
    """Triangles between two rings round the neck, facing outwards."""
    def sorted_ring(ring):
        turn = np.arctan2(points[ring, 0], points[ring, 2] - middle_z)
        i = np.argsort(turn)
        return [ring[k] for k in i], turn[i]

    (a, ta), (b, tb) = sorted_ring(low), sorted_ring(high)
    i = j = 0
    out = []
    while i < len(a) or j < len(b):
        na = ta[(i + 1) % len(a)] + 2 * np.pi * ((i + 1) // len(a)) if i < len(a) else np.inf
        nb = tb[(j + 1) % len(b)] + 2 * np.pi * ((j + 1) // len(b)) if j < len(b) else np.inf
        if na <= nb:
            out.append([a[i % len(a)], a[(i + 1) % len(a)], b[j % len(b)]])
            i += 1
        else:
            out.append([a[i % len(a)], b[(j + 1) % len(b)], b[j % len(b)]])
            j += 1
    return np.array(out)


def inside_polygon(points: np.ndarray, line: np.ndarray) -> np.ndarray:
    """Signed distance to a closed line, above 0 inside."""
    a, b = line, np.roll(line, -1, axis=0)
    ab, ap = b - a, points[:, None] - a
    t = np.clip((ap * ab).sum(axis=2) / (ab ** 2).sum(axis=1), 0, 1)
    far = np.sqrt(((ap - t[..., None] * ab) ** 2).sum(axis=2)).min(axis=1)
    crosses = ((a[:, 1] > points[:, None, 1]) != (b[:, 1] > points[:, None, 1])) & (points[:, None, 0] < (b[:, 0] - a[:, 0]) * (points[:, None, 1] - a[:, 1]) / np.where(b[:, 1] == a[:, 1], 1, b[:, 1] - a[:, 1]) + a[:, 0])
    return np.where(crosses.sum(axis=1) % 2 == 1, far, -far)


def rounded(line: np.ndarray, steps: int = 6) -> np.ndarray:
    """A closed curve through the given points."""
    p0, p1, p2, p3 = np.roll(line, 1, axis=0), line, np.roll(line, -1, axis=0), np.roll(line, -2, axis=0)
    rows = [0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3) for t in np.arange(steps) / steps]
    return np.stack(rows, axis=1).reshape(-1, line.shape[1])


def columns(faces: np.ndarray, rows, most: int) -> list[tuple[str, bool, list[int]]]:
    """From each point of the rim of an eye opening straight outwards over the lid."""
    beside: dict[int, set[int]] = {}
    uses: dict[int, set[int]] = {}
    for f, q in enumerate(faces.tolist()):
        for k in range(4):
            beside.setdefault(q[k], set()).update((q[k - 1], q[(k + 1) % 4]))
            uses.setdefault(q[k], set()).add(f)
    result = []
    for side, upper, row in rows:
        rim = set(row)
        for v in row[1:-1]:
            line = [v] + [u for u in beside[v] if len(uses[u] & uses[v]) == 2 and u not in rim][:1]
            while len(line) > 1 and len(line) <= most:
                turned = {w for f in uses[line[-1]] & uses[line[-2]] for w in faces[f]}
                ahead = [u for u in beside[line[-1]] if u not in turned]
                if len(ahead) != 1:
                    break
                line.append(ahead[0])
            if len(line) > most:
                result.append((side, upper, line))
    return result


class Head:
    def __init__(self, source: ict.Ict, cage: Cage, landmarks: list[int]):
        self.source, self.cage = source, cage
        fit = Fit(source, cage)
        print(f"fit: {1000 * fit.error:.2f} mm on the surface, {1000 * fit.landmark_error:.2f} mm at the landmarks, size {fit.size:.3f}")
        every = fit.place(source.points)
        skin_faces = source.faces[:ict.SKIN_FACES]

        # the ring where the old skin ends and the first whole ring of the new skin above it
        old_ring = ring_from(cage.head, NECK_RING, cage.points)
        low = cage.points[old_ring]
        self.tilt = np.linalg.lstsq(np.c_[low[:, 2], np.ones(len(low))], low[:, 1], rcond=None)[0]
        self.neck_z = float(low[:, 2].mean())
        home_all = every.copy()
        home_all[:ict.SKIN_POINTS] = fit.home
        skin_tris, every, home_all, new_ring = self._cut(triangles(skin_faces), every, home_all)
        extra = len(every) - len(source.points)
        source.identity = np.concatenate([source.identity, np.zeros((MODES, extra, 3), np.float32)], axis=1)
        source.expressions = {k: np.concatenate([v, np.zeros((extra, 3), np.float32)]) for k, v in source.expressions.items()}
        skin_points = np.unique(skin_tris)
        self.body_quads = cage.skin[~above(cage.skin, old_ring, int(np.where(np.isin(np.arange(len(cage.points)), cage.head), cage.points[:, 1], -9).argmax()))]

        # inside the mouth: the back teeth are never seen
        back = np.zeros(len(source.faces), bool)
        for a, b in ict.BACK_TEETH_FACES:
            back[a:b] = True
        parts = [(source.faces[slice(*ict.MOUTH_FACES)], FLESH), (source.faces[slice(*ict.GUM_FACES)], FLESH), (source.faces[slice(*ict.TEETH_FACES)][~back[slice(*ict.TEETH_FACES)]], TEETH)]
        inside_tris = np.concatenate([triangles(q) for q, _ in parts])

        jaw = np.linalg.norm(source.expressions["jawOpen"], axis=1)
        kind = np.full(len(every), SKIN)
        for q, k in parts:
            v = np.setdiff1d(q, skin_points)
            kind[v] = k
        gums, teeth = np.unique(source.faces[slice(*ict.GUM_FACES)]), np.unique(source.faces[slice(*ict.TEETH_FACES)])
        from_teeth = cKDTree(every[teeth]).query(every[gums])[0]
        tongue = gums[(from_teeth > TONGUE_FROM_TEETH) & (jaw[gums] > 0.3 * jaw[gums].max())]
        kind[tongue] = TONGUE
        self._rest_tongue(every, tongue, from_teeth[np.searchsorted(gums, tongue)])
        home_all[tongue] = every[tongue]

        poses = self._poses(every, fit)
        importance = np.ones(len(every))
        outer = open_sky(every, np.concatenate([skin_tris, inside_tris]))
        front_face = smooth(0.05, 0.10, home_all[:, 2]) * smooth(0.62, 0.65, home_all[:, 1]) * smooth(0.80, 0.77, home_all[:, 1])
        importance *= 0.35 + 1.6 * front_face
        importance[outer < 0.10] *= 0.15
        for side in "lr":
            eye = fit.place(source.eyeball(side)[0])
            importance *= 1 + 5 * np.exp(-((every - eye) ** 2).sum(axis=1) / 0.020 ** 2)
        mouth = every[landmarks[48:60]].mean(axis=0)
        importance *= 1 + 3 * np.exp(-((every - mouth) ** 2).sum(axis=1) / 0.024 ** 2)
        fixed = np.zeros(len(every), bool)
        fixed[new_ring] = True
        skin_lods = thin(skin_tris, poses, importance, fixed, [t - 42 - len(new_ring) for t in SKIN_TARGETS])
        inside_lods = [self._sorted_out(inside_tris, kind, poses, target) for target in INSIDE_TARGETS]

        # points: all of the skin, so that light stays the same at every distance; inside only what is drawn
        used_skin = skin_points
        used = np.concatenate([used_skin, np.setdiff1d(np.unique(np.concatenate(inside_lods)), used_skin)])
        self.used, self.skin_count = used, len(used_skin)
        index = np.full(len(every), -1)
        index[used] = np.arange(len(used))
        self.index = index
        self.first = len(cage.points)
        seam = self._seam(old_ring, new_ring, index, home_all)
        self.lods = [np.concatenate([index[s] + self.first, seam, index[i] + self.first]) for s, i in zip(skin_lods, inside_lods)]
        self.full = np.concatenate([index[skin_tris] + self.first, seam])
        self.inside_full = index[inside_lods[0]] + self.first
        for name, l in zip(LODS, self.lods):
            print(f"{name}: {len(l)} triangles")
        self.kind = kind[used]
        self.points = every[used]
        self.home = home_all[used]
        self.fade = np.where(self.kind == SKIN, smooth(0.05, 1, self._from_seam(cage.points[old_ring]) / FADE), 1.0)
        self.offset = (self.points - self.home) * self.fade[:, None]
        self.fit = fit
        self._faces(every)
        self._expressions()
        self._bind(jaw, landmarks)
        self._paint(landmarks, every, skin_tris, inside_tris)
        self._lids(skin_faces)
        self._lips(landmarks)

    def over_seam(self, p: np.ndarray) -> np.ndarray:
        return p[:, 1] - (self.tilt[0] * p[:, 2] + self.tilt[1])

    @staticmethod
    def _rest_tongue(every, tongue, from_teeth):
        """The source's tongue is raised and fills the open mouth. At rest it lies low behind the lower teeth."""
        p = every[tongue]
        floor = np.array([p[near, 1].min() for near in cKDTree(p[:, [0, 2]]).query_ball_point(p[:, [0, 2]], 0.008)])
        every[tongue, 1] -= np.clip((p[:, 1] - floor) * (1 - TONGUE_FLAT), 0, 0.008) * smooth(TONGUE_FROM_TEETH, 0.005, from_teeth)

    def _from_seam(self, ring: np.ndarray) -> np.ndarray:
        """How far each point is from the neck of the old body. Under the chin height alone would count the throat as far."""
        return cKDTree(ring).query(self.home)[0]

    def _poses(self, every, fit):
        e = {k: fit.move(v) for k, v in self.source.expressions.items()}
        return [every, every + 0.8 * e["jawOpen"], every + e["eyeBlink_L"] + e["eyeBlink_R"], every + e["mouthSmile_L"] + e["mouthSmile_R"] + e["browInnerUp_L"] + e["browInnerUp_R"], every + e["mouthPucker"]]

    def _cut(self, tris, every, home):
        """Cuts the new skin off along the plane just above the old ring. Points close to the plane are laid on it."""
        rise = self.over_seam(home) - SEAM_GAP
        close = np.isin(np.arange(len(home)), tris) & (np.abs(rise) < SNAP)
        home = home.copy()
        home[close, 1] -= rise[close]
        rise = np.where(close, 0.0, rise)
        made: dict[tuple[int, int], int] = {}
        points, homes = [], []

        def between(a: int, b: int) -> int:
            key = (min(a, b), max(a, b))
            if key not in made:
                t = rise[key[0]] / (rise[key[0]] - rise[key[1]])
                made[key] = len(home) + len(points)
                points.append(every[key[0]] + t * (every[key[1]] - every[key[0]]))
                homes.append(home[key[0]] + t * (home[key[1]] - home[key[0]]))
            return made[key]

        out = []
        for t in tris.tolist():
            sides = [rise[v] for v in t]
            if min(sides) >= 0:
                if max(sides) > 0:
                    out.append(t)
                continue
            if max(sides) <= 0:
                continue
            shape = []
            for k in range(3):
                a, b = t[k], t[(k + 1) % 3]
                if rise[a] >= 0:
                    shape.append(a)
                if rise[a] * rise[b] < 0:
                    shape.append(between(a, b))
            out += [[shape[0], shape[k], shape[k + 1]] for k in range(1, len(shape) - 1)]
        out = np.array(out)
        every, home = np.concatenate([every, points]), np.concatenate([home, homes])
        rings = [r for r in rims(out) if home[r, 1].max() < 0.64]
        assert len(rings) == 1, f"the cut round the neck has {len(rings)} rings"
        return out, every, home, rings[0]

    @staticmethod
    def _sorted_out(tris, kind, poses, target):
        importance = np.where(kind == TEETH, 2.0, 0.5)
        fixed = np.zeros(len(kind), bool)
        return thin(tris, poses[:2], importance, fixed, [target], normal_limit=0.1)[0]

    def _seam(self, old_ring, new_ring, index, home):
        points = np.zeros((self.first + self.skin_count, 3))
        points[:self.first] = self.cage.points
        points[self.first:] = home[self.used[:self.skin_count]]
        return zip_rings(old_ring, (index[new_ring] + self.first).tolist(), points, self.neck_z)

    def _faces(self, every):
        """The source's faces without their size, place and turn: those belong to the body."""
        src, fit = self.source, self.fit
        solid = self.fit.outer & (fit.home[:, 1] > 0.62)
        centre = every[:ict.SKIN_POINTS][solid].mean(axis=0)

        def rigid(p):
            p = p - centre
            rows = [np.tile(e, (len(p), 1)) for e in np.eye(3)] + [np.cross(e, p) for e in np.eye(3)] + [p]
            return np.stack(rows, axis=2)  # point, axis, freedom

        basis = rigid(every[:ict.SKIN_POINTS][solid]).reshape(-1, 7)
        solve = np.linalg.pinv(basis)
        here = rigid(self.points)
        self.modes = np.zeros((MODES, len(self.used), 3))
        eyes = {s: src.eyeball(s) for s in "lr"}
        self.eyes = [np.r_[fit.place(eyes[s][0]), eyes[s][1] * fit.size] for s in "lr"]
        self.eye_modes = np.zeros((MODES, 2, 4))
        for m in range(MODES):
            move = fit.move(src.identity[m].astype(float))
            free = solve @ move[:ict.SKIN_POINTS][solid].ravel()
            self.modes[m] = (move[self.used] - here @ free) * self.fade[:, None]
            for k, s in enumerate("lr"):
                part = slice(*ict.SCLERA_POINTS[s])
                p = src.points[part] + src.identity[m][part]
                x = np.linalg.lstsq(np.c_[2 * p, np.ones(len(p))], (p ** 2).sum(axis=1), rcond=None)[0]
                shift = fit.move((x[:3] - eyes[s][0])[None])[0] - (rigid(self.eyes[k][None, :3]) @ free)[0]
                self.eye_modes[m, k] = np.r_[shift, (np.sqrt(x[3] + x[:3] @ x[:3]) - eyes[s][1]) * fit.size - free[6] * self.eyes[k][3]]
        size = 1000 * np.sqrt((self.modes[:, self.kind == SKIN] ** 2).sum(axis=2).mean(axis=1))
        print("faces, mm each:", " ".join(f"{v:.2f}" for v in size))

    def _expressions(self):
        self.expressions = {}
        for name, move in self.source.expressions.items():
            d = self.fit.move(move[self.used].astype(float)) * self.fade[:, None]
            self.expressions[name] = d

    def _bind(self, jaw, landmarks):
        surface = Surface(self.cage)
        n = len(self.used)
        skin = surface.at(self.home[:self.skin_count])
        upper = few(sp.csr_matrix(skin[self.index[landmarks[50:53] + landmarks[31:36]]].mean(axis=0)), 24)
        lower = few(sp.csr_matrix(skin[self.index[landmarks[56:59] + landmarks[7:10]]].mean(axis=0)), 24)
        inner = np.arange(self.skin_count, n)
        amount = np.clip(jaw[self.used[inner]] / np.percentile(jaw[self.used[inner]], 90), 0, 1)
        amount = smooth(0.25, 0.75, amount)
        wish = sp.diags(1 - amount) @ sp.vstack([upper] * len(inner)) + sp.diags(amount) @ sp.vstack([lower] * len(inner))
        # near the lips the walls of the mouth go with them
        d, near = cKDTree(self.points[:self.skin_count]).query(self.points[inner])
        with_lips = np.where(self.kind[inner] == FLESH, np.exp(-(d / 0.006) ** 2), 0)
        inside = few(sp.csr_matrix(sp.diags(with_lips) @ skin[near] + sp.diags(1 - with_lips) @ wish))
        self.shares = sp.vstack([skin, inside]).tocsr()
        assert self.shares.indices.max() < self.cage.stored, "a point is tied to a point that has no shapes of its own"
        weights = self.shares @ self.cage.weights
        weights[self.skin_count:] = 0
        weights[self.skin_count:, self.cage.header["bones"].index("head")] = 1
        best = np.argsort(-weights, axis=1)[:, :4]
        w = np.take_along_axis(weights, best, axis=1)
        self.bones, self.bone_weights = best, w / w.sum(axis=1, keepdims=True)
        self.eye_shares = [self.cage.eyes["l"], self.cage.eyes["r"]]

    def _paint(self, landmarks, every, skin_tris, inside_tris):
        n = len(self.used)
        paint = np.zeros((n, 4))
        old = np.asarray(self.shares[:, :self.cage.stored] @ self.cage.paint)
        paint[:, 2] = np.where(self.kind == SKIN, old[:, 2], 0)
        outline = rounded(every[landmarks[48:60]][:, :2])
        near = smooth(0.0, 0.008, self.points[:, 2] - (every[landmarks[48]][2] - 0.012))
        paint[:, 0] = smooth(-0.0011, 0.0009, inside_polygon(self.points[:, :2], outline)) * near * (self.kind == SKIN)
        both = np.concatenate([skin_tris, inside_tris])
        jaw = every + 0.6 * self.fit.move(self.source.expressions["jawOpen"])
        paint[:, 3] = np.where(self.kind == SKIN, open_sky(every, both, reach=0.05)[self.used], 1.3 * open_sky(jaw, both, reach=0.04)[self.used])
        # teeth are shaded as one row: single dark gaps would look like missing teeth
        teeth = np.flatnonzero(self.kind == TEETH)
        d, i = cKDTree(self.points[teeth]).query(self.points[teeth], k=60)
        share = np.exp(-(d / 0.004) ** 2)
        smoothed = (paint[teeth[i], 3] * share).sum(axis=1) / share.sum(axis=1)
        paint[teeth, 3] = 0.75 * smoothed + 0.25 * paint[teeth, 3]
        self.paint = np.clip(paint, 0, 1)

    def _lids(self, skin_faces):
        """Columns over the lids, and how far each skin point goes along when a lid is brought back onto the eye."""
        rows = lid_rings(self.source.points[:ict.SKIN_POINTS], self.source.faces[:ict.SKIN_FACES])
        found = columns(skin_faces, rows, LID_OUT)
        self.lid_side = np.array([[0 if s == "l" else 1, 1 if up else 0] for s, up, _ in found])
        self.lid_points = np.array([[self.index[c[LID_EDGE]], self.index[c[LID_LASH]], self.index[c[LID_OUT]]] for *_, c in found])
        print("lids:", {(int(a), int(b)): int(((self.lid_side == [a, b]).all(axis=1)).sum()) for a in (0, 1) for b in (0, 1)}, "columns")
        for *_, c in found:
            wet = self.index[c[:LID_LASH + 1]]
            self.paint[wet, 1] = np.maximum(self.paint[wet, 1], np.where(np.arange(len(wet)) <= LID_EDGE, 1.0, 0.35))
        skin = self.points[:self.skin_count]
        self.lid_index = np.zeros((self.skin_count, 3), int)
        self.lid_share = np.zeros((self.skin_count, 3))
        inner = np.zeros(self.skin_count, bool)  # behind the edge, on the eye
        for *_, c in found:
            inner[self.index[c[:LID_EDGE]]] = True
        for eye in (0, 1):
            here = np.flatnonzero(self.lid_side[:, 0] == eye)
            d, i = cKDTree(skin[self.lid_points[here, 0]]).query(skin, k=3)
            part = np.flatnonzero(d[:, 0] < 0.013)
            near = 1 / (d[part] + 3e-4) ** 2
            near /= near.sum(axis=1, keepdims=True)
            fall = np.where(inner[part], 1.0, 1 - smooth(0.0, 0.012, d[part, 0]))
            self.lid_index[part] = here[i[part]]
            self.lid_share[part] = near * fall[:, None]

    def _lips(self, landmarks):
        """Pairs of points where the lips meet, and how far the skin round them goes along when they are closed."""
        skin = self.points[:self.skin_count]
        corner_r, corner_l = self.points[self.index[landmarks[60]]], self.points[self.index[landmarks[64]]]
        lips = np.flatnonzero(self.paint[:self.skin_count, 0] > 0.5)
        jaw = self.expressions["jawOpen"][:self.skin_count, 1]
        xs = np.linspace(corner_r[0], corner_l[0], 21)[1:-1]
        middle = self.points[self.index[landmarks[62]], 1], self.points[self.index[landmarks[66]], 1]
        pairs = []
        for x in xs:
            band = lips[np.abs(skin[lips, 0] - x) < 0.0016]
            band = band[skin[band, 2] > skin[band, 2].max() - 0.010]
            moves = jaw[band] < 0.5 * jaw[band].min()
            up, low = band[~moves], band[moves]
            pairs.append([up[np.argmin(skin[up, 1])], low[np.argmax(skin[low, 1])]])
        self.lip_points = np.array(pairs)
        gap = skin[self.lip_points[:, 0], 1] - skin[self.lip_points[:, 1], 1]
        print("lips at rest, gap mm:", (1000 * gap).round(2), "around", np.round(middle, 4))
        part = np.linalg.norm(skin - (corner_l + corner_r) / 2, axis=1) < 0.045
        at = skin[self.lip_points].mean(axis=1)
        d, i = cKDTree(at).query(skin, k=2)
        self.lip_index, self.lip_share = i, np.zeros((self.skin_count, 2))
        near = 1 / (d + 5e-4)
        near /= near.sum(axis=1, keepdims=True)
        lower = jaw < 0.5 * jaw[self.lip_points[:, 1]].min()
        self.lip_share[part] = (near * (1 - smooth(0.002, 0.014, d[:, :1])) * np.where(lower, -1, 1)[:, None])[part]


def pack(head: Head) -> bytes:
    sections, blobs, offset = {}, [], 0

    def put(name, values, kind):
        nonlocal offset
        data = np.ascontiguousarray(np.asarray(values).ravel().astype("<" + kind))
        blob = data.tobytes() + b"\0" * (-data.nbytes % 4)
        sections[name] = {"type": kind, "count": int(data.size), "offset": offset}
        blobs.append(blob)
        offset += len(blob)

    def bytes_of(v):
        return np.round(np.clip(v, 0, 1) * 255)

    put("home", head.home, "f4")
    put("offset", head.offset, "f4")
    put("kind", head.kind, "u1")
    put("fade", bytes_of(head.fade), "u1")
    put("paint", bytes_of(head.paint), "u1")
    put("bones", head.bones, "u1")
    put("bone_weights", np.round(head.bone_weights * 65535), "u2")
    put("share_start", head.shares.indptr, "i4")
    put("share_index", head.shares.indices, "u2")
    put("share_weight", np.round(head.shares.data * 65535), "u2")
    put("body_triangles", triangles(head.body_quads), "u2")
    for name, tris in zip(LODS, head.lods):
        put(f"triangles_{name}", tris, "u2")
    put("triangles_full", head.full, "u2")
    put("triangles_inside", head.inside_full, "u2")
    # faces: the large ones in 16 bits, the many small ones in 8; as all x, then all y, then all z
    for name, part, kind, most in (("fine", head.modes[:FINE_MODES], "i2", 32767), ("small", head.modes[FINE_MODES:], "i1", 127)):
        scale = np.abs(part).max(axis=(1, 2)) / most
        put(f"faces_{name}_scale", scale, "f4")
        whole = np.round(part / scale[:, None, None]).astype(int).transpose(0, 2, 1)
        if kind == "i2":
            put(f"faces_{name}_low", whole & 255, "u1")
            put(f"faces_{name}_high", whole >> 8, "i1")
        else:
            put(f"faces_{name}", whole, "i1")
    put("eyes", head.eyes, "f4")
    put("eye_faces", head.eye_modes, "f4")
    starts, index, low, high = [0], [], [], []
    for name, d in head.expressions.items():
        rows = np.flatnonzero(np.abs(d).max(axis=1) > EXPRESSION_LEAST)
        whole = np.round(d[rows] / DELTA_STEP).astype(int).T
        index.append(np.diff(rows, prepend=0))
        low.append((whole & 255).ravel())
        high.append((whole >> 8).ravel())
        starts.append(starts[-1] + len(rows))
    put("move_start", starts, "i4")
    put("move_index", np.concatenate(index), "u2")
    put("move_low", np.concatenate(low), "u1")
    put("move_high", np.concatenate(high), "i1")
    put("lid_side", head.lid_side, "u1")
    put("lid_points", head.lid_points, "u2")
    put("lid_index", head.lid_index, "u1")
    put("lid_share", bytes_of(head.lid_share), "u1")
    put("lip_points", head.lip_points, "u2")
    put("lip_index", head.lip_index, "u1")
    put("lip_share", head.lip_share, "f4")
    header = {
        "format": FORMAT, "source": f"ICT Face Model Light, MIT, {ict.COMMIT}", "first": head.first,
        "counts": {"points": len(head.used), "skin": head.skin_count, "faces": MODES, "fine_faces": FINE_MODES}, "move_step": DELTA_STEP,
        "expressions": list(head.expressions), "sections": sections,
    }
    text = json.dumps(header, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    return gzip.compress(struct.pack("<I", len(text)) + text + b"".join(blobs), 9, mtime=0)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--ict", type=Path, required=True)
    here = Path(__file__).resolve().parents[2] / "game" / "body"
    parser.add_argument("--out", type=Path, default=here / "data" / "face.bin")
    args = parser.parse_args()
    head = Head(ict.Ict(args.ict, MODES), Cage(here / "data" / "body.bin"), ict.LANDMARKS)
    raw = pack(head)
    args.out.write_bytes(raw)
    print(f"{args.out.name}: {len(raw) / 1e6:.2f} MB, {len(head.used)} points")


if __name__ == "__main__":
    main()
