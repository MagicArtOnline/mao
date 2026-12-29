"""What a face does: every part of it is told in the front view, so one movement carries skin, lids, lashes, brows and lips together."""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

import head
from head import EYE_IN, EYE_OUT, MOUTH_X, lid, mouth_line
from shape import smooth


@dataclass(frozen=True)
class Look:
    blink: float = 0  # 1 closed
    lower: float = 0  # the lower lid rises
    open_eye: float = 0  # the upper lid rises
    open: float = 0  # the mouth, metres
    jaw: float = 0  # degrees
    wide: float = 0  # the corners go apart, metres
    smile: float = 0  # and up, metres
    lips: float = 0  # forward, metres
    show: float = 0  # the upper lip rises, metres
    brow_in: float = 0  # metres
    brow_out: float = 0
    knit: float = 0  # the brows go together, metres


LOOKS = {
    "blink": Look(blink=1),
    "happy": Look(lower=0.42, blink=0.12, wide=0.0045, smile=0.0042, open=0.0050, jaw=2.0, show=0.0008, brow_in=0.0015, brow_out=0.0020),
    "focused": Look(blink=0.20, lower=0.22, brow_in=-0.0042, brow_out=0.0008, knit=0.0022, wide=-0.0010, smile=-0.0004),
    "surprised": Look(open_eye=0.0020, brow_in=0.0062, brow_out=0.0055, open=0.0090, jaw=5.0, wide=-0.0055, lips=0.0010),
    "hurt": Look(blink=0.48, lower=0.45, brow_in=0.0030, brow_out=-0.0030, knit=0.0040, open=0.0045, jaw=1.5, wide=0.0030, smile=-0.0026, show=0.0016),
    "effort": Look(blink=0.32, lower=0.42, brow_in=-0.0052, brow_out=0.0010, knit=0.0032, open=0.0046, jaw=0.8, wide=0.0040, smile=-0.0010, show=0.0022),
    "aa": Look(open=0.0120, jaw=6.5, wide=-0.0015),
    "ih": Look(open=0.0052, jaw=2.5, wide=0.0025, show=0.0006),
    "ou": Look(open=0.0042, jaw=2.0, wide=-0.0105, lips=0.0040),
    "ee": Look(open=0.0042, jaw=1.2, wide=0.0050, show=0.0010, smile=0.0008),
    "oh": Look(open=0.0095, jaw=4.5, wide=-0.0080, lips=0.0030),
    "mm": Look(open=-0.0008, wide=0.0008, lips=-0.0006),
}
JAW_AT = np.array([1.655, 0.030])  # y, z of the hinge


def hump(x: np.ndarray, middle: float, width: float) -> np.ndarray:
    return np.exp(-((x - middle) / width) ** 2)


def lids_moved(share: np.ndarray, look: Look) -> tuple[np.ndarray, np.ndarray]:
    """How far the upper and the lower lid's edge move at each share of the eye."""
    s = np.clip(share, 0, 1)
    gap = lid(s, True)[..., 1] - lid(s, False)[..., 1]
    low = gap * (0.45 * look.lower + 0.12 * look.blink)
    high = -(gap * 0.88) * look.blink + look.open_eye * np.sin(np.pi * s) ** 0.7
    return np.maximum(high, low - gap), low


def moved(xy: np.ndarray, side: np.ndarray, look: Look) -> np.ndarray:
    out = xy.copy()
    x, y = np.abs(xy[:, 0]), xy[:, 1]
    sign = np.where(xy[:, 0] < 0, -1.0, 1.0)
    # eyes
    s = (x - EYE_IN[0]) / (EYE_OUT[0] - EYE_IN[0])
    beside = np.exp(-(np.maximum(np.maximum(-s, s - 1), 0) / 0.22) ** 2)
    high, low = lids_moved(s, look)
    up, down = lid(np.clip(s, 0, 1), True)[:, 1], lid(np.clip(s, 0, 1), False)[:, 1]
    middle = (up + down) / 2
    dy = np.where(y >= middle, high * np.where(y > up, 1 - smooth(0.0, 0.0125, y - up), 1), low * np.where(y < down, 1 - smooth(0.0, 0.0130, down - y), 1)) * beside
    # brows, and the skin that goes with them
    near = hump(y, 1.7165, 0.0130) * smooth(1.7060, 1.7130, y) * smooth(0.075, 0.060, x)
    outer = smooth(0.018, 0.050, x)
    dy += near * (look.brow_in * (1 - outer) + look.brow_out * outer)
    dx = -near * (1 - outer) * look.knit
    # mouth
    line = y - mouth_line(np.clip(x, 0, MOUTH_X))
    open_ = np.clip(1 - (x / MOUTH_X) ** 2, 0, 1) ** 0.6
    drop = np.where(side < 0, -look.open * 0.72 * (1 - 0.75 * smooth(0.004, 0.024, -line)), (look.open * 0.28 + look.show) * (1 - smooth(0.001, 0.016, line)))
    dy += np.where(np.abs(line) < 0.03, open_ * drop, 0)
    corner = hump(x, MOUTH_X, 0.0120) * hump(line, 0.0, 0.0125)
    dy += corner * look.smile + 0.35 * look.smile * hump(x, 0.036, 0.014) * hump(y, 1.645, 0.015)
    pull = np.clip(x / MOUTH_X, 0, 1.0) * np.exp(-(np.maximum(x - MOUTH_X, 0) / 0.012) ** 2) * hump(line, 0.0, 0.0140)
    dx += pull * look.wide
    out[:, 0] += sign * dx
    out[:, 1] += dy
    return out


class Sculpt:
    """Puts places of the front view on the head as a look has it."""

    def __init__(self, face: head.Face):
        self.face = face
        s = np.linspace(0, 1, 15)
        rim = np.concatenate([face.at(lid(s, True)), face.at(lid(s, False))]) - [0, 0, 0.0016]
        r = head.EYE_BALL
        m = np.concatenate([2 * rim, np.ones((len(rim), 1))], axis=1)
        way = np.linalg.lstsq(m, (rim ** 2).sum(axis=1), rcond=None)[0][:3] - rim.mean(axis=0)
        way = np.array([way[0], 0.0, way[2]]) / np.hypot(way[0], way[2]) * (1 if way[2] < 0 else -1)
        middle = rim.mean(axis=0) + way * r
        # deep enough that no lid's edge is under it
        for _ in range(60):
            short = r - np.linalg.norm(rim - middle, axis=1)
            middle += way * short.max() * 0.5
        self.ball = middle

    def on_ball(self, xy: np.ndarray) -> np.ndarray:
        """The front of the eyeball."""
        sign = np.where(xy[:, 0] < 0, -1, 1)
        d = xy - np.stack([sign * self.ball[0], np.full(len(xy), self.ball[1])], axis=1)
        return self.ball[2] + np.sqrt(np.maximum(head.EYE_BALL ** 2 - (d ** 2).sum(axis=1), 0))

    def place(self, xy: np.ndarray, side: np.ndarray, lift: np.ndarray, look: Look = Look()) -> np.ndarray:
        at = moved(xy, side, look)
        p = self.face.at(at)
        x, y = np.abs(at[:, 0]), at[:, 1]
        eye = smooth(0.012, 0.0155, x) * smooth(0.057, 0.053, x) * smooth(1.6785, 1.6835, y) * smooth(1.7140, 1.7095, y)
        p[:, 2] = np.where(eye > 0, np.maximum(p[:, 2], (self.on_ball(at) + 0.0007) * eye + p[:, 2] * (1 - eye)), p[:, 2])
        p[:, 2] += look.lips * hump(x, 0, 0.016) * hump(y, head.MOUTH_Y, 0.012)
        p += self.normal(at) * lift[:, None]
        return self.jaw(p, xy, side, look)

    def normal(self, xy: np.ndarray) -> np.ndarray:
        return self.face.normal(*self.face.chart(xy))

    def jaw(self, p: np.ndarray, xy: np.ndarray, side: np.ndarray, look: Look) -> np.ndarray:
        line = xy[:, 1] - mouth_line(np.clip(xy[:, 0], -MOUTH_X, MOUTH_X))
        beside = smooth(MOUTH_X * 0.75, MOUTH_X * 1.9, np.abs(xy[:, 0]))
        below = np.where(side < 0, 1.0, 0.0) * (1 - beside) + smooth(0.012, -0.018, line) * beside
        w = np.radians(look.jaw) * below * smooth(0.005, 0.07, p[:, 2])
        y, z = p[:, 1] - JAW_AT[0], p[:, 2] - JAW_AT[1]
        return np.stack([p[:, 0], JAW_AT[0] + y * np.cos(w) - z * np.sin(w), JAW_AT[1] + y * np.sin(w) + z * np.cos(w)], axis=1)
