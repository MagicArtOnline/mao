"""The skin of the head and everything drawn on it: lids, lashes, brows, lips, the inside of the mouth, ears and neck."""
from __future__ import annotations

import numpy as np

import head
import shape
from express import LOOKS, Look, Sculpt
from glb import Surface
from head import EYE_IN, EYE_OUT, MOUTH_X, lid, mouth_line
from shape import smooth
from tokens import COLOURS, colour, mixed

LEFT_RIGHT = (1, -1)


class Drawn:
    """Pieces told in the front view, gathered into one surface with a shape for every look."""

    def __init__(self, sculpt: Sculpt):
        self.sculpt = sculpt
        self.xy, self.side, self.lift, self.deep, self.rgba, self.tris, self.count = [], [], [], [], [], [], 0

    def add(self, xy, tris, rgba, side=1.0, lift=0.0, deep=0.0) -> None:
        n = len(xy)
        self.xy.append(np.asarray(xy, float))
        self.side.append(np.broadcast_to(np.asarray(side, float), n))
        self.lift.append(np.broadcast_to(np.asarray(lift, float), n))
        self.deep.append(np.broadcast_to(np.asarray(deep, float), n))
        self.rgba.append(np.broadcast_to(np.asarray(rgba, float), (n, 4)))
        self.tris.append(np.asarray(tris) + self.count)
        self.count += n

    def ribbon(self, low: np.ndarray, high: np.ndarray, rgba, **more) -> None:
        """A strip between two lines of the front view, seen from the front."""
        n = len(low)
        i = np.arange(n - 1)
        quads = np.stack([i, i + 1, i + 1 + n, i + n], axis=1)
        if (high - low).sum(axis=0)[1] * (low[-1] - low[0])[0] < 0:
            quads = quads[:, ::-1]
        both = lambda v: np.concatenate([np.broadcast_to(v[0], n), np.broadcast_to(v[1], n)]) if isinstance(v, tuple) else v
        self.add(np.concatenate([low, high]), shape.triangles(quads), rgba, **{k: both(v) for k, v in more.items()})

    def surface(self, material: str, weights) -> Surface:
        xy, side, lift, deep = (np.concatenate(v) for v in (self.xy, self.side, self.lift, self.deep))

        def points(look: Look) -> np.ndarray:
            return self.sculpt.place(xy, side, lift, look) - np.stack([0 * deep, 0 * deep, deep], axis=1)
        rest = points(Look())
        still = np.zeros_like(rest)
        shapes = {name: (points(look) - rest, still) for name, look in LOOKS.items()}
        return Surface(material, rest, self.sculpt.normal(xy), np.concatenate(self.tris), xy, weights(rest), np.concatenate(self.rgba), shapes=shapes)


def skin_colour(p: np.ndarray, lips: bool = True) -> np.ndarray:
    """Painted on: warm cheeks, nose and ears, quiet lips, shade under the jaw and where the hair begins."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    rgb = np.tile(COLOURS["skin"], (len(p), 1))
    ahead = smooth(0.06, 0.10, z)
    blush = 0.42 * np.exp(-((x - 0.041) / 0.017) ** 2 - ((y - 1.669) / 0.012) ** 2) + 0.38 * np.exp(-(x / 0.010) ** 2 - ((y - 1.664) / 0.007) ** 2)
    rgb = mixed(rgb, "blush", blush * ahead)
    if lips:
        line = y - mouth_line(np.clip(x, 0, MOUTH_X))
        lip = np.exp(-(x / 0.0170) ** 4) * (0.55 * np.exp(-((line - 0.0022) / 0.0026) ** 2) + 0.60 * np.exp(-((line + 0.0036) / 0.0036) ** 2))
        rgb = mixed(rgb, "lip", np.clip(lip, 0, 1) * ahead)
        under = 0.30 * np.exp(-(x / 0.0125) ** 4 - ((line + 0.0098) / 0.0022) ** 2)  # the lower lip's shade on the chin
        rgb = mixed(rgb, "line", under * ahead)
    # a shaved beard: a cool breath over jaw, chin and upper lip
    beard = 0.30 * smooth(1.652, 1.640, y - 0.55 * np.maximum(x - 0.030, 0)) * (1 - 0.9 * np.exp(-(x / 0.020) ** 4 - ((y - mouth_line(np.clip(x, 0, MOUTH_X))) / 0.0065) ** 4))
    rgb = mixed(rgb, "beard", beard)
    # under the cheekbone, from the ear towards the corner of the mouth
    under_bone = y - (1.664 - 0.22 * z)
    hollow = smooth(0.010, -0.010, under_bone) * smooth(-0.046, -0.010, under_bone) * smooth(0.118, 0.030, z) * smooth(-0.030, 0.015, z)
    rgb = mixed(rgb, "line", 0.13 * hollow)
    shade = 1 - 0.12 * hollow - 0.55 * smooth(1.600, 1.584, y) * smooth(0.135, 0.11, z) - 0.40 * smooth(1.735, 1.762, y)
    return np.concatenate([rgb, shade[:, None]], axis=1)


def face_surface(face: head.Face, sculpt: Sculpt, weights, step: float = head.STEP) -> Surface:
    d = Drawn(sculpt)
    m = head.HeadMesh(face, step)
    front = m.points[:, 2] > 0.055
    d.add(m.points[:, :2], m.triangles, skin_colour(m.points), side=m.side)
    s = (1 - np.cos(np.linspace(0, np.pi, 19))) / 2
    for sign in LEFT_RIGHT:
        flip = np.array([sign, 1])
        ink, rim = colour("lash"), colour("lid")
        up, low = lid(s, True), lid(s, False)
        d.ribbon(up * flip, up * flip, rim, deep=(0.0, 0.0045))
        d.ribbon(low * flip, low * flip, rim, deep=(0.0045, 0.0))
        # the upper lash: thin at the nose, broad outside, and a little past the corner
        t = np.linspace(0, 1, 26)
        line = lid(np.minimum(t * 1.12, 1), True)
        past = np.maximum(t * 1.12 - 1, 0) / 0.12
        line = line + np.stack([past * 0.0040, past * 0.0002], axis=1)
        thick = (0.0010 + 0.0021 * smooth(0.05, 0.75, t)) * (1 - past ** 1.5)
        lean = np.stack([0.35 * thick, thick], axis=1)
        d.ribbon((line - [0, 0.0004]) * flip, (line + lean) * flip, ink, lift=0.0012)
        # the lower one: only a hint, outside
        t = np.linspace(0.42, 1, 12)
        line = lid(t, False)
        thick = 0.0010 * np.sin(np.pi * np.linspace(0, 1, 12)) ** 0.8
        d.ribbon((line - np.stack([0 * t, thick], axis=1)) * flip, (line + [0, 0.0002]) * flip, colour("lash_soft"), lift=0.0010)
        # the fold over the lid
        t = np.linspace(0.10, 0.96, 16)
        line = lid(t, True) + np.stack([0 * t, 0.0036 + 0.0012 * t], axis=1)
        thick = 0.00055 * np.sin(np.pi * np.linspace(0, 1, 16)) ** 0.6
        d.ribbon((line - np.stack([0 * t, thick], axis=1)) * flip, (line + np.stack([0 * t, thick], axis=1)) * flip, colour("line"), lift=0.0007)
        # the brow
        t = np.linspace(0, 1, 18)
        x = 0.0135 + 0.0440 * t
        y = 1.7092 + 0.0098 * np.sin(np.pi * 0.62 * t) - 0.0048 * t ** 3
        thick = 0.0040 * (smooth(-0.10, 0.10, t) * (1 - t ** 2.6)) + 0.0002
        d.ribbon(np.stack([x, y - thick], axis=1) * flip, np.stack([x, y + thick], axis=1) * flip, colour("brow"), lift=0.0013)
    # the shade under the tip of the nose, drawn
    x = np.linspace(-1, 1, 11)
    low = np.stack([x * 0.0062, 1.6540 + 0.0010 * x ** 2], axis=1)
    d.ribbon(low, low + np.stack([0 * x, 0.0016 * (1 - x ** 2) + 0.0002], axis=1), colour("line"), lift=0.0010)
    # the line of the mouth, and what is behind it
    x = np.linspace(-1, 1, 25) * MOUTH_X * 1.03
    line = np.stack([x, mouth_line(x)], axis=1)
    thick = (0.00035 + 0.00045 * np.abs(x / MOUTH_X) ** 3) * np.sqrt(np.clip(1.02 - np.abs(x / MOUTH_X / 1.03) ** 6, 0, 1))
    thin = np.stack([0 * x, thick], axis=1)
    d.ribbon(line, line + thin * 1.4, colour("mouth_line"), side=1.0, lift=0.0011)
    d.ribbon(line - thin * 0.6, line, colour("mouth_line"), side=-1.0, lift=0.0011)
    x = np.linspace(-1, 1, 21) * MOUTH_X * 0.995
    line = np.stack([x, mouth_line(x)], axis=1)
    for low, high in ((0.0, 0.012), (0.012, 0.030)):
        d.ribbon(line, line, colour("mouth"), side=1.0, deep=(low, high))
        d.ribbon(line, line, colour("mouth"), side=-1.0, deep=(high, low))
    d.ribbon(line, line, colour("mouth"), side=(-1.0, 1.0), deep=0.028)
    x = np.linspace(-1, 1, 15) * MOUTH_X * 0.80
    top = np.stack([x, mouth_line(x) + 0.0030], axis=1)
    d.ribbon(top - [0, 0.0062], top, colour("teeth"), side=1.0, deep=0.0052)
    out = d.surface("skin", weights)
    # the skull is a surface of its own, not of the front view
    n = len(m.points)
    out.points[:n], out.normals[:n] = np.where(front[:, None], out.points[:n], m.points), m.normals
    for name in out.shapes:
        out.shapes[name][0][:n][~front] = 0
    return out


def eye_surface(sculpt: Sculpt, weights) -> Surface:
    """The front of both eyeballs. The iris is drawn by the shader at uv, metres from where it rests; uv2 tells the lid's shade."""
    points, uv, uv2, tris = [], [], [], []
    rows, cols = 7, 24
    a = np.arange(cols) * 2 * np.pi / cols
    r = np.linspace(0, 1, rows + 1)[1:]
    middle = np.array([(EYE_IN + EYE_OUT)[0] / 2 - 0.0006, (EYE_IN + EYE_OUT)[1] / 2 + 0.0027])
    xy = np.concatenate([[[0, 0]], (r[:, None, None] * np.stack([np.cos(a) * 0.0205, np.sin(a) * 0.0160], axis=1)).reshape(-1, 2)]) + middle
    fan = np.stack([np.zeros(cols, int), 1 + np.arange(cols), 1 + (np.arange(cols) + 1) % cols], axis=1)
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(cols), indexing="ij")
    quads = np.stack([i * cols + j, (i + 1) * cols + j, (i + 1) * cols + (j + 1) % cols, i * cols + (j + 1) % cols], axis=-1).reshape(-1, 4) + 1
    faces = np.concatenate([fan, shape.triangles(quads)])
    s = np.clip((xy[:, 0] - EYE_IN[0]) / (EYE_OUT[0] - EYE_IN[0]), 0, 1)
    under = lid(s, True)[:, 1] - xy[:, 1]
    for k, sign in enumerate(LEFT_RIGHT):
        at = xy * [sign, 1]
        points.append(np.concatenate([at, sculpt.on_ball(at)[:, None]], axis=1))
        uv.append((xy - middle) * [sign, 1])
        uv2.append(np.stack([under, np.full(len(xy), float(k))], axis=1))
        tris.append((faces if sign > 0 else faces[:, ::-1]) + k * len(xy))
    p = np.concatenate(points)
    return Surface("eyes", p, sculpt.normal(p[:, :2]), np.concatenate(tris), np.concatenate(uv), weights(p), np.ones((len(p), 4)), np.concatenate(uv2))


def ear_surface(weights) -> Surface:
    """Simple shells: an outer roll, a hollow and a lobe."""
    points, tris, rgba = [], [], []
    rows, cols = 9, 22
    a = np.arange(cols) * 2 * np.pi / cols
    r = np.linspace(0, 1, rows)
    # outline in the side view: z to the front, y up
    tall = np.where(np.sin(a) > 0, 0.0300, 0.0290)
    wide = (0.0150 + 0.0045 * np.sin(a)) * np.where(np.cos(a) > 0, 0.85, 1.0)
    outline = np.stack([np.cos(a) * wide, np.sin(a) * tall], axis=1)
    grid = r[:, None, None] * outline[None]
    height = 0.0075 * np.interp(r, [0, 0.35, 0.60, 0.72, 0.86, 0.96, 1.0], [0.05, 0.15, 0.62, 0.55, 1.0, 0.80, 0.25])
    ahead = smooth(0.2, 0.9, np.cos(a))  # to the front it melts into the cheek
    lobe = smooth(-0.45, -0.95, np.sin(a))
    out = height[:, None] * (1 - 0.80 * ahead[None] * r[:, None]) * (1 - lobe[None]) + lobe[None] * 0.0050
    y, z = grid[..., 1], grid[..., 0]
    stand = 0.0100 * smooth(0.012, -0.018, z)  # the back edge stands off
    x = out + stand
    for sign in LEFT_RIGHT:
        p = np.stack([(0.0715 + x) * sign, 1.6800 + y + 0.10 * z, 0.0360 + z - 0.18 * y], axis=-1).reshape(-1, 3)
        back = np.stack([np.full((1, cols), 0.0640) * sign, 1.6800 + y[-1:] * 0.6, 0.0400 + z[-1:] * 0.5], axis=-1).reshape(-1, 3)
        p = np.concatenate([p, back])
        i, j = np.meshgrid(np.arange(rows), np.arange(cols), indexing="ij")
        q = np.stack([i * cols + j, i * cols + (j + 1) % cols, (i + 1) * cols + (j + 1) % cols, (i + 1) * cols + j], axis=-1).reshape(-1, 4)
        t = shape.triangles(q if sign > 0 else q[:, ::-1])
        deep = np.interp(np.concatenate([np.repeat(r, cols), np.full(cols, 1.0)]), [0, 0.4, 0.62, 0.74, 0.88, 1], [0.25, 0.4, 0.95, 0.6, 1, 1])
        rgb = mixed(np.tile(COLOURS["skin"], (len(p), 1)), "blush", 0.45 * np.ones(len(p)))
        tris.append(t + sum(map(len, points)))
        points.append(p)
        rgba.append(np.concatenate([rgb, deep[:, None]], axis=1))
    p, t = np.concatenate(points), np.concatenate(tris)
    return Surface("skin", p, shape.normals(p, t), t, np.zeros((len(p), 2)), weights(p), np.concatenate(rgba))


def neck_surface(weights) -> Surface:
    rows, cols = 9, 26
    a = np.arange(cols) * 2 * np.pi / cols
    v = np.linspace(0, 1, rows)
    y = 1.478 + v * (1.640 - 1.478)
    middle = np.interp(v, [0, 0.5, 1], [-0.006, 0.012, 0.032])
    wide = np.interp(v, [0, 0.2, 0.45, 0.8, 1], [0.090, 0.069, 0.0605, 0.0595, 0.058])
    deep = np.interp(v, [0, 0.2, 0.45, 0.8, 1], [0.070, 0.062, 0.0585, 0.059, 0.060])
    x, z = np.sin(a)[None] * wide[:, None], np.cos(a)[None] * deep[:, None] + middle[:, None]
    # the two strings from behind the ears to the pit of the throat
    string = 0.0030 * np.exp(-((np.abs(np.arctan2(np.sin(a), np.cos(a)))[None] - np.interp(v, [0, 1], [0.18, 1.35])[:, None]) / 0.20) ** 2) * smooth(1.05, 0.6, v)[:, None]
    grow = 1 + string / 0.055
    p = np.stack([x * grow, np.repeat(y[:, None], cols, 1), (z - middle[:, None]) * grow + middle[:, None]], axis=-1).reshape(-1, 3)
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(cols), indexing="ij")
    q = np.stack([i * cols + j, i * cols + (j + 1) % cols, (i + 1) * cols + (j + 1) % cols, (i + 1) * cols + j], axis=-1).reshape(-1, 4)
    t = shape.triangles(q)
    rgb = np.tile(COLOURS["skin"], (len(p), 1))
    shade = 1 - 0.75 * smooth(1.530, 1.578, p[:, 1])
    return Surface("skin", p, shape.normals(p, t), t, np.zeros((len(p), 2)), weights(p), np.concatenate([rgb, shade[:, None]], axis=1))
