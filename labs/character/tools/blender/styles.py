"""The hair styles. Every style is a function that fills a Groom; HAIR gives their names.
Names are the options of the record (Schema)."""
from __future__ import annotations

import numpy as np

from groom import ARCH, DOWN, FLAT, LEADS, RIDES, SHORTENS, STAYS, TUBE, Groom
from head import SKULL, scalp, smooth, unit

CROWN = np.array([0.006, 0.846, 0.000])


def sky(v: float) -> np.ndarray:
    return np.array([0, v, 0])


def top_of(p) -> float:
    """1 on top of the head, 0 at the sides and the back."""
    return float(smooth(0.785, 0.822, p[1]))


def front_of(p) -> float:
    return float(smooth(0.045, 0.115, p[2]))


def swirl(p, forward: float = 1.0) -> np.ndarray:
    """How short hair lies: from the crown forward on top, down and a little back elsewhere."""
    t = smooth(0.79, 0.83, p[1]) * smooth(-0.02, 0.03, p[2])
    side = np.sign(p[0]) * smooth(0.01, 0.05, abs(p[0]))
    down = np.array([0.25 * side, -1.0, -0.35 + 0.5 * front_of(p) * smooth(0.77, 0.79, p[1])])
    return unit(down * (1 - t) + np.array([0.25 + 0.3 * side, -0.25, forward]) * t)


def hairline(g: Groom, count: int, length: float, flow, lift: float = 0.0015, width: float = 0.013, tile: str = "baby", depth: float = 0.008, where=None) -> None:
    """Fine short hairs along the edge of the scalp, so that no hairline ends in a hard line."""
    keep = lambda p: (np.abs(scalp(p) - 0.25 * depth) < depth) & (where(p) if where else True)
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 77, keep, 0.5)):
        path = g.grow(p, n, length * g.rng.uniform(0.7, 1.2), flow, lambda t: 0.0006 + lift * t, hold=0.9, step=0.004)
        g.strip(path, 3, width * g.rng.uniform(0.8, 1.2), tile, FLAT, 2, g.rng.normal(0, 0.1), root=0.9, tip=0.8)


def parting(g: Groom, line: float, apart: float = 0.0045) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Roots close on both sides of a parting, from the forehead to the crown, so that only a fine line of skin shows."""
    points, normals = [], []
    for z in np.arange(0.135, -0.035, -apart):
        for side in (1, -1):
            hit = g.head.tree.ray_cast((line * smooth(-0.04, 0.03, z) + side * 0.0016, 0.95, z), (0, -1, 0))
            if hit[0] is not None and scalp(np.array(hit[0])) > 0.001:
                points.append(np.array(hit[0]))
                normals.append(np.array(hit[1]))
    return np.array(points), np.array(normals)


def rooted(g: Groom, count: int, seed: int, keep, line: float | None, apart: float = 0.0045):
    """Roots all over the scalp, and for the closed layer (line given) also along the parting."""
    p, n = g.head.spread(g.head.scalp_triangles, count, seed, keep)
    if line is not None:
        p2, n2 = parting(g, line, apart)
        p, n = np.concatenate([p, p2]), np.concatenate([n, n2])
    return zip(p, n)


def face_guard(away: float, wide: float = 0.069):
    """Keeps long hair beside the face instead of over it."""
    def guard(q):
        need = wide * smooth(0.800, 0.765, q[1]) * smooth(0.055, 0.085, q[2])
        if need > 0 and q[0] * away < need:
            q = q.copy()
            q[0] = away * need
        return q
    return guard


# --- short hair ------------------------------------------------------------------------------------------------------


def short_cover(g: Groom, count: int, length, flow, lift: float, width: float = 0.013, tile: str = "short", keep=None, seed: int = 3, rank: int = 1, spread: float = 0.16) -> None:
    where = lambda p: (scalp(p) > 0.001) & (keep(p) if keep else True)
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, seed, where)):
        edge = float(smooth(0, 0.022, scalp(p)))
        size = (length(p) if callable(length) else length) * g.rng.uniform(0.8, 1.2) * (0.55 + 0.45 * edge)
        off = g.rng.normal(0, spread, 3)
        path = g.grow(p, n, size, lambda q, t: flow(q) + off, lambda t: 0.0008 + lift * edge * (0.25 + 0.75 * t), hold=0.7, step=min(0.004, size / 3))
        g.strip(path, 3, width * g.rng.uniform(0.85, 1.15), tile, FLAT, rank, g.rng.normal(0, 0.16), root=0.95, tip=0.9)


def cropped(g: Groom) -> None:
    short_cover(g, 1500, lambda p: 0.013 + 0.012 * top_of(p), swirl, 0.004, width=0.014)
    short_cover(g, 700, lambda p: 0.014 + 0.016 * top_of(p), swirl, 0.0075, width=0.013, seed=8, spread=0.28)
    hairline(g, 150, 0.010, swirl)


def buzz(g: Groom) -> None:
    short_cover(g, 1900, 0.0075, swirl, 0.0018, width=0.011)
    hairline(g, 160, 0.006, swirl, 0.0008)


# --- hair with a parting ---------------------------------------------------------------------------------------------


def side_part(g: Groom, line: float = 0.030, top_length: float = 0.135, sides: float = 0.036, wave: str = "", lift: float = 0.017, lean: float = 0.45) -> None:
    def flow_of(p):
        away = 1.0 if p[0] > line else -1.0
        top, front = top_of(p), front_of(p)
        off = g.rng.normal(0, 0.10, 3)

        def flow(q, t):
            over = np.array([away * (1.0 - 0.2 * front), 0.45 * front * (1 - 2.2 * t) - 0.7 * t, -lean - 0.6 * front * t])
            side = np.array([0, -1, -0.55])
            return unit(side) * (1 - top) + unit(over) * top + off
        return flow, away, top, front

    for (count, high, tile, wide, shape, seed, rank) in ((260, 0.45, wave + "dense", 0.021, ARCH, 1, 0), (240, 0.8, wave.strip() + ("" if wave else "middle"), 0.017, ARCH, 2, 1), (110, 1.0, wave + "wisp", 0.009, FLAT, 4, 2)):
        for p, n in rooted(g, count, seed, lambda p: (scalp(p) > 0.002) & (p[:, 1] > 0.735), line if rank == 0 else None):
            flow, away, top, front = flow_of(p)
            size = (sides * (1 - top) + top_length * top * (0.7 if away > 0 else 1.0)) * g.rng.uniform(0.85, 1.15)
            up = (0.003 + lift * top * (0.6 + 0.5 * front)) * high * g.rng.uniform(0.8, 1.2)
            path = g.grow(p, n, size, flow, lambda t: 0.001 + up * smooth(0, 0.45, t), hold=0.5, step=0.005, guard=face_guard(away, 0.066))
            g.strip(path, 7 if top > 0.3 else 4, wide * (0.75 + 0.25 * top), tile, shape, rank, g.rng.normal(0, 0.12), root=0.8, early=1.2)
    short_cover(g, 620, 0.016, swirl, 0.0035, keep=lambda p: p[:, 1] < 0.785)
    hairline(g, 120, 0.016, lambda q, t: flow_of(q)[0](q, t) if q[1] > 0.77 else swirl(q))


def loose(g: Groom, line: float, end: float, lift: float, tiles: tuple[str, str, str], counts=(150, 230, 110), fringe: float = 0.0, layers: float = 0.0,
          curl: float = 0.0, widths=(0.024, 0.019, 0.010), points: int = 10, behind: float = 0.0) -> None:
    """Hair that falls from a parting to the height `end`. `fringe`: how far it covers the forehead; `behind`: tucked behind the shoulders."""
    for layer, (count, tile, wide) in enumerate(zip(counts, tiles, widths)):
        for p, n in rooted(g, count, 11 + layer, lambda p: scalp(p) > 0.002, line if layer == 0 else None):
            away, high, front = (1.0 if p[0] > line else -1.0), float(smooth(0.70, 0.845, p[1])), front_of(p)
            chance, off = g.rng.random(), g.rng.normal(0, 0.07, 3)
            bangs = fringe > 0 and p[2] > 0.088 and p[1] > 0.79 and abs(p[0]) < 0.056
            stop_at = end + layers * chance * high + 0.012 * g.rng.random()
            up = (0.0025 + lift * (0.30 + 0.70 * high)) * (0.45, 0.8, 1.05)[layer] * g.rng.uniform(0.85, 1.15)
            phase = g.rng.random() * 6.3

            def flow(q, t, away=away, front=front, off=off, bangs=bangs, phase=phase):
                if bangs:
                    return unit(np.array([0.5 * q[0] / 0.05 * 0.35, -1.0, 0.45 * (1 - 2 * t)])) + off
                on_top = smooth(0.79, 0.83, q[1])
                over = np.array([away, -0.25, -0.30 - 0.45 * front])
                # on the shoulder hair slides to the chest or to the back
                slide = smooth(0.62, 0.57, q[1]) * (0.9 if q[2] > 0.035 else -0.9)
                fall = np.array([away * 0.05, -1, slide - 0.38 * front * smooth(0.70, 0.76, q[1]) - 0.06 - behind * smooth(0.72, 0.62, q[1])])
                sway = curl * np.array([np.sin(t * 15 + phase), 0, np.cos(t * 13 + phase)]) * smooth(0.2, 0.5, t)
                return unit(fall) * (1 - on_top) + unit(over) * on_top + off + sway

            path = g.grow(p, n, 0.62, flow, lambda t: 0.001 + up * smooth(0, 0.10, t), hold=0.45, step=0.0075,
                          guard=None if bangs else face_guard(away, 0.066 + 0.006 * chance),
                          stop=(lambda q: q[1] < 0.757 + 0.012 * (1 - fringe) + 0.006 * chance) if bangs else (lambda q: q[1] < stop_at))
            if len(path) < 4:
                continue
            g.strip(path, 5 if bangs else points, wide * g.rng.uniform(0.9, 1.1), tile, ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.14), root=0.8, tip=0.75, early=1.35)
    hairline(g, 110, 0.020, lambda q, t: np.array([np.sign(q[0] - line) * 0.8, 0.1 if q[1] > 0.77 else -1, -0.7]))


def shoulder(g: Groom) -> None:
    loose(g, 0.012, 0.560, 0.013, ("dense", "middle", "wisp"), counts=(145, 195, 95))


def long_straight(g: Groom) -> None:
    loose(g, -0.022, 0.330, 0.013, ("dense", "middle", "wisp"), counts=(135, 170, 80), points=11, layers=0.05)


def long_wavy(g: Groom) -> None:
    loose(g, 0.026, 0.350, 0.019, ("wavy dense", "wavy", "wavy wisp"), counts=(135, 170, 85), points=11, layers=0.09, curl=0.16)


def short_wavy(g: Groom) -> None:
    loose(g, 0.020, 0.615, 0.018, ("wavy dense", "wavy", "wavy wisp"), counts=(150, 230, 130), points=8, layers=0.07, curl=0.22)


def bob(g: Groom) -> None:
    loose(g, 0.0, 0.612, 0.014, ("dense", "middle", "wisp"), counts=(170, 220, 70), fringe=1.0, points=9)


# --- hair drawn to one place -----------------------------------------------------------------------------------------


def drawn_to(g: Groom, knot: np.ndarray, lift: float, keep=None, counts=(190, 200, 60), tiles=("dense", "middle", "wisp"), line=None) -> None:
    """All hair lies close and runs to a knot."""
    g.cut = STAYS
    for layer, count in enumerate(counts):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 31 + layer, lambda p: (scalp(p) > 0.001) & (keep(p) if keep else True))):
            way = np.linalg.norm(knot - p)
            if way < 0.018:
                continue
            up = (0.0015 + lift * smooth(0.02, 0.10, way)) * (0.5, 0.9, 1.15)[layer] * g.rng.uniform(0.8, 1.2)
            off = g.rng.normal(0, 0.04, 3)

            def flow(q, t, off=off, p=p):
                # round the ear, not through it
                ear = smooth(0.030, 0.012, np.hypot(q[1] - 0.722, q[2] - 0.052)) if abs(q[0]) > 0.055 else 0
                part = np.array([np.sign(p[0] - line) * 0.9, 0, 0]) * smooth(0.25, 0.0, t) if line is not None else 0
                return unit(knot - q) + off + part + np.array([0, 0.9 * ear, -0.2 * ear])

            path = g.grow(p, n, way * 1.45, flow, lambda t: 0.001 + up * np.sin(min(1, t * 1.6) * 1.5708), hold=0.7, step=0.006, stop=lambda q: np.linalg.norm(q - knot) < 0.011)
            if len(path) >= 4:
                g.strip(path, 7, (0.020, 0.016, 0.008)[layer], tiles[layer], ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.10), root=0.8, tip=0.55)
    # a closed row of roots along the edge, and fine hairs that run in with them
    for p, n in zip(*g.head.spread(g.head.scalp_triangles, 110, 37, lambda p: (np.abs(scalp(p) - 0.003) < 0.0028) & (keep(p) if keep else True), 0.7)):
        way = np.linalg.norm(knot - p)
        path = g.grow(p, n, min(0.075, way), lambda q, t: unit(knot - q) + g.rng.normal(0, 0.03, 3), lambda t: 0.0012 + 0.6 * lift * smooth(0, 0.6, t), hold=0.7, step=0.005)
        g.strip(path, 6, 0.017, "middle", ARCH, 1, 0, root=0.8, tip=0.7)
    hairline(g, 170, 0.026, lambda q, t: knot - q, depth=0.006)
    g.cut = SHORTENS


def tail(g: Groom, start: np.ndarray, out: np.ndarray, length: float, wide: float, tiles=("dense", "middle", "wisp"), count: int = 44, curl: float = 0.0) -> None:
    """A free bundle that leaves a knot and falls."""
    side = unit(np.cross([0, 1.0, 0], out))
    for i in range(count):
        a, ring, chance = i * 2.39996, np.sqrt((i + 0.5) / count), g.rng.random()
        t = np.linspace(0, 1, 26)
        size = length * (0.80 + 0.22 * chance)
        belly = smooth(0, 0.22, t) * (1 - 0.55 * smooth(0.45, 1, t))
        axis = start + out * (0.034 * np.sin(np.minimum(1, t * 3.2) * 1.5708))[:, None] + DOWN * (size * (t - 0.10 * np.sin(np.minimum(1, t * 2) * 3.1416)))[:, None]
        round_ = (side * np.cos(a) + out * np.sin(a) * 0.75) * ring
        path = axis + round_ * (0.006 + (wide - 0.006) * belly)[:, None]
        path += curl * np.stack([np.sin(t * 14 + a), 0 * t, np.cos(t * 12 + a)], axis=1) * smooth(0.1, 0.5, t)[:, None]
        for k in range(4, len(path)):
            _, n, far = g.head.near(path[k])
            if far < 0.005 + 0.006 * chance:
                path[k] += n * (0.005 + 0.006 * chance - far)
        layer = 0 if i % 3 == 0 else 2 if i % 3 == 2 and i > count / 2 else 1
        s = g.strip(path, 9, (0.024, 0.019, 0.010)[layer], tiles[layer], ARCH if layer < 2 else FLAT, layer, 0, root=0.5, tip=0.7)
        turn_out(s, axis)


def turn_out(s, axis: np.ndarray) -> None:
    """Lays a strip round a bundle's middle line instead of round the head."""
    way = unit(np.gradient(s.points, axis=0))
    middle = np.stack([np.interp(np.linspace(0, 1, len(s.points)), np.linspace(0, 1, len(axis)), axis[:, k]) for k in range(3)], axis=1)
    s.side = unit(np.cross(way, s.points - middle + 1e-5))


def band(g: Groom, at: np.ndarray, out: np.ndarray, size: float, turns: int = 2) -> None:
    """A lock of the same hair wound round the knot."""
    side = unit(np.cross([0, 1.0, 0], out) + 1e-6)
    up = np.cross(out, side)
    a = np.linspace(0, 6.283 * turns, 13 * turns)
    path = at + (side * np.cos(a)[:, None] + up * np.sin(a)[:, None]) * size + out * np.linspace(-0.004, 0.004, len(a))[:, None]
    s = g.strip(path, 13 * turns, 0.012, "dense", ARCH, 0, root=1, tip=1)
    s.side = np.repeat(out[None], len(path), axis=0)


def tied_back(g: Groom) -> None:
    out = unit(np.array([0, 0.05, -1.0]))
    knot = np.array([0, 0.728, -0.052])
    drawn_to(g, knot, 0.007)
    g.cut = STAYS
    band(g, knot + out * 0.008, out, 0.0105)
    g.cut = SHORTENS
    tail(g, knot, out, 0.33, 0.021)


def knot_high(g: Groom) -> None:
    """A bun on the crown."""
    out = unit(np.array([0, 0.95, -0.55]))
    knot = np.array([0, 0.846, -0.014])
    drawn_to(g, knot, 0.007)
    g.cut = STAYS
    bun(g, knot + out * 0.016, out, 0.026)


def bun(g: Groom, at: np.ndarray, out: np.ndarray, size: float) -> None:
    """Locks wound round each other into a ball."""
    side = unit(np.cross([1.0, 0, 0.2], out))
    up = np.cross(out, side)
    for i in range(34):
        tilt, a0 = g.rng.uniform(-1.0, 1.0), g.rng.random() * 6.283
        a = a0 + np.linspace(0, g.rng.uniform(2.2, 3.6), 12)
        high = tilt + 0.55 * np.sin(np.linspace(0, 3.1416, 12) + i)
        high = np.clip(high, -1.05, 1.05)
        r = size * np.sqrt(np.maximum(0.05, 1.15 - high ** 2 * 0.8)) * g.rng.uniform(0.92, 1.04)
        path = at + (side * np.cos(a)[:, None] + up * np.sin(a)[:, None]) * r[:, None] + out * (high * size * 0.72)[:, None]
        s = g.strip(path, 9, 0.018 if i % 4 else 0.010, "dense" if i % 4 else "middle", ARCH, 0 if i % 2 else 1, root=0.9, tip=0.7)
        turn_out(s, np.repeat(at[None], 9, axis=0))


# --- braids and locs -------------------------------------------------------------------------------------------------


def plait(g: Groom, axis: np.ndarray, out: np.ndarray, width: float, turns: float, tile: str = "dense", points: int = 34) -> None:
    """A thick braid from three real bundles that pass over each other; it thins towards its end."""
    p = Groom.resample(axis, points)
    t = np.linspace(0, 1, points)
    way = unit(np.gradient(p, axis=0))
    outs = unit(np.stack([np.interp(t, np.linspace(0, 1, len(out)), out[:, k]) for k in range(3)], axis=1))
    side = unit(np.cross(way, outs))
    outs = np.cross(side, way)
    thin = 1 - 0.45 * t
    for k in range(3):
        a = 6.283 * (t * turns + k / 3)
        path = p + side * (np.sin(a) * width * 0.27 * thin)[:, None] + outs * (np.cos(2 * a) * width * 0.13 * thin)[:, None]
        s = g.strip(path, points, width * 0.60, tile, TUBE, 0, root=0.9, tip=0.9)
        s.width = width * 0.60 * thin
        s.side = side.copy()


def tuft(g: Groom, at: np.ndarray, way: np.ndarray, width: float, length: float) -> None:
    for i in range(7):
        a = i * 0.9
        out = unit(np.array([np.cos(a), 0.0, np.sin(a)]))
        t = np.linspace(0, 1, 6)[:, None]
        path = at + way * t * length + out * width * 0.35 * np.sin(t * 2.4)
        s = g.strip(path, 4, width * 0.8, "middle", FLAT, 1, root=0.6, tip=0.6)
        turn_out(s, np.repeat(at[None], 4, axis=0) + way * t[:4] * length)


def falling(g: Groom, start: np.ndarray, first: np.ndarray, length: float, clear: float, step: float = 0.01) -> tuple[np.ndarray, np.ndarray]:
    """A line that leaves a knot and lies down over neck and back. Returns points and directions away from the body."""
    p, way, path, outs = start, unit(first), [start], [unit(first)]
    for _ in range(int(length / step)):
        way = unit(way * 0.72 + DOWN * 0.28)
        q = p + way * step
        _, n, far = g.head.near(q)
        q = q + n * (clear - far) if far < clear else q - n * min(0.004, (far - clear) * 0.25)
        way = unit(q - p)
        p = q
        path.append(p)
        outs.append(n)
    out = np.array(outs)
    for _ in range(8):
        out[1:-1] = unit(out[:-2] + out[1:-1] + out[2:])
    path = np.array(path)
    for _ in range(6):
        path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
    return path, out


def one_braid(g: Groom) -> None:
    out = unit(np.array([0, 0.05, -1.0]))
    knot = np.array([0, 0.716, -0.048])
    drawn_to(g, knot, 0.008, line=0.018)
    path, outs = falling(g, knot, out + 0.4 * DOWN, 0.40, 0.017)
    g.cut = LEADS
    plait(g, path, outs, 0.040, 5.2)
    g.cut = RIDES
    band(g, path[-1], unit(path[-1] - path[-3]), 0.0085, 2)
    tuft(g, path[-1], unit(path[-1] - path[-4]), 0.020, 0.055)


def cornrows(g: Groom) -> None:
    """Rows of flat braids from the forehead over the head to the nape, with bare lines between them."""
    rows = 11
    for i in range(rows):
        u = (i + 0.5) / rows * 2 - 1
        across = np.array([1.0, 0, 0])
        lean = u * 1.32
        plane = np.array([np.sin(lean), np.cos(lean), 0])
        path = []
        for a in np.linspace(-0.25, 3.05, 64):
            way = plane * np.sin(max(a, 0.02)) + np.array([0, 0, np.cos(a)]) + sky(0.10 * np.sin(a))
            if a > 1.9:
                way = way + np.array([-np.sin(lean) * (a - 1.9) * 0.45, -(a - 1.9) * 0.9, 0])
            hit = g.head.tree.ray_cast((SKULL + unit(way) * 0.3).tolist(), (-unit(way)).tolist())
            q = np.array(hit[0])
            if scalp(q) > 0.001 and g.head.near(q)[2] < 0.01:
                path.append(q + np.array(hit[1]) * 0.0020)
        if len(path) < 6:
            continue
        path = np.array(path)
        for _ in range(3):
            path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
        s = g.strip(path, 18, 0.0125, "braid", ARCH, 0, root=0.55, tip=0.9)
        s.width = 0.0125 * (0.55 + 0.45 * smooth(0, 0.12, np.linspace(0, 1, 18)))
        end = path[-1]
        hang, _ = falling(g, end, unit(path[-1] - path[-4]) + 0.3 * across * u * 0, 0.11 + 0.02 * g.rng.random(), 0.006)
        s = g.strip(hang, 7, 0.0095, "braid", TUBE, 0, root=1, tip=0.7)
    hairline(g, 170, 0.009, lambda q, t: np.array([0, 0.3, -1.0]), 0.0008, tile="baby", width=0.007, where=lambda p: p[:, 1] > 0.772)


def cords(g: Groom, count: int, size: float, tile: str, end: float, lift: float, line: float = 0.0, spread: float = 0.09, tied: bool = False, points: int = 12) -> None:
    """Locs or many small braids: round cords that hang from their own roots."""
    for p, n in rooted(g, count, 53, lambda p: (scalp(p) > 0.004) & ((np.abs(p[:, 0] - line) > 0.007) | (p[:, 1] < 0.80)), line, size * 1.15):
        chance, high, front = g.rng.random(), float(smooth(0.70, 0.845, p[1])), front_of(p)
        away = 1.0 if p[0] + (chance - 0.5) * 0.015 > line else -1.0
        off = g.rng.normal(0, spread, 3)
        up = size * 0.55 + lift * (0.25 + 0.75 * high) * (0.35 + chance)

        def flow(q, t, away=away, front=front, off=off):
            on_top = smooth(0.78, 0.83, q[1])
            over = np.array([away * 0.8, 0.1, -0.55 - 0.5 * front])
            fall = np.array([away * 0.04, -1, -0.45 * front * smooth(0.70, 0.76, q[1]) - 0.05])
            return unit(fall) * (1 - on_top) + unit(over) * on_top + off

        stop_at = end + 0.03 * chance
        path = g.grow(p, n, 0.60, flow, lambda t: 0.001 + up * smooth(0, 0.12, t), hold=0.35, step=0.0085, guard=face_guard(away, 0.068 + 0.012 * chance), stop=lambda q: q[1] < stop_at)
        if len(path) < 4:
            continue
        for _ in range(12):
            path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
        s = g.strip(g.relax(path, lambda t: size * 0.6), points, size, tile, TUBE, 0 if chance < 0.6 else 1, root=0.7, tip=0.85, early=1.25)
        s.width[-1] *= 0.45  # round ends
    hairline(g, 120, 0.009, swirl_line, 0.0008)


def swirl_line(q, t=0.0):
    return swirl(q)


def locs(g: Groom) -> None:
    cords(g, 160, 0.0100, "loc", 0.590, 0.016, points=10)


def small_braids(g: Groom) -> None:
    cords(g, 132, 0.0084, "braid", 0.400, 0.012, line=0.02, spread=0.05, points=11)


# --- curls and coils -------------------------------------------------------------------------------------------------


def curls(g: Groom, end: float, lift: float, counts=(180, 295, 100), keep=None, tile: str = "ringlet", wide: float = 0.021, size: float | None = None, line: float | None = 0.015) -> None:
    """Ringlets that spring off the head, over a closed layer of waves."""
    where = lambda p: (scalp(p) > 0.002) & (keep(p) if keep else True)
    for layer, count in enumerate(counts):
        for p, n in rooted(g, count, 61 + layer, where, line if layer == 0 else None):
            high, front, chance, off = float(smooth(0.70, 0.845, p[1])), front_of(p), g.rng.random(), g.rng.normal(0, 0.22, 3)
            # with a parting hair falls to its side of it; without one it falls every way
            away = (1.0 if p[0] > line else -1.0) if line is not None else float(np.clip(p[0] / 0.04 + g.rng.normal(0, 0.8), -1, 1))
            up = (0.004 + lift * (0.35 + 0.65 * high)) * (0.35, 0.85, 1.15)[layer] * g.rng.uniform(0.7, 1.25)
            length = 0.5 if size is None else size * g.rng.uniform(0.75, 1.2)

            def flow(q, t, away=away, front=front, off=off):
                on_top = smooth(0.79, 0.83, q[1])
                over = np.array([away * 0.9, 0.25 * (1 - 2 * t), 0.35 * front * (1 - t) - 0.35])
                return unit(np.array([away * 0.10, -1, -0.45 * front])) * (1 - on_top) + unit(over) * on_top + off * (1 - 0.8 * smooth(0.15, 0.5, t))

            stop_at = end + 0.05 * chance * high + 0.012 * chance
            path = g.grow(p, n, length, flow, lambda t: 0.001 + up * smooth(0, 0.3, t), hold=0.3, step=0.006, guard=face_guard(away, 0.064 + 0.012 * chance) if line is not None else None, stop=lambda q: q[1] < stop_at)
            if len(path) < 4:
                continue
            if layer == 0:
                g.strip(path, 8, 0.024, "wavy dense", ARCH, 0, g.rng.normal(0, 0.2), root=0.8, early=1.35)
            else:
                g.strip(path, 7, wide * g.rng.uniform(0.75, 1.2), tile if chance > 0.35 else "loose curl", ARCH, layer, g.rng.normal(0, 0.45), root=0.6, tip=0.9)
    hairline(g, 120, 0.014, lambda q, t: swirl(q) + np.array([np.sin(q[0] * 900) * 0.6, 0, 0]))


def curly(g: Groom) -> None:
    curls(g, 0.605, 0.024)


def curly_top(g: Groom) -> None:
    curls(g, 0.772, 0.024, counts=(170, 380, 90), keep=lambda p: p[:, 1] > 0.787, size=0.062, line=None)
    short_cover(g, 1100, 0.008, swirl, 0.0016, width=0.011, keep=lambda p: p[:, 1] < 0.797)
    hairline(g, 90, 0.006, swirl_line, 0.0008, where=lambda p: p[:, 1] < 0.785)


def cloud(g: Groom, high: float, puffs: int, size: float, tile: str = "coils", keep=None, seed: int = 71, lumps: float = 0.10) -> None:
    """Coily hair: overlapping tufts of small springs in a rounded shape, closed below and open at the rim."""
    where = lambda p: (scalp(p) > 0.001) & (keep(p) if keep else True)
    for shell, (share, wide, count) in enumerate(((0.40, 1.25, 0.24), (0.74, 1.0, 0.30), (0.97, 0.8, 0.46))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, int(puffs * count), seed + shell, where)):
            edge = float(smooth(-0.002, 0.034 if high > 0.02 else 0.016, scalp(p)))
            away = unit(p - SKULL + sky(-0.012))
            out = unit(n * 0.45 + away * 0.55 + sky(0.18 * high / 0.05))
            lump = 1 + lumps * np.sin(p[0] * 71 + 1) * np.sin(p[1] * 63) * np.sin(p[2] * 67 + 2)
            far = high * share * (0.22 + 0.78 * edge) * lump * g.rng.uniform(0.93, 1.08)
            middle = p + out * far
            along = unit(np.cross(out, g.rng.normal(size=3)))
            tilt = g.rng.normal(0, (0.3, 0.5, 0.9)[shell])  # the outer tufts stand up more, so the rim is soft from every side
            along = unit(along + out * tilt)
            long = size * wide * (0.42 + 0.58 * edge) * g.rng.uniform(0.85, 1.15)
            t = np.linspace(-0.5, 0.5, 3)[:, None]
            path = middle + along * long * t - out * long * 0.5 * t * t  # bends over the round shape
            s = g.strip(path, 3, long, tile, FLAT, min(2, shell), 0, root=1, tip=1)
            s.side = np.repeat(unit(np.cross(along, out))[None], 3, axis=0)


def coily_round(g: Groom) -> None:
    cloud(g, 0.058, 3000, 0.028, lumps=0.06)
    hairline(g, 420, 0.006, swirl_line, 0.001, tile="small coils", width=0.0075, depth=0.006)


def coily_short(g: Groom) -> None:
    cloud(g, 0.016, 2700, 0.018, "small coils", lumps=0.03)
    hairline(g, 420, 0.006, swirl_line, 0.0008, tile="small coils", width=0.0075, depth=0.006)


# --- shaved sides, swept back ----------------------------------------------------------------------------------------


def swept_back(g: Groom, keep=lambda p: (p[:, 1] > 0.768) | (p[:, 2] < 0.015), length: float = 0.13, lift: float = 0.016, sides: bool = True) -> None:
    where = lambda p: (scalp(p) > 0.002) & (keep(p) if keep else True)
    for layer, (count, tile, wide) in enumerate(((200, "dense", 0.021), (230, "middle", 0.017), (90, "wisp", 0.009))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 81 + layer, where)):
            top, front = top_of(p), front_of(p)
            off = g.rng.normal(0, 0.10, 3)
            up = (0.003 + lift * top * (0.55 + 0.55 * front)) * (0.5, 0.85, 1.1)[layer] * g.rng.uniform(0.8, 1.2)
            size = (0.055 + (length - 0.055) * top) * g.rng.uniform(0.85, 1.12)
            path = g.grow(p, n, size, lambda q, t: np.array([0.35 * q[0] / 0.07, 0.35 * front * (1 - 2.5 * t) - 0.25 - 0.9 * smooth(0.02, -0.03, q[2]), -1.0]) + off,
                          lambda t: 0.001 + up * smooth(0, 0.3, t), hold=0.5, step=0.0055)
            g.strip(path, 7, wide, tile, ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.12), root=0.8)
    if sides:
        short_cover(g, 420, 0.018, swirl, 0.003, keep=lambda p: (p[:, 1] < 0.782) & (p[:, 2] > 0.0))
    hairline(g, 110, 0.016, lambda q, t: np.array([0.2 * np.sign(q[0]), 0.5 if q[1] > 0.77 else -0.5, -1.0]))


def shaved_sides(g: Groom) -> None:
    swept_back(g, keep=lambda p: (p[:, 1] > 0.797) | ((p[:, 2] < 0.0) & (p[:, 1] > 0.785)), length=0.15, lift=0.021, sides=False)
    short_cover(g, 1200, 0.0065, swirl, 0.0013, width=0.0105, keep=lambda p: p[:, 1] < 0.803)


def fringe_short(g: Groom) -> None:
    """Short layers combed forward to a soft fringe."""
    for layer, (count, tile, wide) in enumerate(((260, "dense", 0.019), (260, "middle", 0.016), (130, "wisp", 0.008))):
        for p, n in zip(*g.head.spread(g.head.scalp_triangles, count, 91 + layer, lambda p: scalp(p) > 0.002)):
            top, front, off = top_of(p), front_of(p), g.rng.normal(0, 0.16, 3)
            up = (0.003 + 0.012 * top) * (0.5, 0.9, 1.2)[layer] * g.rng.uniform(0.8, 1.25)
            size = (0.030 + 0.034 * top) * g.rng.uniform(0.8, 1.2)
            path = g.grow(p, n, size, lambda q, t: swirl(q, 0.9) + np.array([0.55 * top, 0, 0]) + off, lambda t: 0.001 + up * smooth(0, 0.45, t), hold=0.5, step=0.005,
                          stop=lambda q: q[2] > 0.10 and q[1] < 0.768)
            if len(path) >= 4:
                g.strip(path, 5, wide, tile, ARCH if layer < 2 else FLAT, layer, g.rng.normal(0, 0.15), root=0.8)
    hairline(g, 110, 0.012, swirl_line)


HAIR = [
    ("cropped", cropped), ("side part", side_part), ("shoulder length", shoulder), ("tied back", tied_back), ("coily, round", coily_round, {"swell": True}),
    ("coily, short", coily_short, {"swell": True}), ("locs", locs, {"cover": 1.0}), ("buzz cut", buzz, {"cover": 0.85}), ("short with fringe", fringe_short), ("swept back", swept_back), ("shaved sides", shaved_sides, {"cover": 0.85}),
    ("bob with fringe", bob), ("wavy, short", short_wavy), ("wavy, long", long_wavy), ("long, straight", long_straight), ("curly", curly),
    ("curly, short sides", curly_top), ("bun", knot_high), ("one braid", one_braid), ("flat braids", cornrows, {"cover": 0.6}), ("many braids", small_braids, {"cover": 0.95}),
]
