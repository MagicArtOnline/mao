"""The ring where the traveller's head part and outfit part meet: 64 points on the skin round the foot of the neck, at the collarbones.
Both parts end in exactly these points, normals and bone shares. `python seam.py RAW_FOLDER` (from outfit/export) writes seam.json.

Points run from the hollow of the throat over her right side; metres, y up, z forward, the lab's rest pose standing on the ground."""
import json
import sys
from pathlib import Path

import numpy as np

COUNT, SIZE = 64, 0.088


def field(home):
    """Metres outside the opening on the average body; the same egg shape as the lab's neck lines."""
    front = np.where(home[:, 2] > 0.012, 0.72, 1.1)
    out = np.sqrt(1.2 * home[:, 0] ** 2 + 0.8 * (home[:, 1] - 0.58) ** 2 + front * (home[:, 2] - 0.012) ** 2) - SIZE
    return np.where(home[:, 1] < 0.42, 0.1, out)


def main(folder):
    raw = lambda name, kind, wide: np.fromfile(Path(folder) / f"{name}.raw", kind).reshape(-1, wide)
    about = json.loads((Path(folder) / "about.json").read_text())
    at, home, tris = raw("rest", "<f4", 3).astype(float), raw("home", "<f4", 3).astype(float), raw("skin", "<i4", 3)
    bone, weight = raw("bone", "<i4", 4), raw("weight", "<f4", 4)
    dense = np.zeros((len(at), len(about["bones"])))
    np.add.at(dense, (np.arange(len(at))[:, None], bone), weight)
    normal = np.zeros_like(at)
    face = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    for k in range(3):
        np.add.at(normal, tris[:, k], face)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-12)
    f = field(home)
    sides = np.unique(np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), 1), axis=0)
    cut = sides[(f[sides[:, 0]] < 0) != (f[sides[:, 1]] < 0)]
    # the same field also crosses the chin and the inside of the mouth
    middle = home[cut].mean(1)
    cut = cut[(middle[:, 1] < 0.60) & ~((middle[:, 2] > 0.05) & (middle[:, 1] > 0.56))]
    t = (f[cut[:, 0]] / (f[cut[:, 0]] - f[cut[:, 1]]))[:, None]
    mix = lambda v: v[cut[:, 0]] * (1 - t) + v[cut[:, 1]] * t
    p, n, w = mix(at), mix(normal), mix(dense)
    middle = [0, 0, 0.5 * (p[:, 2].min() + p[:, 2].max())]
    turn = np.arctan2(p[:, 0], -(p[:, 2] - middle[2]))
    order = np.argsort(turn)
    p, n, w, turn = p[order], n[order], w[order], turn[order]
    # evenly along the line, starting at the throat
    closed = lambda v: np.concatenate([v[-1:], v, v[:1]])
    P = closed(p)
    P[:, 0] = np.where(np.abs(P[:, 0]) < 1e-4, 0, P[:, 0])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    throat = np.interp(-np.pi, np.concatenate([[turn[-1] - 2 * np.pi], turn, [turn[0] + 2 * np.pi]]), along)
    length = along[-1] - along[1]
    spots = throat + np.arange(COUNT) / COUNT * length
    spots = along[0] + (spots - along[0]) % length
    pick = lambda v: np.stack([np.interp(spots, along, closed(v)[:, k]) for k in range(v.shape[1])], 1)
    q, m, share = pick(p), pick(n), pick(w)
    m /= np.linalg.norm(m, axis=1, keepdims=True)
    best = np.argsort(-share, 1)[:, :4]
    top = np.take_along_axis(share, best, 1)
    top /= top.sum(1, keepdims=True)
    out = {"about": __doc__.split("\n\n")[0], "bones": about["bones"], "points": q.round(6).tolist(), "normals": m.round(5).tolist(),
           "bone": best.tolist(), "weight": top.round(5).tolist()}
    (Path(__file__).parent / "seam.json").write_text(json.dumps(out))
    print(len(cut), "crossings, length", round(length, 3), "low", q.min(0).round(3), "high", q.max(0).round(3))
    print(q[[0, 16, 32, 48]].round(3))


if __name__ == "__main__":
    main(sys.argv[1])
