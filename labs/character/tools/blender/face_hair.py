"""Beards, moustaches and brows. Names are the options of the record (Schema)."""
from __future__ import annotations

import numpy as np

from groom import ARCH, FLAT, STAYS, Groom
from head import beard, smooth, unit

LIP_LINE = 0.6605


# --- beards ----------------------------------------------------------------------------------------------------------


def on_lip(p) -> np.ndarray:
    return (p[:, 1] > LIP_LINE + 0.004) & (np.abs(p[:, 0]) < 0.034)


def beard_flow(q, t=0.0) -> np.ndarray:
    """Down everywhere; on the upper lip outwards from the middle; on the cheeks a little to the front."""
    side = np.sign(q[0]) * smooth(0.0, 0.004, abs(q[0]))
    if q[1] > LIP_LINE + 0.002 and abs(q[0]) < 0.034 and q[2] > 0.10:
        return np.array([side * (0.65 + 14 * abs(q[0])), -0.9, 0.1])
    return np.array([side * 0.10, -1.0, 0.10])


def short_growth(g: Groom, count: int, length: float, keep=None, width: float = 0.011, lift: float = 0.0016, seed: int = 101, rank: int = 1, tile: str = "beard") -> None:
    where = lambda p: (beard(p) > 0.30) & ((p[:, 1] < 0.6815) | (np.abs(p[:, 0]) > 0.010)) & (keep(p) if keep else True)
    for p, n in zip(*g.head.spread(g.head.beard_triangles, count, seed, where)):
        edge = float(smooth(0.25, 0.95, beard(p)))
        off = g.rng.normal(0, 0.22, 3)
        size = length * (0.5 + 0.5 * edge) * g.rng.uniform(0.8, 1.2) * (0.75 if on_lip(p[None])[0] else 1)
        path = g.grow(p, n, size, lambda q, t: beard_flow(q) + off, lambda t: 0.0005 + lift * edge * t, hold=0.6, step=size / 4)
        g.strip(path, 3, width * (0.40 + 0.60 * edge) * g.rng.uniform(0.85, 1.15), tile, FLAT, rank, g.rng.normal(0, 0.2), root=0.95, tip=0.85)


def long_growth(g: Groom, count: int, length: float, keep, seed: int = 120, together: float = 0.25, wide: float = 1.0, shape: int = ARCH) -> None:
    """Locks that leave jaw and chin, fall free and draw together to a point below the chin."""
    for p, n in zip(*g.head.spread(g.head.beard_triangles, count, seed, lambda p: (beard(p) > 0.45) & ~on_lip(p) & keep(p))):
        front = float(smooth(0.050, 0.110, p[2]))
        size = length * (0.35 + 0.65 * front) * g.rng.uniform(0.8, 1.15)
        off, chance = g.rng.normal(0, 0.06, 3), g.rng.random()

        def flow(q, t, p=p, off=off):
            return np.array([-q[0] / 0.05 * together * smooth(0.1, 0.8, t), -1.0, 0.55 * (1 - t) ** 2 - 0.10 * t]) + off

        path = g.grow(p, n, size, flow, lambda t: 0.001 + 0.010 * smooth(0, 0.4, t) * (0.5 + chance), hold=0.0, step=0.005)
        tile = ("dense", "wavy", "wavy wisp")[min(2, int(chance * 3))]
        g.strip(path, 6, (0.017, 0.014, 0.008)[min(2, int(chance * 3))] * wide, tile, shape, int(chance * 3), g.rng.normal(0, 0.2), root=0.8, tip=0.6)


def moustache(g: Groom, length: float, width: float = 0.012, count: int = 60) -> None:
    for p, n in zip(*g.head.spread(g.head.beard_triangles, count, 140, lambda p: (beard(p) > 0.3) & on_lip(p) & (p[:, 1] < 0.6815) & (np.abs(p[:, 0]) < 0.033))):
        side = 1.0 if p[0] > 0 else -1.0
        off = g.rng.normal(0, 0.08, 3)
        reach = length * (0.6 + 0.4 * g.rng.random())

        def flow(q, t, side=side, off=off):
            round_ = smooth(0.020, 0.032, abs(q[0]))  # past the corner of the mouth it turns down
            return np.array([side * (1.0 - 0.75 * round_), -0.35 - 0.85 * round_, -0.25 * (1 - round_)]) + off

        path = g.grow(p, n, reach, flow, lambda t: 0.0008 + 0.0038 * smooth(0, 0.5, t), hold=0.5, step=0.003)
        g.strip(path, 5, width * g.rng.uniform(0.7, 1.1), "middle" if g.rng.random() < 0.6 else "wisp", ARCH, 1, g.rng.normal(0, 0.15), root=0.8, tip=0.5)


def short_beard(g: Groom) -> None:
    short_growth(g, 1250, 0.009, width=0.009)
    short_growth(g, 650, 0.011, width=0.009, seed=102, lift=0.0032, rank=2)


def full_beard(g: Groom) -> None:
    short_growth(g, 1100, 0.012, width=0.009, lift=0.004)
    long_growth(g, 340, 0.040, lambda p: p[:, 1] < 0.690, wide=0.62, shape=FLAT)
    moustache(g, 0.030)


def long_beard(g: Groom) -> None:
    short_growth(g, 950, 0.012, width=0.009, lift=0.004)
    long_growth(g, 190, 0.125, lambda p: p[:, 1] < 0.680, together=0.35)
    moustache(g, 0.046)


CHIN = lambda p: (np.abs(p[:, 0]) < 0.0285) & (p[:, 2] > 0.085)
JAW_LINE = lambda p: ~on_lip(p) & (p[:, 1] < 0.632 + 1.05 * np.maximum(0, np.abs(p[:, 0]) - 0.022))


def goatee(g: Groom) -> None:
    short_growth(g, 520, 0.011, CHIN, lift=0.003)
    long_growth(g, 105, 0.038, lambda p: (np.abs(p[:, 0]) < 0.018) & (p[:, 1] < 0.640), together=0.6, wide=0.62, shape=FLAT)


def moustache_only(g: Groom) -> None:
    short_growth(g, 170, 0.009, on_lip, lift=0.002)
    moustache(g, 0.020)


def long_moustache(g: Groom) -> None:
    short_growth(g, 170, 0.010, on_lip, lift=0.002)
    moustache(g, 0.062, 0.010, 80)


def chin_strap(g: Groom) -> None:
    short_growth(g, 700, 0.011, JAW_LINE, lift=0.0028)


def sideburns(g: Groom) -> None:
    short_growth(g, 480, 0.013, lambda p: (np.abs(p[:, 0]) > 0.046) & (p[:, 1] > 0.640), lift=0.0035)


# --- brows -----------------------------------------------------------------------------------------------------------


def brow(g: Groom, rise: float = 0.0068, peak: float = 0.64, fall: float = 0.002, thick: float = 0.0034, thin: float = 0.0011, count: int = 84, length: float = 0.0080,
         drop: float = 0.0, wild: float = 0.10) -> None:
    """Cards of a few hairs each along a bow. At the nose the hairs stand up; further out the upper ones lie down and the lower ones up."""
    g.cut = STAYS
    for side in (1, -1):
        for i in range(count):
            t = (i + 0.5) / count + g.rng.normal(0, 0.008)
            t = float(np.clip(t, 0, 1))
            bow = np.sin(np.pi * 0.5 * t / peak) if t < peak else np.cos(np.pi * 0.5 * (t - peak) / (1 - peak) * 0.8)
            y = 0.7440 + drop + rise * bow - fall * t
            half = (thick + (thin - thick) * t ** 1.5) * smooth(-0.16, 0.22, t)
            row = g.rng.uniform(-0.8, 0.8)  # from the lower to the upper hairs
            x = 0.0125 + 0.0425 * t
            hit = g.head.tree.ray_cast((side * x, y + row * half, 0.30), (0, 0, -1))
            p, n = np.array(hit[0]), np.array(hit[1])
            stand = 1 - smooth(0.0, 0.42, t)
            slope = 0.9 * (rise * np.cos(np.pi * 0.5 * t / peak) / 0.03 if t < peak else -0.45 * (t - peak) / (1 - peak))
            way = np.array([side * (1 - 0.72 * stand), slope + 0.78 * stand - 0.12 * row * (1 - stand), 0]) + np.append(g.rng.normal(0, wild, 2), 0)
            way = unit(way - n * (way @ n))
            size = length * (1 - 0.30 * t) * g.rng.uniform(0.85, 1.15) * (0.75 + 0.25 * smooth(0, 0.15, t))
            line = np.array([p + way * size * (s - 0.35) for s in (0, 0.5, 1.0)])
            for k in range(3):
                at, m, far = g.head.near(line[k])
                line[k] = at + m * (0.0005 + 0.0007 * k)
            g.strip(line, 3, (0.0040 + 0.6 * half) * g.rng.uniform(0.9, 1.1), "brow", FLAT, 1, 0, root=1, tip=0.8)


BEARD = [("short beard", short_beard), ("full beard", full_beard), ("long beard", long_beard), ("goatee", goatee), ("moustache", moustache_only),
         ("long moustache", long_moustache), ("chin strap", chin_strap), ("sideburns", sideburns)]
BROW = [
    ("natural", brow),
    ("straight", lambda g: brow(g, rise=0.0030, fall=0.0002, drop=0.002)),
    ("arched", lambda g: brow(g, rise=0.0125, peak=0.68, fall=0.0050, thick=0.0030, drop=-0.001)),
    ("rounded", lambda g: brow(g, rise=0.0105, peak=0.50, fall=0.0070, thick=0.0030)),
    ("bushy", lambda g: brow(g, thick=0.0052, thin=0.0024, count=110, length=0.0105, wild=0.24)),
    ("fine", lambda g: brow(g, rise=0.0095, peak=0.62, thick=0.0018, thin=0.0007, count=66, length=0.0066, wild=0.06)),
]
