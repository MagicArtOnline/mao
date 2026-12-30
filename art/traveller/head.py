"""The traveller's head as a drawn surface: side view, back and width are curves over the height, and the features lie on them.

Everything on the face is told in the front view (x to his left, y up, metres in the world), and `Face.at` puts it on the head.
"""
from __future__ import annotations

import numpy as np
from scipy.interpolate import PchipInterpolator, interp1d
from scipy.spatial import Delaunay, cKDTree

from shape import smooth

# height, front, back, half width, how square the front is
SLICES = np.array([
    (1.5822, 0.1300, 0.1080, 0.0080, 2.0),
    (1.5835, 0.1355, 0.0980, 0.0200, 2.0),
    (1.5880, 0.1405, 0.0830, 0.0285, 2.05),
    (1.5970, 0.1430, 0.0620, 0.0372, 1.95),
    (1.6090, 0.1418, 0.0330, 0.0480, 1.90),
    (1.6225, 0.1425, 0.0020, 0.0566, 1.88),
    (1.6400, 0.1450, -0.0300, 0.0634, 1.98),
    (1.6600, 0.1465, -0.0520, 0.0692, 2.28),
    (1.6800, 0.1455, -0.0660, 0.0730, 2.45),
    (1.7000, 0.1440, -0.0730, 0.0760, 2.55),
    (1.7220, 0.1470, -0.0760, 0.0770, 2.5),
    (1.7450, 0.1450, -0.0730, 0.0765, 2.4),
    (1.7700, 0.1330, -0.0630, 0.0720, 2.3),
    (1.7900, 0.1130, -0.0470, 0.0615, 2.2),
    (1.8050, 0.0830, -0.0230, 0.0430, 2.1),
    (1.8110, 0.0580, 0.0010, 0.0240, 2.0),
    (1.8125, 0.0380, 0.0200, 0.0060, 2.0),
])
MIDDLE = 0.052  # where the head is widest, from its front
NOSE = [(1.6480, 0.0, 0.0130), (1.6525, 0.0030, 0.0120), (1.6565, 0.0100, 0.0104), (1.6605, 0.0188, 0.0082), (1.6640, 0.0192, 0.0074), (1.6700, 0.0162, 0.0068), (1.6780, 0.0126, 0.0064), (1.6880, 0.0092, 0.0066),
        (1.7000, 0.0060, 0.0078), (1.7120, 0.0030, 0.0100), (1.7250, 0.0, 0.0120)]
# the left eye: corners, and how far the lids stand above and below the line between them
EYE_IN, EYE_OUT, LID_UP, LID_DOWN = np.array([0.0160, 1.6905]), np.array([0.0525, 1.6945]), 0.0108, 0.0060
EYE_BALL = 0.0500
MOUTH_Y, MOUTH_X, MOUTH_SMILE = 1.6230, 0.0220, 0.0016
STEP = 0.0066  # metres between points on plain skin


def lid(share: np.ndarray, upper: bool) -> np.ndarray:
    """The edge of the left eye's lid, 0 at the nose .. 1 outside."""
    s = np.asarray(share, float)
    line = EYE_IN + (EYE_OUT - EYE_IN) * s[..., None]
    if upper:
        rise = LID_UP * np.sin(np.pi * s ** 0.88) ** 0.72
    else:
        rise = -LID_DOWN * np.sin(np.pi * s ** 1.18) ** 0.85
    return line + np.stack([0 * s, rise], axis=-1)


def mouth_line(x: np.ndarray) -> np.ndarray:
    x = np.asarray(x, float)
    return MOUTH_Y + MOUTH_SMILE * (np.abs(x) / MOUTH_X) ** 2 - 0.0008 * np.exp(-(x / 0.004) ** 2)


class Face:
    def __init__(self):
        t = np.linspace(0, 1, len(SLICES))
        self.slices = PchipInterpolator(t, SLICES)
        fine = np.linspace(0, 1, 2001)
        rows = self.slices(fine)
        self.row_of = interp1d(rows[:, 0], fine, bounds_error=False, fill_value=(0, 1))
        self.nose = PchipInterpolator([k[0] for k in NOSE], [k[1:] for k in NOSE])

    def slice(self, t: np.ndarray, a: np.ndarray, bare: bool = False) -> np.ndarray:
        """A place on the head: t from the chin 0 to the crown 1, a around it, 0 in front, a quarter turn at his left ear."""
        y, front, back, wide, square = np.moveaxis(self.slices(np.clip(t, 0, 1)), -1, 0)
        middle = np.minimum(front - 0.55 * (front - back), MIDDLE)
        ahead = np.cos(a) >= 0
        n = np.where(ahead, square, 2.1)
        c, s = np.abs(np.cos(a)) ** (2 / n), np.sign(np.sin(a)) * np.abs(np.sin(a)) ** (2 / n)
        x = wide * s
        z = np.where(ahead, middle + (front - middle) * c, middle - (middle - back) * c)
        p = np.stack([x, y, z], axis=-1)
        return p if bare else self.features(p, smooth(0.02, 0.09, z))

    def features(self, p: np.ndarray, ahead: np.ndarray) -> np.ndarray:
        x, y, z = np.moveaxis(p, -1, 0)
        size, wide = np.moveaxis(self.nose(np.clip(y, NOSE[0][0], NOSE[-1][0])), -1, 0)
        out = size * np.exp(-np.abs(x / wide) ** 2.0)
        # wings of the nose
        out += 0.0032 * np.exp(-((np.abs(x) - 0.0088) / 0.0042) ** 2 - ((y - 1.6590) / 0.0050) ** 2)
        # the eyes lie in shallow hollows, deepest beside the nose; the brow stands over them, the cheek below them
        out -= 0.0060 * np.exp(-((np.abs(x) - 0.0200) / 0.0110) ** 2 - ((y - 1.6980) / 0.0100) ** 2)
        out -= 0.0022 * np.exp(-((np.abs(x) - 0.0400) / 0.0170) ** 2 - ((y - 1.6970) / 0.0110) ** 2)
        out += 0.0018 * np.exp(-((np.abs(x) - 0.0360) / 0.0200) ** 2 - ((y - 1.7170) / 0.0080) ** 2)
        out += 0.0015 * np.exp(-((np.abs(x) - 0.0420) / 0.0170) ** 2 - ((y - 1.6720) / 0.0130) ** 2)
        # the cheekbone, the hollow under it that runs to the corner of the mouth, and the chin
        off = np.abs(x)
        out += 0.0026 * np.exp(-((off - 0.0500) / 0.0150) ** 2 - ((y - 1.6750) / 0.0100) ** 2) - 0.0034 * np.exp(-((off - 0.0440) / 0.0140) ** 2 - ((y - 1.6430) / 0.0130) ** 2)
        out += 0.0022 * np.exp(-(x / 0.0170) ** 2 - ((y - 1.5970) / 0.0075) ** 2)
        aside = 0.0022 * np.exp(-((y - 1.6770) / 0.0120) ** 2) - 0.0026 * np.exp(-((y - 1.6440) / 0.0140) ** 2) + 0.0010 * np.exp(-((y - 1.6130) / 0.0090) ** 2)
        aside = np.sign(x) * aside * smooth(0.050, 0.062, off + 0.6 * np.maximum(1.66 - y, 0))
        # lips: hardly more than a line, a soft edge above and a fuller one below
        line = y - mouth_line(np.clip(x, -MOUTH_X, MOUTH_X))
        across = np.exp(-(np.abs(x) / 0.0165) ** 3.0)
        out += across * (0.0024 * np.exp(-((line - 0.0042) / 0.0030) ** 2) + 0.0032 * np.exp(-((line + 0.0048) / 0.0036) ** 2) - 0.0016 * np.exp(-(line / 0.0014) ** 2))
        out -= 0.0022 * np.exp(-(x / 0.0130) ** 2 - ((y - 1.6125) / 0.0045) ** 2)
        return p + np.stack([aside * ahead, 0 * x, out * ahead], axis=-1)

    def chart(self, xy: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Front view to (t, a)."""
        t = self.row_of(xy[..., 1])
        wide, square = self.slices(t)[..., 3], self.slices(t)[..., 4]
        s = np.clip(np.abs(xy[..., 0]) / np.maximum(wide, 1e-6), 0, 0.99999) ** (square / 2)
        return t, np.sign(xy[..., 0]) * np.arcsin(s)

    def at(self, xy: np.ndarray, bare: bool = False) -> np.ndarray:
        return self.slice(*self.chart(np.asarray(xy, float)), bare)

    def normal(self, t: np.ndarray, a: np.ndarray, bare: bool = True, step: float = 0.012) -> np.ndarray:
        """Of the drawn surface; bare leaves the small features out, which is what the light falls on."""
        up = self.slice(np.minimum(t + step, 1), a, bare) - self.slice(np.maximum(t - step, 0), a, bare)
        round_ = self.slice(t, a + step * 3, bare) - self.slice(t, a - step * 3, bare)
        n = np.cross(up, round_)
        n = -n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        middle = self.slices(t)[..., 0:3]
        away = self.slice(t, a, True) - np.stack([0 * t, 1.70 + 0 * t, 0.045 + 0 * t], axis=-1)
        n = np.where((n * away).sum(axis=-1, keepdims=True) < 0, -n, n)
        if not bare:
            return n
        # mostly those of an egg, so that the line between light and shade is one calm curve
        egg = away / np.array([0.075, 0.118, 0.100]) ** 2
        n = n * 0.30 + egg / np.linalg.norm(egg, axis=-1, keepdims=True) * 0.70
        return n / np.linalg.norm(n, axis=-1, keepdims=True)

    def skin_normal(self, t: np.ndarray, a: np.ndarray) -> np.ndarray:
        """What the light falls on: the calm egg, and of the features only the nose, the cheekbone and the jaw."""
        p = self.slice(t, a)
        x, y = np.abs(p[:, 0]), p[:, 1]
        nose = 0.62 * np.exp(-(x / 0.0150) ** 4) * smooth(1.644, 1.654, y) * smooth(1.712, 1.690, y) * (p[:, 2] > 0.08)
        calm, true = self.normal(t, a), self.normal(t, a, False, 0.004)
        cheek = 0.40 * smooth(0.024, 0.042, x) * smooth(1.592, 1.606, y) * smooth(1.700, 1.684, y) * smooth(-0.005, 0.030, p[:, 2])
        n = calm + (true - calm) * nose[:, None] + (self.normal(t, a, False) - calm) * cheek[:, None]
        return n / np.linalg.norm(n, axis=-1, keepdims=True)


def eye_rings() -> tuple[np.ndarray, np.ndarray]:
    """The lid's edge as a closed line, and loops round it: rings x points x 2."""
    s = (1 - np.cos(np.linspace(0, np.pi, 19))) / 2
    line = np.concatenate([lid(s, True), lid(s[::-1][1:-1], False)])
    middle = (EYE_IN + EYE_OUT) / 2
    way = line - middle
    out = way / np.array([1.0, 0.45]) ** 2
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    return line, np.array([line + out * d for d in (0.0, 0.0013, 0.0030, 0.0055, 0.0090)])


def mouth_rings() -> tuple[np.ndarray, np.ndarray]:
    x = -MOUTH_X * np.cos(np.linspace(0, np.pi, 41))
    line = np.stack([x, mouth_line(x)], axis=1)
    rings = []
    for d in (0.0014, 0.0032, 0.0056, 0.0090):
        a = np.linspace(0, 2 * np.pi, 36, endpoint=False)
        rx = (MOUTH_X + d * 0.9) * np.cos(a)
        rings.append(np.stack([rx, mouth_line(np.clip(rx, -MOUTH_X, MOUTH_X)) + d * np.sin(a) * (1.0 + 0.25 * (np.sin(a) < 0))], axis=1))
    return line, np.array(rings)


def inside(points: np.ndarray, line: np.ndarray) -> np.ndarray:
    a, b = line, np.roll(line, -1, axis=0)
    x, y = points[:, 0:1], points[:, 1:2]
    cross = (a[:, 1] > y) != (b[:, 1] > y)
    at = (b[:, 0] - a[:, 0]) * (y - a[:, 1]) / np.where(b[:, 1] == a[:, 1], 1e-12, b[:, 1] - a[:, 1]) + a[:, 0]
    return (cross & (x < at)).sum(axis=1) % 2 == 1


class HeadMesh:
    """Points on the head with what each of them is: its place in the front view, on which side of the mouth, on which lid."""

    def __init__(self, face: Face, step: float = STEP):
        self.face = face
        fine = np.linspace(0, 1, 800)
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self._outline(fine), axis=0), axis=1))])
        edge, eyes = eye_rings()
        slit, mouth = mouth_rings()
        rings = [r for r in eyes] + [r * [-1, 1] for r in eyes]
        ridge = np.stack(np.meshgrid([-0.0072, -0.0036, 0.0, 0.0036, 0.0072], np.arange(1.6500, 1.6900, 0.0036)), axis=-1).reshape(-1, 2)
        fixed = np.concatenate([*rings, slit, *mouth, ridge] if step == STEP else [*rings, slit, *mouth])
        ft, fa = face.chart(fixed)
        spots, rows = [], int(along[-1] / step)
        for i in range(rows + 1):
            t = np.interp(i / rows * along[-1], along, fine)
            line = face.slice(np.full(400, t), np.linspace(-np.pi, np.pi, 400), True)
            run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
            count = max(int(run[-1] / step / 2) * 2, 8)
            at = (np.arange(count + 1) + (0.5 if i % 2 else 0)) / count * run[-1]
            a = np.interp(at[at <= run[-1] + 1e-9], run, np.linspace(-np.pi, np.pi, 400))
            if i % 2:
                a = np.concatenate([[-np.pi], a, [np.pi]])
            spots.append(np.stack([np.full(len(a), t), a], axis=1))
        spots = np.concatenate(spots)
        p, q = face.slice(*spots.T, True), face.slice(ft, fa, True)
        free = cKDTree(q).query(p)[0] > step * 0.62
        front = p[:, 2] > 0.06
        for ring in (eyes[-1], eyes[-1] * [-1, 1], mouth[-1]):
            free &= ~(front & inside(p[:, :2], ring))
        chart = np.concatenate([np.stack([ft, fa], axis=1), spots[free]])
        flat = np.stack([chart[:, 1] * 0.075, np.interp(chart[:, 0], fine, along)], axis=1)
        tris = Delaunay(flat).simplices
        xyz = face.slice(*chart.T, True)
        middle = xyz[tris].mean(axis=1)
        hole = np.zeros(len(tris), bool)
        for sign in (1, -1):
            hole |= (middle[:, 2] > 0.06) & inside(middle[:, :2], edge * [sign, 1])
        c = flat[tris]
        area = np.abs((c[:, 1, 0] - c[:, 0, 0]) * (c[:, 2, 1] - c[:, 0, 1]) - (c[:, 1, 1] - c[:, 0, 1]) * (c[:, 2, 0] - c[:, 0, 0]))
        tris = tris[~hole & (area > 1e-10)]
        # the mouth is a cut: its lower side gets points of its own
        first = sum(len(r) for r in rings)
        cut = np.arange(first + 1, first + len(slit) - 1)
        over = xyz[:, 1] - mouth_line(np.clip(xyz[:, 0], -MOUTH_X, MOUTH_X))
        over[first:first + len(slit)] = 0
        below = (over[tris].sum(axis=1) < 0) & (xyz[tris].mean(axis=1)[:, 2] > 0.06)
        fresh = np.arange(len(chart))
        fresh[cut] = len(chart) + np.arange(len(cut))
        tris[below] = fresh[tris[below]]
        self.chart = np.concatenate([chart, chart[cut]])
        self.upper_lip, self.lower_lip = np.concatenate([[first], cut, [first + len(slit) - 1]]), np.concatenate([[first], fresh[cut], [first + len(slit) - 1]])
        self.edges = [np.arange(len(edge)), np.arange(len(edge)) + len(eyes) * len(edge)]
        self.points = face.slice(*self.chart.T)
        n = np.cross(self.points[tris[:, 1]] - self.points[tris[:, 0]], self.points[tris[:, 2]] - self.points[tris[:, 0]])
        light = face.skin_normal(*self.chart.T)
        turned = (n * light[tris].mean(axis=1)).sum(axis=1) < 0
        tris[turned] = tris[turned][:, ::-1]
        # what lies under the hair is left out
        y, z = self.points[tris].mean(axis=1)[:, 1:].T
        tris = tris[~(((z < -0.015) & (y > 1.672)) | ((y > 1.775) & (z < 0.07)) | (y > 1.812))]
        self.triangles, self.normals = tris, light
        self.side = np.ones(len(self.chart))  # -1 below the mouth's line
        x, y = self.points[:, 0], self.points[:, 1]
        self.side[(y < mouth_line(np.clip(x, -MOUTH_X, MOUTH_X))) & (self.points[:, 2] > 0.06)] = -1
        self.side[self.lower_lip[1:-1]] = -1
        self.side[self.upper_lip] = 1

    def _outline(self, t: np.ndarray) -> np.ndarray:
        return self.face.slice(t, np.full(len(t), 0.6), True)
