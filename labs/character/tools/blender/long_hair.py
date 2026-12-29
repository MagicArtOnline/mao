"""Loose hair from a bob to long: it falls from a parting, draws together in locks and rests on neck, chest and back."""
from __future__ import annotations

import numpy as np

from flows import edge_row, face_guard, fan, front_of, hairline, rooted
from groom import ARCH, FLAT, SHORTENS, STAYS, Groom, Lock
from head import scalp, smooth, unit

# where hair lies below the jaw (height -> z of the average body plus some room): before the shoulder on the chest, or behind it
ON_CHEST = ((0.36, 0.42, 0.48, 0.55, 0.62, 0.70), (0.178, 0.168, 0.140, 0.104, 0.082, 0.072))
ON_BACK = ((0.36, 0.45, 0.52, 0.57, 0.62, 0.70), (-0.050, -0.068, -0.066, -0.050, -0.032, -0.012))


def lane(q, side: float, chest: bool, wide: float) -> np.ndarray:
    """The way on from a place below the jaw: down, and towards the place where hair comes to rest."""
    z = np.interp(q[1], *(ON_CHEST if chest else ON_BACK))
    x = side * wide if chest else np.clip(q[0], -wide, wide)
    return np.array([(x - q[0]) * 11, -1.0, (z - q[2]) * 15])


def loose(g: Groom, line: float, end: float, lift: float, tiles: tuple[str, str, str], counts=(150, 230, 110), layers: float = 0.0,
          curl: float = 0.0, widths=(0.024, 0.017, 0.009), points: int = 12, clumps: int = 34, together: float = 0.5, inward: float = 0.0, skip=None) -> None:
    """Hair that falls from a parting to the height `end`; at the middle of the length slider a fifth is cut off. `layers`: how much shorter upper hair is; `inward`: ends turn to the neck."""
    locks = []
    for layer, (count, tile, wide) in enumerate(zip(counts, tiles, widths)):
        roots = list(rooted(g, count, 11 + layer, lambda p: scalp(p) > 0.002, line if layer == 0 else None))
        if layer == 1:
            roots += edge_row(g, 70)
        for p, n in roots:
            if skip is not None and skip(p):
                continue
            away, high, front = (1.0 if p[0] > line else -1.0), float(smooth(0.70, 0.845, p[1])), front_of(p)
            behind = float(smooth(0.050, 0.005, p[2]))
            chance, off = g.rng.random(), g.rng.normal(0, 0.05, 3)
            chest, wide_at = p[2] + 0.02 * (chance - 0.5) > 0.062, 0.060 + 0.045 * g.rng.random() if p[2] > 0.05 else 0.105
            stop_at = end + layers * chance * high + 0.014 * g.rng.random()
            up = (0.0025 + lift * (0.30 + 0.70 * high)) * (0.45, 0.8, 1.05)[layer] * g.rng.uniform(0.88, 1.12)
            phase, down = g.rng.random() * 6.3, fan(p)

            def flow(q, t, away=away, front=front, behind=behind, off=off, phase=phase, chest=chest, wide_at=wide_at, down=down):
                on_top = smooth(0.785, 0.83, q[1])
                over = unit(np.array([away, -0.20, -0.25 - 0.45 * front])) * (1 - behind) + down * behind
                fall = np.array([away * (0.04 - 0.24 * smooth(0.750, 0.700, q[1])) * (1 - behind), -1, -0.36 * front * smooth(0.70, 0.76, q[1])])
                low = smooth(0.715, 0.66, q[1])
                rest = lane(q, away, chest, wide_at) if end < 0.55 else np.array([-q[0] * 9 * inward, -1, (0.035 - q[2]) * 9 * inward])
                sway = curl * np.array([np.sin(t * 15 + phase), 0, np.cos(t * 13 + phase)]) * smooth(0.2, 0.5, t)
                return unit(unit(fall) * (1 - low) + unit(rest) * low) * (1 - on_top) + unit(over) * on_top + off * (1 - 0.6 * low) + sway

            path = g.grow(p, n, 0.62, flow, lambda t: 0.001 + up * (0.62 * smooth(0, 0.045, t) + 0.38 * smooth(0.12, 0.32, t)), hold=0.45, step=0.0075,
                          guard=face_guard(away, 0.065 + 0.012 * chance), stop=lambda q: q[1] < stop_at)
            if len(path) >= 4:
                locks.append(Lock(path, points + (0, 3, 5)[layer], wide * g.rng.uniform(0.85, 1.15), tile, ARCH if layer == 0 else FLAT, layer, g.rng.normal(0, 0.14), 0.8, 0.6, 1.3))
    g.lay(locks, clumps, together)
    hairline(g, 260, 0.028, lambda q, t: np.array([np.sign(q[0] - line) * 0.8, 0.1 if q[1] > 0.77 else -1, -0.7]))


def fringe(g: Groom, low: float, seed: int = 41, count: int = 84, wide: float = 0.052, part: float = 0.25) -> None:
    """Thin strands over the forehead, through which it shows; longer towards the temples."""
    locks = []
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, seed, lambda p: (scalp(p) > 0.002) & (p[:, 2] > 0.080) & (np.abs(p[:, 0]) < wide))):
        chance, off, out = g.rng.random(), g.rng.normal(0, 0.06, 3), p[0] / 0.05
        stop_at = low - 0.45 * max(0.0, abs(p[0]) - 0.026) + 0.026 * g.rng.random() ** 2
        path = g.grow(p, n, 0.16, lambda q, t, off=off, out=out: np.array([part * out + 0.25 * out * t, 0.25 - 1.5 * smooth(0.05, 0.45, t), 1.0 * smooth(0.6, 0.0, t) - 0.12]) + off,
                      lambda t, chance=chance: 0.001 + (0.004 + 0.006 * chance) * smooth(0, 0.3, t), hold=0.5, step=0.005, stop=lambda q: q[1] < stop_at)
        if len(path) >= 4:
            layer = 0 if chance < 0.30 else 1 if chance < 0.7 else 2
            locks.append(Lock(path, 8, (0.015, 0.012, 0.007)[layer], ("middle", "wisp", "wisp")[layer], FLAT, 1 + (layer > 1), g.rng.normal(0, 0.15), 0.9, 0.5))
    g.cut = STAYS
    g.lay(locks, 13, 0.45)
    g.cut = SHORTENS


def shoulder(g: Groom) -> None:
    loose(g, 0.012, 0.525, 0.015, ("dense", "middle", "wisp"), counts=(140, 230, 120), layers=0.03, together=0.4)


def long_straight(g: Groom) -> None:
    loose(g, -0.022, 0.320, 0.014, ("dense", "middle", "wisp"), counts=(125, 200, 90), points=13, layers=0.06, clumps=30)


def long_wavy(g: Groom) -> None:
    loose(g, 0.026, 0.345, 0.020, ("wavy dense", "wavy", "wavy wisp"), counts=(125, 200, 95), points=13, layers=0.10, curl=0.20, clumps=26, together=0.6)


def short_wavy(g: Groom) -> None:
    loose(g, 0.020, 0.590, 0.019, ("wavy dense", "wavy", "wavy wisp"), counts=(140, 240, 140), points=10, layers=0.07, curl=0.26, clumps=40, together=0.55, inward=0.6)


def bob(g: Groom) -> None:
    loose(g, 0.0, 0.590, 0.015, ("dense", "middle", "wisp"), counts=(150, 230, 80), points=10, inward=1.0, together=0.3,
          skip=lambda p: p[2] > 0.092 and abs(p[0]) < 0.040)
    fringe(g, 0.7520)
