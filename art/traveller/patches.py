"""All pieces of cloth laid out on one picture at one scale. It holds no colours: red and green are how the drawn surface leans (rise in
metres for each metre along u and v), blue is painted shade in the valleys, alpha how light the cloth is."""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from relief import Ground, Relief

SIZE, SCALE, EDGE = 2048, 940, 8  # points of the picture, points for a metre, points kept free round a piece
STEEPEST = 1.6
CALM = np.array([128, 128, 255, 128], np.uint8)


class Patches:
    def __init__(self):
        self.picture = np.tile(CALM, (SIZE, SIZE, 1))
        self.places: dict[str, tuple[int, int]] = {}
        self._shelves: list[list[int]] = [[EDGE * 2, 0, 0]]  # next free place, top and height of each row; the first points stay calm

    def place(self, name: str, relief: Relief, wide: float, long: float, closed: bool) -> tuple[int, int]:
        """Draws a piece when it is asked for first, and tells the corner it begins at."""
        if name not in self.places:
            across, down = int(np.ceil(wide * SCALE)) + 2 * EDGE, int(np.ceil(long * SCALE)) + 2 * EDGE
            shelf = self._shelf(across, down)
            assert shelf[1] + down <= SIZE and across <= SIZE, f"no room for {name}"
            left, top = shelf[:2]
            self.picture[top:top + down, left:left + across] = draw(relief, wide, long, closed, across, down)
            self.places[name] = (left + EDGE, top + EDGE)
            shelf[0], shelf[2] = left + across, max(shelf[2], down)
        return self.places[name]

    def _shelf(self, across: int, down: int) -> list[int]:
        """The first row that has room; the last one may still grow."""
        for shelf in self._shelves:
            if shelf[0] + across <= SIZE and (down <= shelf[2] or shelf is self._shelves[-1]):
                return shelf
        self._shelves.append([0, self._shelves[-1][1] + self._shelves[-1][2], 0])
        return self._shelves[-1]

    def uv(self, name: str, x: np.ndarray, y: np.ndarray) -> np.ndarray:
        """Where metres on a piece lie on the picture."""
        left, top = self.places[name]
        return np.stack([(left + x * SCALE) / SIZE, (top + y * SCALE) / SIZE], axis=1)

    def save(self, path: Path) -> None:
        Image.fromarray(self.picture, "RGBA").save(path, optimize=True)


def draw(relief: Relief, wide: float, long: float, closed: bool, across: int, down: int) -> np.ndarray:
    x, y = np.meshgrid((np.arange(across) + 0.5 - EDGE) / SCALE, (np.arange(down) + 0.5 - EDGE) / SCALE)
    u = x / wide % 1 if closed else np.clip(x / wide, 0, 1)
    height, tone, dark = relief.at(Ground(u, np.clip(y / long, 0, 1), wide, long, closed))
    height = gaussian_filter(height, 0.8, mode="nearest")
    lean_y, lean_x = np.gradient(height, 1 / SCALE)
    round_ = gaussian_filter(height, 0.009 * SCALE, mode="nearest")
    low, high = np.clip((round_ - height) / 0.0045, 0, 1), np.clip((height - round_) / 0.0045, 0, 1)
    leans = 128 + np.clip(np.stack([lean_x, lean_y], -1) / STEEPEST, -1, 1) * 127
    shade = 255 * (1 - np.maximum(0.45 * low, 0.55 * gaussian_filter(dark, 1.2)))
    light = 128 + 127 * np.clip(0.30 * high - 0.30 * low + tone, -1, 1)
    return np.round(np.concatenate([leans, shade[..., None], light[..., None]], -1)).astype(np.uint8)


def nowhere(count: int) -> np.ndarray:
    return np.full((count, 2), (EDGE / 2) / SIZE)
