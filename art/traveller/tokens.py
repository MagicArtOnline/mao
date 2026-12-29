"""The traveller's colours in one place, as they are drawn on a screen (sRGB)."""
from __future__ import annotations

import numpy as np

HEX = {
    "skin": "dda983", "blush": "cc7a5e", "lip": "b5665a", "line": "a9654f", "mouth_line": "7a3c33", "mouth": "6b2a2a", "teeth": "f4ece4",
    "lash": "2b1a1a", "lash_soft": "8a5548", "lid": "b87666", "beard": "a98a78", "brow": "3e2a20",
    "hair": "4e392e", "hair_dark": "34261f", "hair_tip": "7b5a43",
    "coat": "3f5f5e", "mantle": "324e4e", "lining": "cfbd98", "lining_dark": "2d211a", "trim": "bd8a42", "trim_dark": "3a281d", "shirt": "c9bb9f",
    "vest": "2f3338", "trousers": "4a433c", "boot": "61452f", "sole": "241b17", "belt": "4c3222", "brass": "b98a3c", "cord": "8f3f35", "paper": "d9c7a0",
}
COLOURS = {k: np.array([int(v[i:i + 2], 16) / 255 for i in (0, 2, 4)]) for k, v in HEX.items()}


def colour(name: str, shade: float = 1.0) -> np.ndarray:
    return np.append(COLOURS[name], shade)


def mixed(rgb: np.ndarray, name: str, share: np.ndarray) -> np.ndarray:
    return rgb + (COLOURS[name] - rgb) * share[:, None]
