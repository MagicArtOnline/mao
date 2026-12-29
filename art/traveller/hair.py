"""Hair as sculpted locks: each a tapered body along a curve over the head, with a rounded top and a sharp side, few and large."""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np
from scipy.interpolate import PchipInterpolator

import shape
from glb import Surface, joined
from shape import smooth
from tokens import COLOURS, mixed

MIDDLE = np.array([0.0, 1.715, 0.036])  # of the skull, seen from its hair
SKULL = np.array([0.081, 0.104, 0.112])  # half sizes, a little outside the skin
COLS = 8
detail = 1.0  # of the level that is being made


@dataclass
class Lock:
    """Places along it as (turn, height, stand): degrees about the head with 0 in front and +90 at his left ear, degrees over the level
    of the ears, and how far it stands off the skull in centimetres. Below the skull's edge it hangs freely (`free`, metres)."""
    way: list[tuple[float, float, float]]
    wide: float  # metres
    thick: float
    free: list[tuple[float, float, float]] = ()
    steps: int = 14
    tip: float = 1.6  # how late it narrows
    bone: str = ""  # of a chain that swings; else the head
    tint: float = 0.0


def on_skull(turn, height, stand) -> np.ndarray:
    a, b = np.radians(turn), np.radians(height)
    way = np.stack([np.cos(b) * np.sin(a), np.sin(b), np.cos(b) * np.cos(a)], axis=-1)
    return MIDDLE + way * SKULL + way * np.asarray(stand)[..., None] * 0.01


def curve(points: np.ndarray, steps: int) -> np.ndarray:
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    fine = PchipInterpolator(run, points)(np.linspace(0, run[-1], 200))
    for _ in range(30):
        fine[1:-1] = fine[1:-1] * 0.5 + (fine[:-2] + fine[2:]) * 0.25
    return PchipInterpolator(np.linspace(0, 1, 200), fine)(np.linspace(0, 1, steps))


def lock_mesh(k: Lock) -> tuple[np.ndarray, ...]:
    places = [on_skull(*w) for w in k.way] + [np.array(p, float) for p in k.free]
    steps = max(round(k.steps * 0.85 * detail), 4)
    path = curve(np.array(places), steps)
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    out = (path - MIDDLE) / SKULL ** 2
    out[:, 1] *= smooth(1.60, 1.72, path[:, 1])
    out -= way * (out * way).sum(axis=1, keepdims=True)
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    side = np.cross(way, out)
    v = np.linspace(0, 1, steps)
    full = (0.50 + 0.50 * smooth(0, 0.35, v)) * (1 - v ** (k.tip * 2)) ** 0.85
    full[-1] = 0.0
    # the section: a broad rounded top with one ridge, a flat underside
    cols = COLS if detail > 0.4 else 5
    a = np.linspace(0, 2 * np.pi, cols, endpoint=False)
    u = np.cos(a)
    h = np.where(np.sin(a) >= 0, 1.0, -0.30) * np.abs(np.sin(a))
    p = path[:, None] + side[:, None] * (u * k.wide / 2)[None, :, None] * full[:, None, None] + out[:, None] * (h * k.thick)[None, :, None] * full[:, None, None] ** 0.8
    # the light falls on it as on the whole head, bent a little by each lock
    ball = (p - MIDDLE) / SKULL ** 2
    ball /= np.linalg.norm(ball, axis=-1, keepdims=True)
    own = side[:, None] * u[None, :, None] + out[:, None] * np.where(h > 0, h + 0.25, -0.6)[None, :, None]
    own /= np.linalg.norm(own, axis=-1, keepdims=True)
    n = own * 0.42 + ball * 0.58 * np.where(h > -0.1, 1, 0)[None, :, None]
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    i, j = np.meshgrid(np.arange(steps - 1), np.arange(cols), indexing="ij")
    q = np.stack([i * cols + j, i * cols + (j + 1) % cols, (i + 1) * cols + (j + 1) % cols, (i + 1) * cols + j], axis=-1).reshape(-1, 4)
    uv = np.stack(np.broadcast_arrays(u[None] * 0.5 + 0.5, v[:, None]), axis=-1)
    return p, n, shape.triangles(q[:, ::-1]), uv, np.broadcast_to(np.where(h >= 0, 1.0, 0.0)[None], p.shape[:2]), v


def surface(locks: list[Lock], weights) -> Surface:
    parts = []
    for number, k in enumerate(locks):
        p, n, t, uv, top, v = lock_mesh(k)
        flat = p.reshape(-1, 3)
        rgb = np.tile(COLOURS["hair"], (len(flat), 1))
        ends = np.repeat(smooth(0.45, 1.0, v), len(p[0]))
        rgb = mixed(rgb, "hair_tip", ends * 0.8)
        rgb = mixed(rgb, "hair_dark", np.repeat(smooth(0.22, 0.0, v), len(p[0])) * 0.55)
        rgb *= 1 + k.tint + 0.05 * np.sin(number * 2.4)
        rgb[top.ravel() == 0] *= 1.5  # the underside is always turned from the light and must not go black
        shade = np.where(top.ravel() > 0, 1.0, 0.85)
        parts.append(Surface("hair", flat, n.reshape(-1, 3), t, uv.reshape(-1, 2), weights(k, flat, np.repeat(v, len(p[0]))), np.concatenate([np.clip(rgb, 0, 1), shade[:, None]], axis=1),
                             np.full((len(flat), 2), (number * 0.618) % 1)))
    return joined(parts)


def cap(weights) -> Surface:
    """What is under the locks: a plain shell, so that no skin shows between them. Light, for it lies in the shadow of the locks."""
    rows, cols = 8, 24
    a = np.arange(cols) * 360 / cols
    v = np.linspace(0, 1, rows)
    # where hair begins, by the turn about the head: high over the brow, down behind the ears
    low = np.interp(np.abs((a + 180) % 360 - 180), [0, 40, 70, 88, 105, 180], [44, 38, 10, 4, -30, -50])
    height = 90 + (low[None] - 90) * v[:, None]
    p = on_skull(np.repeat(a[None], rows, 0), height, np.full((rows, cols), 0.45) - 0.80 * v[:, None] ** 5)
    n = (p - MIDDLE) / SKULL ** 2
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(cols), indexing="ij")
    q = np.stack([i * cols + j, (i + 1) * cols + j, (i + 1) * cols + (j + 1) % cols, i * cols + (j + 1) % cols], axis=-1).reshape(-1, 4)
    flat = p.reshape(-1, 3)
    rgba = np.tile([*(1.15 * COLOURS["hair_tip"]), 1.0], (len(flat), 1))
    uv = np.tile([0.5, 0.0], (len(flat), 1))
    return Surface("hair", flat, n.reshape(-1, 3), shape.triangles(q), uv, weights(None, flat, np.zeros(len(flat))), rgba, uv * 0)


def style() -> list[Lock]:
    """Swept from a parting over his left brow: layers with free ends at the sides and the back, and one thin tail from the nape."""
    out = []

    def add(way, wide, thick=0.016, tip=1.3, steps=15, bone="", free=(), **more):
        out.append(Lock(way, wide, thick, list(free), steps, tip, bone, 0.045 * (-1) ** len(out), **more))
    # nape: the lowest layer, short, ends free over the collar
    for t in (128, 150, 172, 194, 216, 236):
        out_ = (t - 180) * 0.14
        add([(t, 26, 0.6), (t, 0, 0.8), (t + out_ * 0.5, -26, 0.9), (t + out_, -50, 1.9)], 0.046, 0.015)
    # behind the ears
    for sign in (1, -1):
        add([(sign * 80, 48, 0.8), (sign * 104, 24, 1.3), (sign * 116, -4, 1.2), (sign * 116, -34, 1.9)], 0.050)
        add([(sign * 70, 50, 0.9), (sign * 92, 28, 1.7), (sign * 108, 8, 1.7), (sign * 122, -14, 2.8)], 0.050, 0.017)
    # the back: from the whorl down, longer in the middle, every end a little off the head
    for i, (t, low) in enumerate(((112, 0), (136, -12), (160, -20), (184, -26), (208, -18), (232, -10), (252, 2))):
        turn = (t - 180) * 0.10
        add([(t * 0.9 + 18, 84, 0.9), (t, 60, 2.1), (t + turn * 0.4, 28, 2.3), (t + turn, low + 8, 2.0), (t + turn * 2.2, low - 12, 3.3)], 0.058, 0.019, 1.4, 17)
    # over the ears, swept back
    for sign in (1, -1):
        add([(sign * 30 + 8, 66, 1.2), (sign * 58, 52, 2.4), (sign * 86, 32, 2.4), (sign * 112, 14, 2.4), (sign * 134, 2, 3.9)], 0.056, 0.018, 1.4, 17)
        add([(sign * 40 + 8, 60, 1.0), (sign * 62, 38, 2.1), (sign * 82, 16, 2.0), (sign * 100, 0, 2.6)], 0.046, 0.015)
        # in front of the ear
        add([(sign * 44 + 6, 58, 0.9), (sign * 62, 36, 1.8), (sign * 70, 8, 1.5), (sign * 71, -14, 1.2), (sign * 66, -36, 1.5)], 0.032, 0.012, 1.2)
    # the crown: volume
    for t in (-150, -96, 72, 128, 178):
        add([(20, 62, 1.0), (t * 0.55 + 10, 80, 3.0), (t, 66, 3.3), (t * 1.04, 44, 3.0), (t * 1.08, 26, 3.6)], 0.066, 0.020, 1.5, 16)
    # the fringe: to his right the long sweep, to his left the short one
    root = (22, 60, 1.0)
    add([root, (-4, 70, 3.2), (-44, 58, 3.5), (-66, 34, 2.9), (-76, 10, 2.6), (-84, -8, 3.5)], 0.056, 0.018, 1.5, 17)
    add([root, (34, 70, 2.7), (58, 56, 3.1), (72, 32, 2.6), (80, 10, 2.5), (90, -6, 3.3)], 0.052, 0.018, 1.5, 17)
    add([root, (2, 66, 3.2), (-28, 52, 3.4), (-48, 28, 2.7), (-56, 4, 2.1), (-54, -16, 1.9)], 0.044, 0.016, 1.3, 16)
    add([root, (6, 62, 3.0), (-14, 48, 3.3), (-30, 27, 2.7), (-37, 8, 2.1), (-34, -5, 2.0)], 0.044, 0.016, 1.2, 16)
    add([root, (12, 59, 2.8), (-2, 45, 3.1), (-12, 27, 2.6), (-14, 12, 2.1), (-9, 2, 2.0)], 0.036, 0.014, 1.1, 15)
    add([root, (30, 62, 2.5), (44, 48, 2.9), (55, 26, 2.4), (59, 4, 1.9), (56, -14, 1.8)], 0.042, 0.016, 1.3, 16)
    add([root, (27, 59, 2.4), (32, 45, 2.7), (40, 27, 2.3), (43, 12, 1.9), (38, 1, 1.9)], 0.034, 0.014, 1.1, 15)
    add([root, (14, 62, 2.7), (8, 50, 2.9), (2, 34, 2.6), (6, 20, 2.3)], 0.060, 0.014, 1.2, 15)
    add([root, (24, 62, 2.6), (24, 50, 2.8), (24, 36, 2.5), (20, 24, 2.3)], 0.056, 0.014, 1.2, 15)
    # two loose strands
    add([(18, 58, 1.6), (16, 50, 3.4), (10, 34, 3.4), (4, 22, 3.6)], 0.012, 0.006, 1.2, 12)
    add([(12, 70, 2.8), (2, 86, 4.4), (-120, 80, 5.6), (-140, 70, 5.4)], 0.013, 0.006, 1.2, 12)
    # the tail
    for x, long, stand in ((0.0, 0.190, 0.010), (0.007, 0.165, 0.002), (-0.007, 0.155, 0.004)):
        top = np.array([x * 0.5, 1.632, -0.058])
        add([], 0.024, 0.013, 1.2, 14, "hair", [top, top + [x, -0.028, -0.026 - stand], top + [x * 1.5, -long * 0.55, -0.030 - stand], top + [x * 0.6, -long, -0.020 - stand * 1.6]])
    return out
