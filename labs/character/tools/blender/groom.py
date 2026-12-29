"""Grows hair on the average head and turns it into strips. A strip is a line of points with a width and a direction across;
the game puts the strand picture on it (tiles.py) and fits it to the shaped head (model/HairFit.cs)."""
from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from head import SKULL, Head, smooth, unit

FLAT, ARCH, TUBE = 0, 1, 2
STAYS, SHORTENS, RIDES, LEADS = 0, 1, 2, 3  # what the length slider does to a strip; see StripCut in model/HairData.cs
JAW_BACK = 0.02  # skin in front of this that faces down is the jaw's underside, behind it the nape
DOWN, BACK = np.array([0, -1.0, 0]), np.array([0, 0, -1.0])


@dataclass
class Strip:
    points: np.ndarray  # n x 3
    side: np.ndarray  # n x 3, unit, across the strip
    width: np.ndarray  # n, metres
    tile: str
    shape: int
    seed: float
    rank: int = 1  # 0 is kept longest when hair gets simpler with distance
    cut: int = SHORTENS
    light: np.ndarray = field(default_factory=lambda: np.ones(0))


@dataclass
class Lock:
    """A strip to be: its path and the arguments of Groom.strip. Groom.lay draws locks together before it makes strips of them."""
    path: np.ndarray
    count: int
    width: float
    tile: str
    shape: int = ARCH
    rank: int = 1
    roll: float = 0.0
    root: float = 0.7
    tip: float = 0.8
    early: float = 1.0


class Groom:
    """One style in the making."""

    def __init__(self, head: Head, seed: int):
        self.head, self.rng, self.strips = head, np.random.default_rng(seed), []
        self.cut = SHORTENS  # given to every new strip

    # --- growing -----------------------------------------------------------------------------------------------------

    def grow(self, root, normal, length: float, flow, lift, hold: float = 0.6, turn: float = 0.5, step: float = 0.007,
             stop=None, guard=None) -> np.ndarray:
        """Walks from a root. flow(p, t) is the wished direction, lift(t) the wished distance from the skin, hold how
        strongly hair that floats is drawn back to it, stop(p) ends the walk, guard(p) may move a point (out of the face)."""
        count = max(3, int(length / step))
        p, way = root + normal * 0.0006, unit(flow(root, 0.0) + normal * 0.25)
        path = [p]
        for k in range(1, count + 1):
            t = k / count
            way = unit(way * (1 - turn) + unit(flow(p, t)) * turn)
            q = p + way * step
            if guard is not None:
                q = guard(q)
            at, n, far = self.head.near(q)
            if n[1] < -0.45 and at[2] > JAW_BACK:  # below the jaw hair hangs free
                n, far = unit(np.array([q[0], 0.0, q[2] - 0.03])), max(far, 0.02)
            want = max(0.0008, lift(t))
            if far < want:
                q = q + n * (want - far) if far > -0.02 else at + n * want
            elif hold > 0 and far < 0.06:
                q = q - n * (far - want) * hold * smooth(0.66, 0.75, q[1])
            way = unit(q - p)
            p = q
            path.append(p)
            if stop is not None and stop(p):
                break
        return self.relax(np.array(path), lift)

    def relax(self, path: np.ndarray, lift) -> np.ndarray:
        """Smooths a walk and keeps it out of the skin."""
        for _ in range(3):
            path[1:-1] = 0.25 * path[:-2] + 0.5 * path[1:-1] + 0.25 * path[2:]
        for i in range(1, len(path)):
            at, n, far = self.head.near(path[i])
            if n[1] < -0.45 and at[2] > JAW_BACK:
                continue
            low = max(0.0008, 0.7 * lift(i / (len(path) - 1)))
            if far < low:
                path[i] = path[i] + n * (low - far)
        return path

    def lay(self, locks: list[Lock], clumps: int, together: float) -> None:
        """Makes strips of all locks. Towards their tips they draw to one of `clumps` leaders near them, by the share `together`."""
        fine = np.array([self.resample(k.path, 28) for k in locks])
        ask = np.concatenate([fine[:, 9], fine[:, 18], 0.6 * fine[:, 27]], axis=1)
        chosen = [int(self.rng.integers(len(locks)))]
        far = np.linalg.norm(ask - ask[chosen[0]], axis=1)
        while len(chosen) < min(clumps, len(locks)):
            chosen.append(int(far.argmax()))
            far = np.minimum(far, np.linalg.norm(ask - ask[chosen[-1]], axis=1))
        share = smooth(0.10, 0.85, np.linspace(0, 1, 28))[:, None] * together
        for k, line, a in zip(locks, fine, ask):
            leader = fine[chosen[int(np.linalg.norm(ask[chosen] - a, axis=1).argmin())]]
            path = line + (leader - line) * share * self.rng.uniform(0.6, 1.2)
            for i in range(3, len(path)):
                at, n, off = self.head.near(path[i])
                if off < 0.002 and not (n[1] < -0.45 and at[2] > JAW_BACK):
                    path[i] += n * (0.002 - off)
            self.strip(path, k.count, k.width, k.tile, k.shape, k.rank, k.roll, k.root, k.tip, k.early)

    @staticmethod
    def resample(path: np.ndarray, count: int, early: float = 1.0) -> np.ndarray:
        """`count` points along a path; early > 1 puts more of them near the root."""
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        at = np.linspace(0, 1, count) ** early * run[-1]
        return np.stack([np.interp(at, run, path[:, k]) for k in range(3)], axis=1)

    def strip(self, path: np.ndarray, count: int, width: float, tile: str, shape: int = ARCH, rank: int = 1, roll: float = 0.0,
              root: float = 0.7, tip: float = 0.8, early: float = 1.0) -> Strip:
        """Lays a strip along a path, flat on the head, turned by `roll` around its own length."""
        p = self.resample(path, count, early)
        self.clear_between(p)
        way = unit(np.gradient(p, axis=0))
        out = np.array([self.outward(q) for q in p])
        if count > 3:
            out[1:-1] = unit(out[:-2] + 2 * out[1:-1] + out[2:])
        side = unit(np.cross(way, out))
        up = np.cross(side, way)
        side = side * np.cos(roll) + up * np.sin(roll)
        t = np.linspace(0, 1, count)
        profile = (root + (1 - root) * smooth(0, 0.25, t)) * (1 - (1 - tip) * smooth(0.55, 1, t))
        s = Strip(p, side, width * profile, tile, shape, float(self.rng.random()), rank, self.cut)
        self.strips.append(s)
        return s

    def clear_between(self, p: np.ndarray, least: float = 0.0009) -> None:
        """Raises points where the straight line between two of them would cut into the round head."""
        for _ in range(2):
            for i in range(len(p) - 1):
                at, n, far = self.head.near((p[i] + p[i + 1]) / 2)
                if far < least and not (n[1] < -0.45 and at[2] > JAW_BACK):
                    for k in (i, i + 1):
                        p[k] += n * (least - far) * (0.6 if k == 0 else 1.0)

    def outward(self, p: np.ndarray) -> np.ndarray:
        """Away from the head: the skin's own direction near it, away from the skull's middle further out."""
        _, n, far = self.head.near(p)
        d = p - SKULL
        d[1] *= smooth(-0.10, 0.0, d[1])
        mix = smooth(0.002, 0.02, far) * 0.6
        return unit(n * (1 - mix) + unit(d) * mix)

    # --- light -------------------------------------------------------------------------------------------------------

    def shade(self, reach: float = 0.035, rays: int = 28) -> None:
        """How open every strip point is to the sky, with all strips and the head in the way: gives hair its depth."""
        points, faces = [], []
        for s in self.strips:
            wide = s.width[:, None] * 0.5 * (0.6 if s.shape != TUBE else 0.9)
            first = len(points)
            points += list(s.points - s.side * wide) + list(s.points + s.side * wide)
            n = len(s.points)
            faces += [(first + i, first + i + 1, first + n + i + 1, first + n + i) for i in range(n - 1)]
        tree = BVHTree.FromPolygons([Vector(p) for p in points], faces)
        ways = unit(np.random.default_rng(5).normal(size=(rays, 3)))
        for s in self.strips:
            s.light = np.ones(len(s.points))
            for i, p in enumerate(s.points):
                out = self.outward(p)
                shut = 0.0
                for w in ways:
                    w = unit(w * 0.95 + out)
                    hit = tree.ray_cast(Vector(p + out * 0.0022), Vector(w), reach)
                    if hit[0] is None:
                        hit = self.head.tree.ray_cast(Vector(p + out * 0.0022), Vector(w), reach)
                    if hit[0] is not None:
                        shut += 1 - 0.7 * hit[3] / reach
                s.light[i] = 1 - shut / rays
        self._even_long()
        self._even_short()

    def _even_long(self, reach: float = 0.009) -> None:
        """Takes half of the difference away between neighbouring strips: a bright one over a black one looks cut out of paper."""
        long = [s for s in self.strips if len(s.points) > 3 and s.shape != TUBE]
        if not long:
            return
        at, own = np.concatenate([s.points for s in long]), np.concatenate([s.light for s in long])
        first = 0
        for s in long:
            far = ((s.points[:, None] - at[None]) ** 2).sum(axis=2)
            w = np.exp(-far / reach ** 2)
            around = (w @ own) / w.sum(axis=1)
            s.light = 0.28 + 0.72 * (0.4 * own[first:first + len(s.points)] + 0.6 * around)  # light also comes through hair
            first += len(s.points)

    def _even_short(self, reach: float = 0.007) -> None:
        """Short hair is one surface, not single leaves: a card takes the light of its neighbourhood, darker at the root."""
        short = [s for s in self.strips if len(s.points) <= 3]
        if not short:
            return
        at, own = np.array([s.points.mean(axis=0) for s in short]), np.array([s.light.mean() for s in short])
        for s, p in zip(short, at):
            w = np.exp(-((at - p) ** 2).sum(axis=1) / reach ** 2)
            low, root = (0.62, 1.0) if "coils" in s.tile else (0.85, 1.0) if s.tile == "baby" else (0.45, 0.92)
            s.light = (low + (1 - low) * (w @ own) / w.sum()) * np.linspace(root, 1.0, len(s.points))

    @property
    def triangles(self) -> int:
        return sum((len(s.points) - 1) * {FLAT: 2, ARCH: 4, TUBE: 10}[s.shape] for s in self.strips)
