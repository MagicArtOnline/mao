"""Draws all pictures the skin shader reads, by numbers alone; no photo or outside picture goes in.

    uv run --with numpy,scipy,pillow tools/character/bake_skin.py            # data/textures/skin_*, head_*, hand.png and eye.png, about two minutes
    uv run --with numpy,scipy,pillow tools/character/bake_skin.py head    # only those whose name begins so
"""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent / "skin"))
import eye  # noqa: E402
import hand  # noqa: E402
import head  # noqa: E402
import tiles  # noqa: E402
from surface import DATA, unroll  # noqa: E402


def write(name: str, picture: np.ndarray) -> None:
    path = DATA / "textures" / f"{name}.png"
    Image.fromarray((np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)
    data = path.read_bytes()
    print(f"{name}.png {len(data)} bytes, sha256 {hashlib.sha256(data).hexdigest()}", flush=True)


wanted = tuple(a for a in sys.argv[1:] if a != "--") or ("skin", "head", "hand", "eye")
if any(w.startswith("skin") for w in wanted):
    fine, grain = tiles.fine_and_grain()
    write("skin_fine", fine)
    write("skin_grain", grain)
    write("skin_mottle", tiles.mottle())
if any(w.startswith("head") for w in wanted):
    for name, picture in head.pictures(unroll()).items():
        write(name, picture)
if any(w.startswith("hand") for w in wanted):
    write("hand", hand.picture())
if any(w.startswith("eye") for w in wanted):
    write("eye", eye.picture())
