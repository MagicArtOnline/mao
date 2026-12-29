"""Reads the ICT Face Model Light (MIT, github.com/USC-ICT/ICT-FaceKit). Lengths become metres; x is the person's left."""
from __future__ import annotations

import subprocess
from pathlib import Path

import numpy as np

COMMIT = "da5f95a607f5e6b37755b38d3385d7f2853732e5"
UNIT = 0.01
# ranges of points and polygons, from the tables in the source's README
SKIN_POINTS, SKIN_FACES = 11248, 11144
MOUTH_FACES = (11144, 13226)
EYE_SOCKET_FACES = (13226, 14034)
GUM_FACES = (14034, 17006)
TEETH_FACES = (17006, 21496)
BACK_TEETH_FACES = ((17006, 17398), (18858, 19250), (19250, 19616), (21130, 21496))  # second and third molars: never seen
SCLERA_POINTS = {"l": (21451, 22221), "r": (23021, 23791)}
LASH_FACES = (25304, 26384)
UNUSED_EXPRESSIONS = ("PupilDilate_L", "PupilDilate_R")

# the 68 usual face landmarks as points of the model, from the source's README
LANDMARKS = [
    1225, 1888, 1052, 367, 1719, 1722, 2199, 1447, 966, 3661, 4390, 3927, 3924, 2608, 3272, 4088, 3443, 268, 493, 1914, 2044, 1401, 3615, 4240, 4114, 2734, 2509, 978, 4527, 4942, 4857, 1140, 2075, 1147,
    4269, 3360, 1507, 1542, 1537, 1528, 1518, 1511, 3742, 3751, 3756, 3721, 3725, 3732, 5708, 5695, 2081, 0, 4275, 6200, 6213, 6346, 6461, 5518, 5957, 5841, 5702, 5711, 5533, 6216, 6207, 6470, 5517, 5966,
]


class Ict:
    def __init__(self, root: Path, modes: int):
        commit = subprocess.run(["git", "-C", str(root), "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
        assert commit == COMMIT, f"source is at {commit}, expected {COMMIT}"
        self.model = root / "FaceXModel"
        text = (self.model / "generic_neutral_mesh.obj").read_text()
        self.points = self._points(text)
        faces = [[int(c.split("/")[0]) - 1 for c in line.split()[1:]] for line in text.splitlines() if line.startswith("f ")]
        self.faces = np.array([f if len(f) == 4 else f + [f[-1]] for f in faces])
        self.identity = np.stack([self._delta(f"identity{i:03d}") for i in range(modes)])
        names = sorted(p.stem for p in self.model.glob("*.obj") if not p.stem.startswith(("identity", "generic")))
        self.expressions = {n: self._delta(n) for n in names if n not in UNUSED_EXPRESSIONS}

    @staticmethod
    def _points(text: str) -> np.ndarray:
        return np.array([line.split()[1:4] for line in text.splitlines() if line.startswith("v ")], dtype=float) * UNIT

    def _delta(self, name: str) -> np.ndarray:
        return (self._points((self.model / f"{name}.obj").read_text()) - self.points).astype(np.float32)

    def eyeball(self, side: str) -> tuple[np.ndarray, float]:
        """Centre and radius of the sphere through the white of one eye."""
        p = self.points[slice(*SCLERA_POINTS[side])]
        x = np.linalg.lstsq(np.c_[2 * p, np.ones(len(p))], (p ** 2).sum(axis=1), rcond=None)[0]
        return x[:3], float(np.sqrt(x[3] + x[:3] @ x[:3]))
