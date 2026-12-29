"""The three pictures of the head: tone (blood, pigment, shine, pores), form (small relief, roundness, shade, kind of pores) and
lines (furrows of forehead, frown, eyes, smile). Numbers of places are read from the unrolled average head."""
from __future__ import annotations

import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter, minimum_filter

from noise import space_noise
from paint import Canvas
from surface import Unrolled, smooth

NOTHING = 0.3  # value of a line picture where the skin is even; below it the skin is raised
RELIEF = 0.0003  # metres from 0 to 1 in the relief of form


def blur(a: np.ndarray, size: float) -> np.ndarray:
    return gaussian_filter(a, size, mode=("nearest", "wrap"))


def filled(a: np.ndarray, here: np.ndarray) -> np.ndarray:
    """Values run on over holes (eyes, mouth), so that no edge bleeds in."""
    at = distance_transform_edt(~here, return_distances=False, return_indices=True)
    return a[tuple(at)]


def tone(c: Canvas, s: Unrolled, lips: np.ndarray) -> np.ndarray:
    s_ = c.spot
    wander = 0.45 + 1.1 * space_noise(s.rest, 75, 1)
    fine = 0.8 + 0.4 * space_noise(s.rest, 210, 2)
    blood = 0.50 * s_(0.049, 0.7010, 0.022, 0.015, -0.15) + 0.36 * s_(0.064, 0.690, 0.026, 0.024)
    blood += 0.62 * s_(0, 0.6960, 0.0125, 0.0095) + 0.62 * s_(0.0150, 0.6925, 0.0045, 0.0075) + 0.18 * s_(0, 0.715, 0.009, 0.016)
    blood += 0.34 * s_(0, 0.6320, 0.016, 0.0085) + 0.14 * s_(0, 0.775, 0.045, 0.012)
    blood += 0.42 * s_(0.032, 0.7355, 0.014, 0.0040) + 0.42 * s_(0.031, 0.7215, 0.014, 0.0035) + 0.40 * s_(0.0185, 0.7270, 0.0040, 0.0050)
    blood += 0.75 * smooth(0.3, 0.9, s.ears) + 0.30 * s_(0, 0.661, 0.033, 0.0135) + 0.25 * s_(0, 0.600, 0.045, 0.014)
    blood -= 0.22 * s_(0.017, 0.672, 0.010, 0.006) + 0.16 * s_(0.036, 0.655, 0.012, 0.014)  # paler beside the mouth
    pigment = 0.5 + 0.10 * s_(0.031, 0.7180, 0.015, 0.0045) + 0.10 * s_(0.030, 0.7385, 0.015, 0.0050) + 0.12 * s_(0.0165, 0.7300, 0.0065, 0.0075)
    pigment += 0.07 * s_(0, 0.785, 0.055, 0.014) + 0.06 * s_(0, 0.668, 0.022, 0.007) + 0.08 * s_(0.029, 0.6595, 0.006, 0.006) + 0.05 * s_(0, 0.648, 0.016, 0.004)
    pigment += 0.10 * (space_noise(s.rest, 70, 3) - 0.5) - 0.05 * s_(0.045, 0.7100, 0.014, 0.006)
    # shine: nose and its wings most, forehead, lids, chin, cheekbones; the sides of the face are dry
    shine = 0.34 + 0.34 * s_(0, 0.7050, 0.0095, 0.022) + 0.30 * s_(0.013, 0.6930, 0.006, 0.007) + 0.24 * s_(0, 0.777, 0.034, 0.016)
    shine += 0.22 * s_(0.031, 0.7365, 0.015, 0.0035) + 0.18 * s_(0, 0.632, 0.013, 0.010) + 0.20 * s_(0.050, 0.7120, 0.014, 0.008) + 0.12 * s_(0, 0.6735, 0.018, 0.003)
    shine += 0.20 * (space_noise(s.rest, 95, 4) - 0.5) + 0.16 * (space_noise(s.rest, 300, 5) - 0.5)
    pores = 0.40 + 0.60 * np.clip(s_(0, 0.7000, 0.020, 0.016) + 0.95 * s_(0.034, 0.6990, 0.017, 0.017) + 0.55 * s_(0, 0.775, 0.045, 0.018) + 0.5 * s_(0, 0.632, 0.020, 0.012), 0, 1)
    pores *= 1 - 0.75 * np.clip(s_(0.031, 0.7284, 0.020, 0.0095), 0, 1)
    pores *= 1 - 0.5 * smooth(0.3, 0.9, s.ears)
    return np.stack([np.clip(blood, 0, 1) * wander * fine * (1 - 0.6 * lips), pigment, shine, pores], axis=2)


def lip_folds(c: Canvas, s: Unrolled, lips: np.ndarray) -> np.ndarray:
    """Folds from the inner line of the lips outwards, fanned, of uneven spacing and length. 0 none, 1 deep."""
    rng = np.random.default_rng(7)
    result = np.zeros(c.x.shape)
    for side, middle, count in ((1, 0.6612, 30), (-1, 0.6600, 34)):
        places = np.linspace(-0.0245, 0.0245, count) + rng.normal(0, 0.0004, count)
        for i, x in enumerate(places):
            reach = 0.0085 * np.sqrt(max(0.05, 1 - (x / 0.0265) ** 2)) * rng.uniform(0.45, 1.0)
            fan = x * rng.uniform(0.10, 0.22)
            bend = rng.normal(0, 0.00035)
            start = rng.uniform(0.0, 0.0012)
            line = [(x, middle + side * start), (x + 0.5 * fan + bend, middle + side * (start + 0.5 * reach)), (x + fan, middle + side * (start + reach))]
            result = np.maximum(result, c.furrow(line, rng.uniform(0.00022, 0.00042), rng.uniform(0.35, 1.0), 100 + i, 0.0))
    return result * lips


def form(c: Canvas, s: Unrolled, lips: np.ndarray) -> np.ndarray:
    relief = np.zeros(c.x.shape)
    relief -= 0.55 * lip_folds(c, s, lips)
    relief += 0.22 * lips * (space_noise(s.rest, 420, 9) - 0.5)
    # the thin skin of the lids lies in tiny folds along the eye
    for k, (high, deep) in enumerate(((0.7375, 0.16), (0.7392, 0.12), (0.7178, 0.20), (0.7160, 0.16), (0.7142, 0.12))):
        up = 1 if high > 0.728 else -1
        for side in (1, -1):
            relief -= c.furrow([(side * 0.0195, high - up * 0.0028), (side * 0.025, high - 0.0005 * up), (side * 0.033, high), (side * 0.0425, high - up * 0.0022)], 0.00032, deep, 40 + 2 * k + side)
    curve = blur(filled(s.curve, s.here), 4)
    # strength of light that comes round an edge: 1 / radius, kept as a root for more steps near flat skin
    bend = np.sqrt(np.clip(blur(np.abs(curve), 9) / 250, 0, 1))
    sky = filled(s.sky, s.here)
    sky = np.maximum(sky, sky[:, ::-1])  # the inside of one nostril shows through the wing; the other side is right
    wings = c.spot(0.0095, 0.6862, 0.0075, 0.0045)  # little light turns the corner at the edge of a nostril
    sky = sky + smooth(0.35, 0.7, wings) * (blur(minimum_filter(sky, 13), 2) - sky)
    shade = sky * (1 - 0.35 * np.clip(-curve / 260, 0, 1)) * (1 - 0.45 * c.spot(0.0262, 0.6606, 0.0034, 0.0022))
    pits = np.clip(c.spot(0, 0.700, 0.022, 0.018) + c.spot(0.036, 0.699, 0.020, 0.018) + 0.6 * c.spot(0, 0.632, 0.022, 0.012) + 0.35 * c.spot(0, 0.775, 0.04, 0.02), 0, 1)
    return np.stack([0.5 + relief, bend, blur(shade, 1), pits], axis=2)


def lines(c: Canvas) -> np.ndarray:
    fields = np.zeros((*c.x.shape, 4))
    seed = [200]

    def draw(channel, points, wide, deep, both=True):
        for side in (1, -1) if both else (1,):
            seed[0] += 1
            move = np.random.default_rng(seed[0]).normal(0, 0.00035, (len(points), 2))
            made = c.furrow([(side * x + mx, y + my) for (x, y), (mx, my) in zip(points, move)], wide, deep, seed[0])
            old = fields[..., channel]
            fields[..., channel] = np.where(np.abs(made) > np.abs(old), made, old)

    # forehead: long waves that break off, not ruled lines
    for high, half, wide, deep in ((0.7660, 0.024, 0.00075, 0.50), (0.7715, 0.043, 0.00095, 0.95), (0.7772, 0.050, 0.00100, 1.0), (0.7832, 0.045, 0.00095, 0.85), (0.7893, 0.034, 0.00080, 0.55)):
        draw(0, [(-half, high - 0.0024), (-0.62 * half, high + 0.0006), (-0.2 * half, high - 0.0004), (0.05 * half, high - 0.0011)], wide, deep, False)
        draw(0, [(-0.1 * half, high - 0.0005), (0.25 * half, high - 0.0003), (0.65 * half, high + 0.0009), (half, high - 0.0022)], wide, deep * 0.95, False)
    for high, half, deep in ((0.6010, 0.052, 0.55), (0.5915, 0.060, 0.45)):  # rings of the neck
        draw(0, [(-half, high + 0.004), (-0.5 * half, high), (0, high - 0.0014), (0.5 * half, high), (half, high + 0.0042)], 0.0009, deep, False)
    # frown: two upright furrows, a shorter one beside them, one across the root of the nose, and folds down the sides of the nose
    draw(1, [(0.0068, 0.7455), (0.0078, 0.7530), (0.0070, 0.7600), (0.0052, 0.7680)], 0.00095, 1.0)
    draw(1, [(0.0125, 0.7560), (0.0135, 0.7610), (0.0122, 0.7665)], 0.00080, 0.5)
    draw(1, [(-0.0065, 0.7392), (0, 0.7380), (0.0065, 0.7392)], 0.00080, 0.7, False)
    for k in range(4):
        draw(1, [(0.0035 + 0.0008 * k, 0.7352 - 0.0036 * k), (0.0070 + 0.0008 * k, 0.7328 - 0.0036 * k), (0.0110 + 0.0006 * k, 0.7280 - 0.0036 * k)], 0.00060, (0.75, 0.9, 0.7, 0.5)[k])
    # beside and under the eyes
    for angle, reach, deep in ((0.72, 0.0150, 0.55), (0.40, 0.0200, 0.8), (0.10, 0.0225, 1.0), (-0.20, 0.0215, 0.9), (-0.52, 0.0180, 0.65)):
        draw(2, [(0.0500 + np.cos(angle) * r, 0.7270 + np.sin(angle) * r - 5 * r * r) for r in np.linspace(0.002, reach, 5)], 0.00060, deep)
    draw(2, [(0.0195, 0.7222), (0.0245, 0.7180), (0.0325, 0.7162), (0.0420, 0.7180)], 0.00055, 0.42)
    draw(2, [(0.0215, 0.7180), (0.0280, 0.7142), (0.0360, 0.7132), (0.0450, 0.7158)], 0.00050, 0.26)
    draw(2, [(0.0400, 0.7180), (0.0470, 0.7178), (0.0540, 0.7200)], 0.00045, 0.35)
    # smile: from the wing of the nose past the mouth, a second one outside for a wide smile, and below the corners of the mouth
    draw(3, [(0.0192, 0.6975), (0.0232, 0.6900), (0.0282, 0.6790), (0.0325, 0.6680), (0.0340, 0.6580)], 0.00150, 0.80)
    draw(3, [(0.0400, 0.6850), (0.0440, 0.6750), (0.0450, 0.6640), (0.0430, 0.6540)], 0.00130, 0.36)
    draw(3, [(0.0292, 0.6590), (0.0308, 0.6520), (0.0312, 0.6440), (0.0300, 0.6370)], 0.00125, 0.42)
    draw(3, [(-0.0125, 0.6432), (0, 0.6447), (0.0125, 0.6432)], 0.00130, 0.4, False)
    return NOTHING + (1 - NOTHING) * fields


def pictures(s: Unrolled) -> dict[str, np.ndarray]:
    c = Canvas()
    s.rest[:] = filled(s.rest, s.here)
    s.ears[:] = filled(s.ears, s.here)
    lips = smooth(0.15, 0.85, blur(filled(s.lips, s.here), 1.5))
    return {"head_tone": tone(c, s, lips), "head_form": form(c, s, lips), "head_lines": lines(c)}
