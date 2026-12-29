"""The average left hand seen flat from its back and from its palm: knuckles, nails, tendons, a few veins, and the lines of the palm.
The right hand is its mirror. Lengths are metres.

One picture of three fields, one above the other: the back, the palm, and the back of the thumb, which lies askew. Red: relief (0.5 = even), green: blood, blue: how much palm, alpha: nail, brightest where it
has grown past the finger."""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np
from scipy.ndimage import gaussian_filter

from noise import space_noise
from paint import bow
from surface import Baked, smooth, unit

WIDE, HIGH = 768, 448
FROM, TO, HALF = -0.05, 0.18, 0.072  # along the hand from the wrist, and to each side; also in shaders/skin.gdshader
FINGERS = {"index": 2, "middle": 3, "ring": 4, "pinky": 5, "thumb": 1}


@dataclass
class Frame:
    """A flat way of looking at the hand: the middle, the way along, the way across, and towards the viewer."""
    origin: np.ndarray
    along: np.ndarray
    across: np.ndarray
    out: np.ndarray

    def flat(self, p):
        d = p - self.origin
        return d @ self.along, d @ self.across


def frame(origin, end, towards) -> Frame:
    along = unit(end - origin)
    across = unit(towards - along * (towards @ along))
    out = np.cross(across, along)
    return Frame(origin, along, across, out)


class Hand:
    def __init__(self):
        body = Baked("body.bin")
        points = body.read("reference").reshape(-1, 3).astype(float)
        self.joint = dict(zip(body.header["joints"], points[body.header["joint_first"]:]))
        wrist = self.joint["hand_l"]
        self.back = frame(wrist, self.joint["middle_01_l"], self.joint["index_01_l"] - self.joint["pinky_01_l"])
        triangles = body.read("skin_triangles").reshape(-1, 3).astype(int)
        near = (points[:, 0] > 0.37) & (self.back.flat(points)[0] > FROM - 0.02)
        self.triangles = triangles[near[triangles].all(axis=1)]
        self.points, self.normals = points, np.zeros_like(points)
        c = points[self.triangles]
        flat = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
        for k in range(3):
            np.add.at(self.normals, self.triangles[:, k], flat)
        self.normals = unit(self.normals)
        used = np.unique(self.triangles)
        paint = body.read("paint").reshape(-1, 4)
        self.nails = used[(used < len(paint))]
        self.nails = self.nails[paint[self.nails, 1] > 127]

        top = unit(self.normals[self.nail_of("thumb")].mean(axis=0))
        start, end = self.joint["thumb_01_l"], self.joint["tip:l-finger-1-4"]
        self.thumb = frame(start, end, np.cross(end - start, top))

    def nail_of(self, name):
        end = (self.joint[f"tip:l-finger-{FINGERS[name]}-4"] + self.joint[f"{name}_03_l"]) / 2
        return self.nails[np.linalg.norm(self.points[self.nails] - end, axis=1) < 0.018]

    def seen(self, view: Frame, side: float):
        """Place and normal of the skin under every pixel, from the front (1) or from behind (-1)."""
        a, c = view.flat(self.points)
        u, v = (a - FROM) / (TO - FROM) * WIDE - 0.5, (0.5 - c / HALF / 2) * HIGH - 0.5
        height = (self.points - view.origin) @ view.out * side
        depth, place, normal = np.full((HIGH, WIDE), -9.0), np.zeros((HIGH, WIDE, 3)), np.zeros((HIGH, WIDE, 3))
        for t in self.triangles:
            tu, tv = u[t], v[t]
            area = (tu[1] - tu[0]) * (tv[2] - tv[0]) - (tu[2] - tu[0]) * (tv[1] - tv[0])
            x0, x1, y0, y1 = max(0, int(np.ceil(tu.min()))), min(WIDE - 1, int(tu.max())), max(0, int(np.ceil(tv.min()))), min(HIGH - 1, int(tv.max()))
            if x1 < x0 or y1 < y0 or abs(area) < 1e-9:
                continue
            x, y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            p = ((tu[1] - x) * (tv[2] - y) - (tu[2] - x) * (tv[1] - y)) / area
            q = ((tu[2] - x) * (tv[0] - y) - (tu[0] - x) * (tv[2] - y)) / area
            inside = (p >= -1e-6) & (q >= -1e-6) & (p + q <= 1 + 1e-6)
            x, y, w = x[inside], y[inside], np.stack([p[inside], q[inside], 1 - p[inside] - q[inside]], axis=1)
            d = w @ height[t]
            top = d > depth[y, x]
            depth[y[top], x[top]] = d[top]
            place[y[top], x[top]], normal[y[top], x[top]] = w[top] @ self.points[t], w[top] @ self.normals[t]
        return place, unit(normal), depth > -9


def ridge(far, wide):
    return np.exp(-(far / wide) ** 2)


def line_far(a, c, points):
    """Distance from every pixel to a smooth line on the flat hand, and how far along it lies (0..1)."""
    line, best, at = bow(points, 32), np.full(a.shape, 9.0), np.zeros(a.shape)
    for i in range(len(line) - 1):
        s, d = line[i], line[i + 1] - line[i]
        t = np.clip(((a - s[0]) * d[0] + (c - s[1]) * d[1]) / (d @ d), 0, 1)
        far = np.hypot(a - s[0] - d[0] * t, c - s[1] - d[1] * t)
        at, best = np.where(far < best, (i + t) / (len(line) - 1), at), np.minimum(best, far)
    return best, at


VEINS = [
    [(0.080, 0.012), (0.060, 0.007), (0.040, 0.013), (0.010, 0.006), (-0.045, 0.009)],
    [(0.070, -0.027), (0.050, -0.019), (0.022, -0.016), (-0.045, -0.008)],
    [(0.078, -0.010), (0.062, -0.012), (0.048, -0.018)],
    [(0.044, -0.017), (0.040, -0.004), (0.034, 0.011)],
]
PALM_LINES = [
    [(0.078, 0.038), (0.068, 0.019), (0.044, 0.006), (0.012, 0.004)],
    [(0.076, 0.037), (0.066, 0.012), (0.055, -0.012), (0.044, -0.028)],
    [(0.070, -0.040), (0.078, -0.018), (0.086, 0.002), (0.095, 0.014)],
]


class Finger:
    def __init__(self, hand: Hand, name: str):
        self.name, self.size = name, 0.8 if name == "pinky" else 1.0
        self.joints = np.array([hand.joint[f"{name}_0{k}_l"] for k in (1, 2, 3)] + [hand.joint[f"tip:l-finger-{FINGERS[name]}-4"]])
        self.length = np.linalg.norm(np.diff(self.joints, axis=0), axis=1)
        self.starts = np.concatenate([[0], np.cumsum(self.length)])
        self.nail = hand.nail_of(name)
        self.up = unit(hand.normals[self.nail].mean(axis=0))

    def place(self, q):
        """Nearest piece of the finger: distance, metres along from the knuckle, and the angle round it from the middle of its back."""
        far, on, turn = np.full(q.shape[:-1], 9.0), np.zeros(q.shape[:-1]), np.zeros(q.shape[:-1])
        for k in range(3):
            d = (self.joints[k + 1] - self.joints[k]) / self.length[k]
            t = (q - self.joints[k]) @ d
            held = np.clip(t, -0.02 if k == 0 else 0, self.length[k] + (0.02 if k == 2 else 0))
            out = q - self.joints[k] - held[..., None] * d
            r = np.linalg.norm(out, axis=-1)
            over = unit(self.up - d * (self.up @ d))
            angle = np.arctan2(out @ np.cross(d, over), out @ over)
            closer = r < far
            far, on, turn = np.where(closer, r, far), np.where(closer, self.starts[k] + t, on), np.where(closer, angle, turn)
        return far, on, turn


def field(hand: Hand, view: Frame, side: float) -> np.ndarray:
    p, n, here = hand.seen(view, side)
    a, c = view.flat(p)
    wander, sway = space_noise(p, 260, 3) - 0.5, space_noise(p, 70, 4) - 0.5
    relief, blood, nail = np.zeros(a.shape), 0.10 * np.ones(a.shape), np.zeros(a.shape)
    palm = 1 - smooth(-0.45, 0.05, n @ hand.back.out)
    fingers = [Finger(hand, name) for name in FINGERS]
    places = [f.place(p) for f in fingers]
    nearest = np.min([far for far, _, _ in places], axis=0)
    for f, (far, on, turn) in zip(fingers, places):
        name, starts, size, own = f.name, f.starts, f.size, f.nail
        finger = (far <= nearest) * (smooth(0.012, 0.026, on) if name == "thumb" else smooth(0.010, 0.022, on))
        palm += finger * (smooth(1.35, 2.0, np.abs(turn)) - palm)
        around = turn * 0.0078
        upper, under = np.exp(-(turn / 0.85) ** 2), np.exp(-((np.abs(turn) - np.pi) / 1.1) ** 2)
        size = 0.8 if name == "pinky" else 1.0
        # the middle joint folds in small ovals, the last one in fine lines
        for joint, rows, depth in ((1, (-4.6, -2.5, -0.8, 1.0, 2.7, 4.6), 0.55), (2, (-2.0, -0.5, 1.1), 0.36)):
            if name == "thumb" and joint == 1:
                continue
            for i, row in enumerate(rows):
                bend = row * 1e-3 * size * (1 - 0.55 * (around / 0.0085) ** 2) + wander * 0.0016
                relief -= finger * upper * depth * (0.65 + 0.35 * ((i * 7) % 3) / 2) * ridge(on - starts[joint] - bend, 0.00042)
            relief += finger * upper * 0.35 * ridge(on - starts[joint], 0.0055 * size)
            blood += finger * upper * (0.55 if joint == 1 else 0.38) * ridge(on - starts[joint], 0.0070 * size)
            for shift in (-0.0009, 0.0011):
                relief -= finger * under * 0.55 * ridge(on - starts[joint] - shift + wander * 0.0012, 0.0004)
        blood += finger * 0.42 * smooth(starts[3] - 0.018, starts[3], on)
        if view is hand.back and side > 0 and name != "thumb":
            top = f.joints[0] + view.out * 0.010
            knuckle = np.linalg.norm(p - top, axis=-1)
            relief += 0.75 * ridge(knuckle, 0.0075 * size)
            blood += 0.50 * ridge(knuckle, 0.0100 * size)
            for row in (-0.0042, -0.0016, 0.0012, 0.0040):
                relief -= 0.16 * ridge(knuckle, 0.0085) * ridge(on - row - wander * 0.0022, 0.0005)
            ka, kc = view.flat(f.joints[0])
            cord, t = line_far(a, c, [(0.010, kc * 0.30), (ka * 0.5, kc * 0.62), (ka - 0.004, kc)])
            relief += 0.42 * ridge(cord, 0.0021) * smooth(0.10, 0.75, t)
        # the nail: a plate with a round base, held in a fold of skin
        _, own_on, own_turn = f.place(hand.points[own])
        low, high, half = own_on.min() - 0.0002, own_on.max() + 0.0010, min(np.abs(own_turn).max() * 0.0078, 0.0062 * size + (0.0012 if name == "thumb" else 0))
        middle, tall = (low + high) / 2, (high - low) / 2
        corner = half * 0.62
        dx, dy = np.abs(around) - half + corner, np.abs(on - middle) - tall + corner
        edge = np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - corner
        plate = finger * (1 - smooth(-0.00025, 0.00025, edge))
        base = 1 - smooth(middle, high, on)
        relief += finger * (-0.75 * ridge(edge, 0.00042) + 0.42 * base * ridge(edge - 0.0011, 0.0008)) + plate * 0.10
        grown = smooth(high - 0.0017, high - 0.0010, on + 0.18 * np.abs(around))
        moon = 1 - smooth(-0.0004, 0.0004, np.hypot(around, (on - low) * 1.0) - 0.0030 * size)
        blood = np.where(plate > 0.5, 0.42 - 0.40 * moon, blood + 0.22 * finger * ridge(edge - 0.0008, 0.0010))
        nail = np.maximum(nail, plate * (0.6 + 0.4 * grown))
    if view is hand.back and side > 0:
        for i, vein in enumerate(VEINS):
            far, t = line_far(a, c + sway * 0.007 + wander * 0.001, vein)
            shape = ridge(far, 0.0018) * smooth(0, 0.25, t) * (1 if i < 2 else 1 - smooth(0.7, 1, t))
            relief += 0.42 * shape
            blood -= 0.10 * shape
    elif side < 0:
        for line in PALM_LINES:
            far, t = line_far(a + wander * 0.0025, c + wander * 0.002, line)
            relief -= 0.75 * ridge(far, 0.0006) * smooth(0, 0.12, t) * (1 - smooth(0.65, 1, t))
        blood += 0.25 * palm * (0.5 + sway)
    palm = gaussian_filter(palm, 2)
    hand_only = smooth(FROM, FROM + 0.02, hand.back.flat(p)[0]) * here
    if view is hand.thumb:
        here = here & (places[list(FINGERS).index("thumb")][0] <= nearest + 0.004)
    result = np.stack([0.5 + 0.5 * relief * hand_only, blood * hand_only, palm * hand_only, nail * hand_only], axis=2)
    # carry the values a little past the outline, so that its edge takes nothing from outside
    for _ in range(6):
        empty = ~here
        total, count = np.zeros_like(result), np.zeros(here.shape)
        for step, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
            moved = np.roll(here, step, axis)
            total += np.roll(result, step, axis) * moved[..., None]
            count += moved
        fill = empty & (count > 0)
        result[fill] = total[fill] / count[fill][:, None]
        here = here | fill
    return result


def picture() -> np.ndarray:
    hand = Hand()
    return np.concatenate([field(hand, hand.back, 1.0), field(hand, hand.back, -1.0), field(hand, hand.thumb, 1.0)])
