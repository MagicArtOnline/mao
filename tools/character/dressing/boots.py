"""Models footwear round the foot of every dress form: leather, sole, seams and laces. Nothing here is simulated.

  MAO_DRESSING=DIR blender -b --factory-startup -P tools/character/dressing/boots.py

Rings run down the leg, turn round the ankle like the leaves of a book, and go on to the toe. What is written has the same form as a draped
garment, so bake.py treats both alike."""
from __future__ import annotations

import sys
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).parent))
from form import WORK, Form, smooth, unit  # noqa: E402

AROUND, LACES = 26, 18
SOLE = 0.022  # CharacterMeshes.SoleThickness


@dataclass(frozen=True)
class Kind:
    leather: float  # how far the leather stands off the foot
    slack: float  # more of that round the ankle, where it creases
    toe: float  # length beyond the foot
    point: float  # how pointed the toe is
    welt: float  # how far the sole stands out
    laces: bool


KINDS = {"boots": Kind(0.0055, 0.0045, 0.014, 0.10, 0.0008, True), "shoes": Kind(0.0040, 0.0010, 0.018, 0.32, -0.0010, False)}


class Last:
    """The foot and lower leg of a form as a boot maker sees it."""

    def __init__(self, f: Form):
        own = f.is_cloth & (f.home[:, 0] > 0) & (f.along < 0) & (f.home[:, 1] < -0.33)
        self.points = f.rest[own]
        tris = f.cloth[own[f.cloth].all(1)]
        number = np.cumsum(own) - 1
        self.tree = BVHTree.FromPolygons(self.points.tolist(), number[tris].tolist())
        self.top = f.level(-0.40)
        low = self.points[self.points[:, 1] < 0.05]
        self.heel, self.toe = low[:, 2].min(), low[:, 2].max()
        self.long = self.toe - self.heel
        ankle = self.points[np.abs(self.points[:, 1] - 0.42 * self.long) < 0.008]
        self.pivot = np.array([ankle[:, 0].mean(), 0.42 * self.long, ankle[:, 2].max() + 0.012])

    def far(self, start, way):
        """How far the skin reaches in a direction from a point inside."""
        hit = self.tree.ray_cast(start.tolist(), way.tolist(), 0.4)
        return hit[3] if hit[0] is not None else 0.0


def rings(last: Last):
    """Planes from the top of the shaft to the toe: a point inside, the direction to the front (or up, over the foot), and how far along the boot."""
    levels = np.linspace(last.top, last.pivot[1] + 0.004, 12)[:-1]
    slabs = [last.points[np.abs(last.points[:, 1] - y) < 0.009] for y in levels]
    # a straight shaft: the middles of the leg on an even curve, not from the few points at each height
    middles = np.array([(p.min(0) + p.max(0)) / 2 for p in slabs])
    x, z = (np.polyval(np.polyfit(levels, middles[:, k], 2), levels) for k in (0, 2))
    out = [(np.array(c), np.array([0, 0, 1.0])) for c in zip(x, levels, z)]
    for a in np.radians([0, 12, 24, 36, 48, 60, 72, 82]):
        down = np.array([0, -np.sin(a), -np.cos(a)])
        lean = np.array([0, np.cos(a), -np.sin(a)])
        to = last.points - last.pivot
        near = last.points[(np.abs(to @ lean) < 0.009) & (to @ down > 0)]
        reach = (near - last.pivot) @ down
        middle = last.pivot + down * (reach.min() + reach.max()) / 2
        out.append((np.array([(near[:, 0].min() + near[:, 0].max()) / 2, middle[1], middle[2]]), -down))
    first = last.pivot[2] + 0.008
    for z in first + (last.toe - 0.004 - first) * np.array([0.10, 0.27, 0.44, 0.60, 0.74, 0.86, 0.95, 1.0]):
        p = last.points[(np.abs(last.points[:, 2] - z) < 0.009) & (last.points[:, 1] < last.pivot[1])]
        out.append((np.array([(p[:, 0].min() + p[:, 0].max()) / 2, p[:, 1].max() * 0.5, z]), np.array([0, 1.0, 0])))
    return out


def upper(last: Last, kind: Kind):
    turn = np.arange(AROUND + 1) / AROUND * 2 * np.pi - np.pi  # begins and ends at the heel, or under the foot
    planes = rings(last)
    side = np.array([1.0, 0, 0])
    radius = np.array([[last.far(c, unit(np.cos(t) * front + np.sin(t) * side)) for t in turn[:-1]] for c, front in planes])
    # leather spans toes and hollows
    for _ in range(3):
        even = 0.5 * radius + 0.25 * (np.roll(radius, 1, 1) + np.roll(radius, -1, 1))
        even[1:-1] = 0.6 * even[1:-1] + 0.2 * (even[2:] + even[:-2])
        radius = np.maximum(radius * 0.985, even)
    for _ in range(4):
        radius[1:10] = 0.5 * radius[1:10] + 0.25 * (radius[2:11] + radius[:9])
    at = np.zeros((len(planes), AROUND + 1, 3))
    for r, (c, front) in enumerate(planes):
        ankle = np.exp(-((r - 12.5) / 3.2) ** 2)
        shaft = smooth(10, 3, r)
        crease = ankle * kind.slack * (0.7 + 0.9 * np.sin(r * 2.3 + 1.1 * np.sin(turn[:-1] * 2)))
        crease += 0.0012 * kind.slack / 0.0045 * np.exp(-((r - 21.0) / 1.3) ** 2) * np.cos(np.pi * r) * smooth(1.6, 0.6, np.abs(turn[:-1]))
        far = radius[r] + kind.leather + crease + 0.003 * shaft * kind.slack / 0.0045
        ring = c + far[:, None] * (np.cos(turn[:-1])[:, None] * front + np.sin(turn[:-1])[:, None] * side)
        at[r, :-1] = ring
    # the toe: carried on beyond the foot and closed
    tip = at[-1].copy()
    middle = tip[:-1].mean(0)
    ends = []
    for grow, on in ((0.84, 0.45), (0.55, 0.85), (0.0, 1.0)):
        ring = middle + (at[-1] - middle) * [grow, grow * 0.92, 0] + [0, -0.006 * on, kind.toe * on + 0.004]
        ends.append(ring)
    at = np.concatenate([at, np.stack(ends)])
    front = smooth(last.toe - 0.30 * last.long, last.toe + kind.toe, at[..., 2]) * (at[..., 1] < 0.09)
    x0 = at[12:, :-1, 0].mean() + 0.008
    at[..., 0] += (x0 - at[..., 0]) * front * kind.point
    # a toe needs height inside the leather
    box = smooth(last.toe - 0.36 * last.long, last.toe - 0.12 * last.long, at[..., 2]) * (at[..., 1] < 0.12) * smooth(0.004, 0.016, at[..., 1])
    at[..., 1] += 0.011 * box * (1 - 0.6 * kind.point / 0.32)
    at[:, -1] = at[:, 0]
    at[..., 1] = np.where(at[..., 1] < 0.0045, 0.0015 + 0.003 * smooth(-0.02, 0.0045, at[..., 1]), at[..., 1])
    return at


def grid(rows, cols, first=0):
    r, c = np.meshgrid(np.arange(rows - 1), np.arange(cols - 1), indexing="ij")
    a = first + (r * cols + c).ravel()
    return np.concatenate([np.stack([a, a + cols, a + cols + 1], 1), np.stack([a, a + cols + 1, a + 1], 1)])


def sole(leather, last: Last, kind: Kind):
    """Welt, edge, a heel and a hollow under the arch."""
    rays = 34
    low = leather[leather[:, 1] < 0.018]
    c = np.array([(low[:, 0].min() + low[:, 0].max()) / 2, 0, (low[:, 2].min() + low[:, 2].max()) / 2])
    stretch = (np.ptp(low[:, 2])) / np.ptp(low[:, 0])
    p = np.stack([low[:, 0] - c[0], (low[:, 2] - c[2]) / stretch], 1)
    turn = np.arange(rays + 1) / rays * 2 * np.pi
    way = np.stack([np.sin(turn), np.cos(turn)], 1)
    # how far the leather reaches in every direction, evened a little; the waist of the foot stays narrow
    far, where = np.linalg.norm(p, axis=1), np.arctan2(p[:, 0], p[:, 1])
    off = np.abs((where[None] - turn[:-1, None] + np.pi) % (2 * np.pi) - np.pi)
    reach = np.array([(far * np.cos(o))[o < 0.26].max() for o in off])
    for _ in range(1):
        reach = np.maximum(reach, 0.5 * reach + 0.25 * (np.roll(reach, 1) + np.roll(reach, -1)))
    edge = way * np.append(reach, reach[0])[:, None]
    out = unit(edge)
    rows = []
    for more, y in ((-0.014, 0.0125), (-0.003, 0.0095), (kind.welt, 0.0070), (kind.welt + 0.0012, 0.003), (kind.welt, -0.004), (kind.welt - 0.001, -0.006), (kind.welt + 0.0006, -0.0075), (kind.welt - 0.0005, -SOLE + 0.0015), (kind.welt - 0.003, -SOLE)):
        q = edge + out * more
        z = c[2] + q[:, 1] * stretch
        share = (z - last.heel) / last.long
        arch = smooth(0.27, 0.31, share) * smooth(0.60, 0.42, share) * 0.009
        spring = 0.007 * smooth(0.80, 1.06, share)
        height = np.where(y < -0.007, y + arch * (1 if y < -0.012 else 0.3) + spring, y + spring * 0.6)
        rows.append(np.stack([c[0] + q[:, 0], height, z], 1))
    rows.append(np.stack([np.full(rays + 1, c[0]), np.full(rays + 1, -SOLE + 0.007), np.clip(rows[-1][:, 2], last.heel + 0.03, last.toe - 0.03)], 1))
    return np.stack(rows)


def cord(path, normal, thick):
    """A three-sided string along a path."""
    way = unit(np.gradient(path, axis=0))
    aside = unit(np.cross(way, normal))
    ring = [path + normal * thick * 1.5, path + aside * thick - normal * thick * 0.4, path - aside * thick - normal * thick * 0.4]
    return np.stack([ring[0], ring[1], ring[2], ring[0]], 1)


def laces(at):
    """Strings that cross over the front, from the instep to the top."""
    flat = at.reshape(-1, 3)
    rows, cols = at.shape[:2]
    from form import normals
    n = normals(flat, grid(rows, cols)).reshape(rows, cols, 3)
    n *= np.sign((n[2, cols // 2] * [0, 0, 1]).sum())
    middle = cols // 2
    far = np.append(0, np.cumsum(np.linalg.norm(np.diff(at[:, middle], axis=0), axis=1)))
    begin, end = far[1] * 0.4, far[21]
    count = LACES
    places = np.linspace(begin, end, count)

    def spot(d, across):
        r = np.interp(d, far, np.arange(rows))
        i, t = min(int(r), rows - 2), r - min(int(r), rows - 2)
        line, up = at[i] * (1 - t) + at[i + 1] * t, n[i] * (1 - t) + n[i + 1] * t
        s = np.append(0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1)))
        s -= s[middle]
        return np.array([np.interp(across, s, line[:, k]) for k in range(3)]), unit(np.array([np.interp(across, s, up[:, k]) for k in range(3)]))
    out = []
    for a, b in zip(places, places[1:]):
        for s in (1, -1):
            steps = [spot(a + (b - a) * t, s * 0.017 * (1 - 2 * t)) for t in np.linspace(0, 1, 5)]
            lift = np.array([0.0002, 0.0022, 0.0030 if s > 0 else 0.0016, 0.0022, 0.0002])[:, None]
            normal = np.array([q[1] for q in steps])
            out.append(cord(np.array([q[0] for q in steps]) + normal * lift, normal, 0.0017))
    return out


def lengths(rows):
    """Metres round (0 in the middle) and along a grid of points: its place on the leather."""
    around = np.append(np.zeros((len(rows), 1)), np.cumsum(np.linalg.norm(np.diff(rows, axis=1), axis=2), axis=1), axis=1)
    around -= around[:, -1:] / 2
    along = np.append(0, np.cumsum(np.linalg.norm(np.diff(rows, axis=0), axis=2).mean(1)))
    return np.stack([around, np.repeat(-along[:, None], rows.shape[1], 1)], -1)


def build(name, f: Form, seen):
    """seen: the flat layout of the first form, which all others share."""
    kind, last = KINDS[name], Last(f)
    leather = upper(last, kind)
    under = sole(leather.reshape(-1, 3), last, kind)
    parts = [("upper", leather), ("sole", under)] + [("cord", c) for c in (laces(leather) if kind.laces else [])]
    points, piece, tris, sewn, flat, names, edges = [], [], [], [], [], [], {}
    count, cords = 0, 0
    line = np.append(0, np.cumsum(np.linalg.norm(np.diff(leather, axis=0), axis=2).mean(1)))
    wide = np.linalg.norm(np.diff(leather, axis=1), axis=2).sum(1) / 2
    middle = np.append(0, np.cumsum(np.linalg.norm(np.diff(leather[:, AROUND // 2], axis=0), axis=1)))
    about = {"ring": line, "half": wide, "laced": kind.laces, "lace": (line[21] - 0.4 * line[1]) / (LACES - 1) if middle[21] else 0}
    for s, way in (("l", 1), ("r", -1)):
        for tag, rows in parts:
            label = f"{tag}_{s}"
            if label not in names:
                names.append(label)
            r, c = rows.shape[:2]
            number = count + np.arange(r * c).reshape(r, c)
            t = grid(r, c, count)
            p = rows.reshape(-1, 3)
            face = np.cross(p[t[:, 1] - count] - p[t[:, 0] - count], p[t[:, 2] - count] - p[t[:, 0] - count])
            outward = (face * (p[t - count].mean(1) - p.mean(0))).sum()
            if tag == "upper":
                outward = (face[: 2 * AROUND] * (p[t[: 2 * AROUND] - count].mean(1) - rows[0].mean(0))).sum()
            t = t if (outward > 0) == (way > 0) else t[:, ::-1]
            uv = lengths(rows).reshape(-1, 2)
            if tag == "cord":
                uv = uv * [1, 1] + [0.02 * cords, 0]
                cords += 1
            uv = uv * [way, 1]
            points.append(p * [way, 1, 1])
            piece.append(np.full(r * c, names.index(label)))
            tris.append(t)
            flat.append(uv)
            sewn.append(np.stack([number[:, 0], number[:, -1]], 1))
            if tag == "upper":
                edges[f"edge:{label}:top"] = number[0]
                sewn.append(np.stack([np.full(c - 1, number[-1, 0]), number[-1, 1:]], 1))
            count += r * c
    points, tris, sewn = np.concatenate(points), np.concatenate(tris), np.concatenate(sewn)
    flat = seen if seen is not None else np.concatenate(flat)
    piece = np.concatenate(piece)
    area = np.linalg.norm(np.cross(points[tris[:, 1]] - points[tris[:, 0]], points[tris[:, 2]] - points[tris[:, 0]]), axis=1)
    if seen is None:
        build.keep = area > 1e-9
    tris = tris[build.keep]
    folder = WORK / "draped"
    folder.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(folder / f"{name}-{f.number}.npz", at=points, flat=flat, piece=piece, coarse=tris, fine=tris, coarse_count=count, sewn=sewn, stiff=np.zeros(count), names=np.array(names), resting=1, **{f"about:{k}": v for k, v in about.items()}, **edges)
    print(f"{name} on {f.name}: {count} points, {len(tris)} triangles", flush=True)
    return flat


if __name__ == "__main__":
    for made in KINDS:
        sheet = None
        for number in range(6):
            sheet = build(made, Form(number), sheet)
