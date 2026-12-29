"""The repeating pictures: fine relief (4 cm wide), grain (4 cm) and mottling (16 cm). Relief is worked out at three times the
size and kept as slopes, so that the picture holds detail it could not hold as heights."""
from __future__ import annotations

import numpy as np
from scipy.ndimage import gaussian_filter

from noise import scattered, tile_noise
from surface import smooth

SIZE, FINE = 1024, 3
STEEPEST = 1.0  # slope at 0 and at 255
LUMP_STEEPEST = 0.25


def shrink(a: np.ndarray, by: int) -> np.ndarray:
    h, w = a.shape[0] // by, a.shape[1] // by
    return a.reshape(h, by, w, by, -1).mean(axis=(1, 3)).squeeze()


def slopes(height: np.ndarray, metres: float, steepest: float) -> np.ndarray:
    across, down = [(np.roll(height, -1, a) - np.roll(height, 1, a)) / (2 * metres) for a in (1, 0)]
    return np.stack([across, down], axis=2) / (2 * steepest) + 0.5


def net() -> np.ndarray:
    """The net of fine furrows that covers all skin: two sizes, in patches running one way more than the other. Micrometres."""
    n = SIZE * FINE
    height = np.zeros((n, n))
    for across, deep, seed, stretch in ((38, 26, 1, (1.0, 1.35)), (80, 12, 2, (1.2, 1.0))):
        first, second, _, chance = scattered(n, across, seed, stretch)
        height -= deep * (0.5 + 0.5 * chance[..., 0]) * np.exp(-((second - first) / 0.15) ** 2)
        height += 0.4 * deep * (1 - np.minimum(1, first)) ** 2
    return height * (1 + 0.35 * np.clip(tile_noise(n, 9, 5), -1.5, 1.5))


def pits() -> np.ndarray:
    """Pores: round hollows of very different size, some doubled, on slightly lumpy ground. Micrometres."""
    n = SIZE * FINE
    height = 7 * tile_noise(n, 34, 8)
    for across, deep, wide, share, seed in ((30, 75, 0.17, 0.55, 3), (46, 42, 0.17, 0.6, 4)):
        first, second, _, chance = scattered(n, across, seed)
        size = wide * (0.5 + chance[..., 1])
        height -= deep * (0.4 + 0.6 * chance[..., 1]) * np.exp(-(first / size) ** 2) * (chance[..., 0] < share) * smooth(0, 0.2, second - first)
    return height


def hollow(height: np.ndarray) -> np.ndarray:
    low, high = np.percentile(height, [0.3, 80])
    return np.clip((high - height) / (high - low), 0, 1)


def fine_and_grain() -> tuple[np.ndarray, np.ndarray]:
    metres = 0.04 / (SIZE * FINE)
    a, b = net(), pits()
    fine = np.concatenate([shrink(slopes(h * 1e-6, metres, STEEPEST), FINE) for h in (a, b)], axis=2)
    return np.clip(fine, 0, 1), np.stack([shrink(hollow(a), FINE), shrink(hollow(b), FINE), freckles(), hairs()], axis=2)


def freckles() -> np.ndarray:
    """Every freckle has a rank: the slider lets the first ones through and then more, and the early ones grow meanwhile."""
    n, best = SIZE, np.zeros((SIZE, SIZE))
    rough = tile_noise(n, 60, 21)
    for across, wide, seed in ((17, 0.17, 22), (28, 0.18, 23), (44, 0.20, 24)):
        first, second, _, chance = scattered(n, across, seed)
        size = wide * (0.55 + 0.75 * chance[..., 1] ** 2)
        shape = np.clip(1.25 - (first + 0.022 * rough) / size, 0, 1)
        best = np.maximum(best, shape * (0.25 + 0.75 * chance[..., 0] ** 1.6))
    return np.clip(gaussian_filter(best, 1.6, mode="wrap"), 0, 1)


def hairs() -> np.ndarray:
    """Shaved hairs: a dark root under the skin and a very short end, growing down in changing directions. Ranked like freckles."""
    n, best = SIZE, np.zeros((SIZE, SIZE))
    for across, seed in ((30, 31), (37, 32)):
        _, _, way, chance = scattered(n, across, seed)
        way = way / across * 0.04 * 1000  # millimetres
        lean = (chance[..., 1] - 0.5) * 1.2
        along = way[..., 1] * np.cos(lean) + way[..., 0] * np.sin(lean)
        beside = way[..., 0] * np.cos(lean) - way[..., 1] * np.sin(lean)
        long = 0.10 + 0.30 * chance[..., 0]
        d = np.hypot(beside, np.maximum(0, np.abs(along) - long))
        best = np.maximum(best, np.exp(-(d / 0.055) ** 2) * (0.35 + 0.65 * chance[..., 0]))
    return best


def mottle() -> np.ndarray:
    """Slow changes of blood and pigment, and the small lumps that break up a shine."""
    n = SIZE // 2
    blood = 0.6 * tile_noise(n, 16, 41, 3) + 0.5 * tile_noise(n, 60, 42, 2)
    fleck = np.clip(tile_noise(n, 85, 43) - 1.5, 0, 1.5)  # single small red spots
    pigment = 0.6 * tile_noise(n, 12, 44, 3) + 0.45 * tile_noise(n, 75, 45, 2)
    lumps = (0.6 * tile_noise(n, 48, 46) + 0.4 * tile_noise(n, 95, 47)) * 32e-6
    colour = np.stack([0.5 + 0.17 * blood + 0.30 * fleck, 0.5 + 0.17 * pigment], axis=2)
    return np.clip(np.concatenate([colour, slopes(lumps, 0.16 / n, LUMP_STEEPEST)], axis=2), 0, 1)
