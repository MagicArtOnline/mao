"""What a needle, a knife or a knitting pattern adds to a garment: drawn as height (metres) over the flat pieces, so it costs no triangles.

Every function gets the flat place (u, v in metres) of many points of one piece and what that piece's outline measures; it gives back height and
how much light is lost there (0 to 1)."""
from __future__ import annotations

import numpy as np

from form import smooth

STITCH = 0.0046
# metres one point of the picture shows; bake.py sets it. Nothing is drawn finer than that
grid = 0.001


def line(d, half=0.0011):
    """A thin line; where the picture is coarse it is wider and fainter instead of broken."""
    wide = max(half, 0.8 * grid)
    return np.exp(-(d / wide) ** 2) * half / wide


def step(d):
    wide = max(0.0011, grid)
    return smooth(-wide, wide, d)


def seam(d, along, raised=0.0010):
    """The edge of a piece laid on another at d = 0 (it lies where d > 0), with a row of stitches 3.5 mm inside."""
    edge = raised * step(d)
    thread = line(d - 0.0036, 0.0010) * (0.5 + 0.5 * np.cos(along / STITCH * 2 * np.pi) if grid < STITCH / 4 else 0.5)
    return edge - 0.0005 * line(d - 0.0036, 0.0016) + 0.0007 * thread, 0.35 * line(d + 0.0012, 0.0016) + 0.12 * line(d - 0.0036, 0.0014)


def add(*parts):
    return sum(p[0] for p in parts), sum(p[1] for p in parts)


def within(value, only):
    return value[0] * only, value[1] * only


def ribs(u, wide=0.0062):
    wave = np.cos(u / wide * 2 * np.pi)
    return 0.0011 * wave, 0.32 * smooth(0.0, -1.0, wave)


def pocket(u, v, x, y, wide, high):
    """A patch pocket with its middle top at x, y and rounded lower corners."""
    du, dv = np.abs(u - x), y - v
    side = wide / 2 - 0.012 * smooth(high - 0.03, high, dv) - du
    d = np.minimum(np.minimum(side, dv), high - dv)
    inside = d > -0.004
    body = seam(np.minimum(side, high - dv), u + v)
    top = within((0.0004 * smooth(0.016, 0.014, dv), 0.10 * line(dv - 0.015)), d > 0)
    opening = (0.0009 * smooth(-0.001, 0.001, dv), 0.5 * line(dv + 0.0008, 0.0016))
    ok = inside & (dv > -0.004)
    return within(add(within(body, dv > 0), within(top, d > 0), within(opening, side > 0)), ok)


def shirt(name, u, v, box):
    if not name.startswith("front"):
        return None
    # a slit with a placket below the neck
    neck, long = box["neck_y"], 0.17
    d, down = np.abs(u) - 0.0, neck - v
    band = seam(np.minimum(0.0135 - np.abs(u), long - down), v)
    slit = (-0.0012 * line(u - 0.0125, 0.0010), 0.45 * line(u - 0.0125, 0.0014))
    end = (0.0, 0.18 * line(down - long + 0.022, 0.0010) * (np.abs(u) < 0.013))
    return within(add(band, within(slit, down < long - 0.02), end), (d < 0.018) & (down < long + 0.004))


def jumper(name, u, v, box):
    return ribs(u) if name.startswith(("rib", "cuff")) else None


def trousers(name, u, v, box):
    if name == "waistband":
        h = box["high"]
        loops = sum(within(add(seam(0.0065 - np.abs(u - x), v)), np.abs(u - x) < 0.009) [0] for x in np.linspace(0.10, box["wide"] - 0.10, 6))
        return 0.9 * loops + 0.0005 * line(v - 0.004) - 0.0004 * line(v - h + 0.004), 0.15 * line(v - 0.004) + 0.15 * line(v - h + 0.004)
    side = 1 if name.endswith("_l") else -1
    x, top = u * side, box["top"]
    if name.startswith("front"):
        # a slanted pocket at the side, and the fly
        wide = box["wide"]
        slant = (x - (wide - 0.055)) + (top - v) * -0.27
        hand = within((-0.0014 * line(slant, 0.0012) + 0.0005 * smooth(-0.001, 0.001, -slant) * smooth(-0.012, -0.010, slant), 0.6 * line(slant, 0.0018) + 0.12 * line(slant + 0.006, 0.0012)), (top - v < 0.155) & (top - v > -0.02))
        fly = within((0.0004 * line(x - 0.030, 0.0012), 0.16 * line(x - 0.030, 0.0012)), top - v < 0.15) if side > 0 else (0.0, 0.0)
        return add(hand, fly)
    # drawn as worn: back pieces are mirrored, so their middle seam is on the other side
    return pocket(-x, v, 0.085, top - 0.075, 0.115, 0.13) if x.size else None


def coat(name, u, v, box):
    if name.startswith("front"):
        side = 1 if name.endswith("_l") else -1
        x = u * side
        facing = (0.0004 * smooth(-0.001, 0.001, 0.062 - x), 0.10 * line(x - 0.062, 0.0014))
        flap_y = box["waist"] - 0.10
        cloth = pocket(x, v, 0.165, flap_y, 0.15, 0.17)
        flap = within(add(seam(np.minimum(np.minimum(0.082 - np.abs(x - 0.165), 0.055 - (flap_y + 0.012 - v)), flap_y + 0.012 - v), u + v, 0.0016)), (np.abs(x - 0.165) < 0.086) & (v < flap_y + 0.014) & (v > flap_y - 0.047))
        return add(facing, cloth, flap)
    if name == "back":
        return -0.0007 * line(u, 0.0010) + 0.0003 * line(np.abs(u) - 0.0045, 0.0010), 0.30 * line(u, 0.0016)
    return None


def footwear(name, u, v, box):
    if not name.startswith("upper"):
        return None
    ring, laced = box["ring"], box["laced"]
    along, half = -v, np.interp(-v, ring, box["half"])
    a = np.abs(u)
    out = [(0.0, 0.0)]
    end = ring[21] if laced else ring[15]
    if laced:
        # two stays with eyelets, the tongue lower between them
        stay = np.minimum(0.030 - a, end + 0.006 - along)
        out.append(within(seam(stay, along), a < 0.036))
        out.append(within((-0.0022 * smooth(0.0105, 0.0085, a), 0.55 * smooth(0.0115, 0.0085, a)), along < end))
        far = np.hypot(a - 0.0175, (along - ring[1] * 0.4 + 0.5 * box["lace"]) % box["lace"] - 0.5 * box["lace"])
        out.append(within((0.0010 * line(far - 0.0036, 0.0012) - 0.0015 * line(far, 0.0022), 0.7 * line(far, 0.0024)), along < end + 0.004))
    else:
        out.append(within(seam(end - along + 0.10 * a, u), along < ring[19]))
    cap = along - ring[22] + 2.2 * a ** 2 / 0.05 * 0.4
    out.append(within(add(seam(cap, u), within((0.0, 0.14 * line(cap - 0.007, 0.0012)), True)), along > ring[20]))
    out.append(within(seam(0.017 - (half - a), along), along < ring[13]))
    quarter = along - ring[14] - (half - a) * 0.55
    out.append(within(seam(-quarter, u + v), (a > 0.034) & (along > ring[12])))
    return add(*out)


ALL = {"shirt": shirt, "jumper": jumper, "trousers": trousers, "coat": coat, "boots": footwear, "shoes": footwear}
