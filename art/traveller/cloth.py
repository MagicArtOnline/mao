"""Tailoring: a sheet of cloth is a smooth grid of places; here it gets a thickness, a raised trim along its edges and a lining.

A sheet runs along v (rows, 0 at the top) and across u (columns). Closed sheets go round the body, u = 0 in front, a quarter at his left.
"""
from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass

import numpy as np
from scipy.interpolate import PchipInterpolator

import shape
from glb import Surface, joined
from patches import Patches, nowhere
from relief import Ground, Relief
from shape import smooth
from tokens import COLOURS

patches = Patches()
detail = 1.0  # of the level that is being made: how many rows and columns of what is asked for

Weigh = Callable[[np.ndarray, np.ndarray, np.ndarray], np.ndarray]  # points, u, v to weights


@dataclass
class Sheet:
    grid: np.ndarray  # rows x columns x 3, the outer face
    closed: bool = False

    def __post_init__(self):
        g = np.concatenate([self.grid, self.grid[:, :1]], axis=1) if self.closed else self.grid
        up = np.gradient(g, axis=0)
        across = np.gradient(g, axis=1)
        if self.closed:
            across[:, 0] = across[:, -1] = (g[:, 1] - g[:, -2]) / 2
        n = np.cross(up, across)
        self.full, self.out = g, n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)

    def at(self, u: np.ndarray, v: np.ndarray, what: str = "full") -> np.ndarray:
        g = getattr(self, what)
        r, c = np.clip(v, 0, 1) * (g.shape[0] - 1), np.clip(u, 0, 1) * (g.shape[1] - 1)
        i, j = np.minimum(r.astype(int), g.shape[0] - 2), np.minimum(c.astype(int), g.shape[1] - 2)
        fr, fc = (r - i)[..., None], (c - j)[..., None]
        return (g[i, j] * (1 - fr) + g[i + 1, j] * fr) * (1 - fc) + (g[i, j + 1] * (1 - fr) + g[i + 1, j + 1] * fr) * fc

    def size(self) -> tuple[float, float]:
        """Mean width and length in metres."""
        return (np.linalg.norm(np.diff(self.full, axis=1), axis=-1).sum(axis=1).mean(), np.linalg.norm(np.diff(self.full, axis=0), axis=-1).sum(axis=0).mean())


@dataclass
class Trim:
    colour: str = "trim"
    low: float = 0.0  # metres of trim along each edge
    high: float = 0.0
    sides: float = 0.0
    rise: float = 0.0022


def _steps(count: int, first: float, last: float) -> tuple[np.ndarray, np.ndarray]:
    """Shares along one direction with a doubled row where a trim begins, and which of them belong to a trim."""
    inner = np.linspace(first, 1 - last, count)
    rows, trim = list(inner), [False] * count
    if first > 0:
        rows, trim = [0.0, first] + rows, [True] * 2 + trim
    if last > 0:
        rows, trim = rows + [1 - last, 1.0], trim + [True] * 2
    return np.array(rows), np.array(trim)


def sew(sheet: Sheet, weigh: Weigh, main: str, rows: int, cols: int, trim: Trim | None = None, lining: str | None = None, thick: float = 0.004,
        shade: Callable[[np.ndarray, np.ndarray], np.ndarray] | None = None, material: str = "cloth", gloss: float = 0.0, tint: Callable | None = None,
        drawn: Callable | None = None, relief: Relief | None = None, name: str = "") -> Surface:
    """gloss: 0 cloth, 0.5 leather, 1 metal. drawn: how strongly the pattern of lines shows at u, v. relief: its folds and seams, drawn
    under a name of its own on the picture of the folds; the big ones bend the sheet itself too."""
    trim = trim or Trim()
    rows, cols = max(round(rows * detail), 3), max(round(cols * detail), 6)
    wide, long = sheet.size()
    v, tv = _steps(rows, trim.high / long, trim.low / long)
    u, tu = _steps(cols, trim.sides / wide, trim.sides / wide)
    uu, vv = np.meshgrid(u, v)
    is_trim = tv[:, None] | tu[None]
    base, out = sheet.at(uu, vv), sheet.at(uu, vv, "out")
    out /= np.maximum(np.linalg.norm(out, axis=-1, keepdims=True), 1e-9)
    rise = is_trim * trim.rise
    if relief:
        patches.place(name, relief + hems(trim), wide, long, sheet.closed)
        folds = relief.at(Ground(uu, vv, wide, long, sheet.closed))[0]
        base = base + out * folds[..., None]
    outer = base + out * rise[..., None]
    n_rows, n_cols = uu.shape
    i, j = np.meshgrid(np.arange(n_rows - 1), np.arange(n_cols - 1), indexing="ij")
    quads = np.stack([i * n_cols + j, (i + 1) * n_cols + j, (i + 1) * n_cols + j + 1, i * n_cols + j + 1], axis=-1).reshape(-1, 4)
    flat_trim = is_trim.ravel()
    of_trim = flat_trim[quads].any(axis=1)
    paint = shade(uu, vv) if shade else np.ones_like(uu)

    around, down = uu.ravel(), vv.ravel()

    def part(points, normals, faces, colour, dark, us, vs, inside=False) -> Surface:
        rgb = np.tile(COLOURS[colour], (len(points), 1))
        if tint is not None and colour == main:
            rgb = np.clip(rgb * tint(us, vs)[:, None], 0, 1)
        uv = np.stack([us * wide, vs * long], axis=1)
        tris, points, normals, rgb, dark, weights, uv = shape.compact(shape.triangles(faces), points, normals, rgb, dark, weigh(points, us, vs), uv)
        line = drawn(uv[:, 0] / wide, uv[:, 1] / long) if drawn is not None and colour == main else np.zeros(len(points))
        spot = patches.uv(name, uv[:, 0], uv[:, 1]) if relief else nowhere(len(points))
        if inside:
            uv = -uv  # seen from the inside a ridge is a valley: against the run of these the shader turns the lean round
        kind = np.stack([np.full(len(points), gloss), line], axis=1)
        return Surface(material, points, normals, tris, uv, weights, np.concatenate([rgb, dark[:, None]], axis=1), kind, spot)
    flat_o, flat_i, flat_n = outer.reshape(-1, 3), (base - out * thick).reshape(-1, 3), out.reshape(-1, 3)
    parts = [part(flat_o, flat_n, quads[~of_trim], main, paint.ravel(), around, down)]
    if of_trim.any():
        parts.append(part(flat_o, flat_n, quads[of_trim], trim.colour, paint.ravel(), around, down))
    # the edge itself, then the inner face
    first, left = np.arange(n_cols), np.arange(n_rows) * n_cols
    lines = [first[::-1], first + (n_rows - 1) * n_cols] + ([] if sheet.closed else [left, left[::-1] + n_cols - 1])
    for line in lines:
        a, b = flat_o[line], flat_i[line]
        k = np.arange(len(line) - 1)
        n = np.cross(b - a, np.gradient((a + b) / 2, axis=0))
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        faces = np.stack([k, k + len(line), k + len(line) + 1, k + 1], axis=1)
        parts.append(part(np.concatenate([a, b]), np.concatenate([n, n]), faces, trim.colour if of_trim.any() else main, np.full(2 * len(line), 0.85),
                          np.tile(around[line], 2), np.tile(down[line], 2)))
    if lining:
        parts.append(part(flat_i, -flat_n, quads[:, ::-1], lining, 0.55 * paint.ravel(), around, down, True))
    return joined(parts)


def hems(trim: Trim) -> Relief:
    """The line where a trim is sewn on."""
    def draw(g: Ground):
        x, y = g.u * g.wide, g.v * g.long
        away = [np.abs(d - at) for d, at in ((x, trim.sides), (g.wide - x, trim.sides), (y, trim.high), (g.long - y, trim.low)) if at > 0]
        if not away:
            return 0.0, 0.0, 0.0
        near = np.min(away, axis=0)
        return -0.0012 * np.exp(-(near / 0.0018) ** 2), -0.5 * np.exp(-(near / 0.0020) ** 2), 0.0
    return Relief([draw])


# ---------------------------------------------------------------- places for sheets

def table(rows: list[tuple], v: np.ndarray) -> np.ndarray:
    k = np.array(rows, float)
    return PchipInterpolator(np.linspace(0, 1, len(k)), k)(v)


def round_body(rows: list[tuple], columns: int = 96, count: int = 80, start=0.0, end=1.0, square: float = 2.3) -> np.ndarray:
    """Rings round the body: height, half width, front, back (places on z). start..end: the part of a turn, 0 in front, by his left;
    either may be a row of (height, share) pairs."""
    v = np.linspace(0, 1, count)
    y, wide, front, back = table(rows, v).T
    closed = np.isscalar(start) and np.isscalar(end) and start == 0.0 and end == 1.0
    first, last = (np.full(count, e) if np.isscalar(e) else np.interp(-y, [-k[0] for k in e], [k[1] for k in e]) for e in (start, end))
    u = first[:, None] + (last - first)[:, None] * np.linspace(0, 1, columns, endpoint=not closed)[None]
    a = u * 2 * np.pi
    c, s = np.cos(a), np.sin(a)
    c, s = np.sign(c) * np.abs(c) ** (2 / square), np.sign(s) * np.abs(s) ** (2 / square)
    middle, deep = (front + back) / 2, (front - back) / 2
    x = wide[:, None] * s
    z = middle[:, None] + deep[:, None] * c
    return np.stack(np.broadcast_arrays(x, y[:, None], z), axis=-1).copy()


def along(path: np.ndarray, rows: list[tuple], front: np.ndarray, columns: int = 64, count: int = 90) -> np.ndarray:
    """Rings along a curve through places: how far to the front, the back, his left and his right of it."""
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]) 
    line = PchipInterpolator(run / run[-1], path)(np.linspace(0, 1, count))
    for _ in range(40):
        line[1:-1] = 0.5 * line[1:-1] + 0.25 * (line[:-2] + line[2:])
    way = np.gradient(line, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    ahead = front - way * (way @ front)[:, None]
    ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
    side = np.cross(way, ahead)
    v = np.linspace(0, 1, count)
    f, b, l, r = table(rows, v).T
    u = np.arange(columns) / columns
    c, s = np.cos(u * 2 * np.pi), np.sin(u * 2 * np.pi)
    c = c[None] * (np.where(c[None] > 0, f[:, None], b[:, None]))
    s = s[None] * (np.where(s[None] > 0, l[:, None], r[:, None]))
    # counted so that the outer face looks outwards
    return (line[:, None] + ahead[:, None] * c[..., None] + side[:, None] * s[..., None])[:, -np.arange(columns) % columns]


def mirror(s: Surface, swap: np.ndarray) -> Surface:
    """The other side of him; swap tells for each bone its fellow."""
    m = np.array([-1, 1, 1])
    return Surface(s.material, s.points * m, s.normals * m, s.triangles[:, ::-1], s.uv, s.weights[:, swap], s.colour, s.uv2, s.uv3, dict(s.shapes))


def ribbon(path: np.ndarray, out: np.ndarray, wide: float, thick: float, weigh: Weigh, colour: str, gloss: float = 0.5, count: int = 60, closed: bool = False, rise: float = 0.0) -> Surface:
    """A belt, strap or cord along a curve; out tells where its flat side looks."""
    count = max(round(count * detail), 6)
    p = path[::max(round(1 / detail), 1)] if len(path) > 40 else PchipInterpolator(np.linspace(0, 1, len(path)), path)(np.linspace(0, 1, count))
    o = np.broadcast_to(out, p.shape) if out.ndim == 1 else out if len(out) == len(p) else PchipInterpolator(np.linspace(0, 1, len(out)), out)(np.linspace(0, 1, len(p)))
    way = np.roll(p, -1, 0) - np.roll(p, 1, 0) if closed else np.gradient(p, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    o = o - way * (o * way).sum(axis=1, keepdims=True)
    o /= np.linalg.norm(o, axis=1, keepdims=True)
    side = np.cross(way, o)
    # a flat section with soft edges
    section = np.array([(-0.5, 0.0), (-0.5, 0.65), (-0.38, 1.0), (0.38, 1.0), (0.5, 0.65), (0.5, 0.0)])
    bend = np.array([(-1, 0.1), (-0.75, 0.65), (-0.2, 1), (0.2, 1), (0.75, 0.65), (1, 0.1)])
    q = p[:, None] + side[:, None] * (section[:, 0] * wide)[None, :, None] + o[:, None] * (section[:, 1] * thick + rise)[None, :, None]
    n = side[:, None] * bend[None, :, :1] + o[:, None] * bend[None, :, 1:]
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    k, m = len(p), len(section)
    i, j = np.meshgrid(np.arange(k if closed else k - 1), np.arange(m - 1), indexing="ij")
    i2 = (i + 1) % k
    quads = np.stack([i * m + j, i * m + j + 1, i2 * m + j + 1, i2 * m + j], axis=-1).reshape(-1, 4)
    tris = shape.triangles(quads)
    points, normals = q.reshape(-1, 3), n.reshape(-1, 3)
    c = points[tris]
    if (np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]) * normals[tris].mean(axis=1)).sum() < 0:
        tris = tris[:, ::-1]
    v = np.repeat(np.linspace(0, 1, k), m)
    rgba = np.tile([*COLOURS[colour], 1.0], (len(points), 1))
    return Surface("cloth", points, normals, tris, np.zeros((len(points), 2)), weigh(points, 0 * v, v), rgba, np.stack([np.full(len(points), gloss), 0 * v], axis=1), nowhere(len(points)))


def lump(middle, size, turn: np.ndarray, weigh: Weigh, colour: str, gloss: float, square: float = 6.0, cols: int = 20, rows: int = 10) -> Surface:
    """A rounded block (a pouch, a buckle, a button): half sizes along the columns of turn."""
    cols, rows = max(round(cols * detail), 6), max(round(rows * detail), 4)
    a, b = np.arange(cols) * 2 * np.pi / cols, np.linspace(-np.pi / 2, np.pi / 2, rows)
    p_ = lambda t: np.sign(t) * np.abs(t) ** (2 / square)
    aa, bb = np.meshgrid(a, b)
    unit = np.stack([p_(np.cos(bb)) * p_(np.cos(aa)), p_(np.cos(bb)) * p_(np.sin(aa)), p_(np.sin(bb))], axis=-1)
    n = np.sign(unit) * np.abs(unit) ** (square - 1) / np.array(size)
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-12)
    points, normals = (unit * size @ turn.T + middle).reshape(-1, 3), (n @ turn.T).reshape(-1, 3)
    i, j = np.meshgrid(np.arange(rows - 1), np.arange(cols), indexing="ij")
    quads = np.stack([i * cols + j, i * cols + (j + 1) % cols, (i + 1) * cols + (j + 1) % cols, (i + 1) * cols + j], axis=-1).reshape(-1, 4)
    tris = shape.triangles(quads if np.linalg.det(turn) > 0 else quads[:, ::-1])
    v = np.zeros(len(points))
    return Surface("cloth", points, normals, tris, np.zeros((len(points), 2)), weigh(points, v, v), np.tile([*COLOURS[colour], 1.0], (len(points), 1)), np.stack([v + gloss, v], axis=1), nowhere(len(points)))


def facing(way: np.ndarray, up: np.ndarray = np.array([0.0, 1, 0])) -> np.ndarray:
    """Columns: across, up, out along way."""
    z = way / np.linalg.norm(way)
    x = np.cross(up, z)
    x /= np.linalg.norm(x)
    return np.stack([x, np.cross(z, x), z], axis=1)
