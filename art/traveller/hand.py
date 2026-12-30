"""His hands: the source's own, painted warm at knuckles and tips and dark between the fingers, with nails laid on them."""
from __future__ import annotations

import numpy as np

import shade
from form import Form
from glb import Surface
from shape import compact, normals, smooth, triangles
from tokens import COLOURS, mixed

FINGERS = ("thumb", "index", "middle", "ring", "pinky")
NAIL = {"thumb": 0.0066, "index": 0.0052, "middle": 0.0054, "ring": 0.0051, "pinky": 0.0042}  # half widths in metres
NAIL_FROM, NAIL_TO = 0.46, 0.95  # shares of the last joint of a finger
SHADE = 0.75


def surface(f: Form) -> Surface:
    skin = triangles(f.quads)
    skin = skin[(f.share("hand", *FINGERS)[skin] > 0.5).all(axis=1)]
    tris, points, weights = compact(skin, f.points, f.weights)
    warm = np.zeros(len(points))
    for side in ("l", "r"):
        for finger in FINGERS:
            for joint, wide, share in ((f"{finger}_01_{side}", 0.010, 0.22), (f"{finger}_02_{side}", 0.008, 0.20)):
                warm = np.maximum(warm, share * np.exp(-(np.linalg.norm(points - f.joints[f.bone(joint)], axis=1) / wide) ** 4))
            root, tip = _last(f, finger, side)
            warm = np.maximum(warm, 0.30 * smooth(0.45, 1.0, (points - root) @ (tip - root) / ((tip - root) @ (tip - root))) * (np.linalg.norm(points - tip, axis=1) < 0.03))
    rgb = mixed(np.tile(COLOURS["skin"], (len(points), 1)), "blush", warm)
    out = Surface("skin", points, normals(points, tris), tris, np.zeros((len(points), 2)), weights, np.concatenate([rgb, np.ones((len(points), 1))], axis=1))
    shade.paint(out, shade.scene([out]), SHADE)
    return out


def _last(f: Form, finger: str, side: str) -> tuple[np.ndarray, np.ndarray]:
    """Root and tip of a finger's last joint."""
    bone = f.bone(f"{finger}_03_{side}")
    root, own = f.joints[bone], f.points[f.weights[:, bone] > 0.5]
    way = root - f.joints[f.bone(f"{finger}_02_{side}")]
    return root, own[np.argmax((own - root) @ way)]


def nails(f: Form) -> list[Surface]:
    skin = shade.scene([surface(f)])
    out = []
    for side, sign in (("l", 1), ("r", -1)):
        across = f.joints[f.bone(f"index_01_{side}")] - f.joints[f.bone(f"pinky_01_{side}")]
        across /= np.linalg.norm(across)
        for finger in FINGERS:
            root, tip = _last(f, finger, side)
            way = tip - root
            long = np.linalg.norm(way)
            way /= long
            up = np.cross(across, way) * sign
            if finger == "thumb":
                up = 0.45 * np.cross(across, f.joints[f.bone(f"middle_02_{side}")] - f.joints[f.bone(f"middle_01_{side}")]) * sign / 0.03 + 0.8 * across
            up -= way * (up @ way)
            up /= np.linalg.norm(up)
            aside = np.cross(up, way)
            u, v = np.meshgrid(np.linspace(-1, 1, 6), np.linspace(-1, 1, 6))
            # a square turned into a rounded one
            x, y = u * np.sqrt(1 - 0.42 * v ** 2), v * np.sqrt(1 - 0.30 * u ** 2)
            middle = root + way * long * (NAIL_FROM + NAIL_TO) / 2
            p = (middle + aside * (x * NAIL[finger])[..., None] + way * (y * long * (NAIL_TO - NAIL_FROM) / 2)[..., None]).reshape(-1, 3)
            above = p + up * 0.02
            far = skin.run(above.astype(np.float32), np.tile(-up, (len(p), 1)).astype(np.float32), query="DISTANCE")
            deepest = np.median(far) + 0.003
            rim = np.maximum(np.abs(u), np.abs(v)).ravel() > 0.99
            points = above - up * (np.minimum(far, deepest) - np.where(rim, -0.0002, 0.0007))[:, None]
            k = np.arange(25) + np.arange(25) // 5
            tris = triangles(np.stack([k, k + 1, k + 7, k + 6], axis=1))
            n = normals(points, tris)
            if (n @ up).mean() < 0:
                tris, n = tris[:, ::-1], -n
            weights = np.zeros((len(p), f.weights.shape[1]))
            weights[:, f.bone(f"{finger}_03_{side}")] = 1
            rgb = mixed(mixed(np.tile(COLOURS["skin"], (len(p), 1)), "blush", np.full(len(p), 0.18)), "teeth", 0.26 + 0.40 * (v.ravel() > 0.9))
            out.append(Surface("skin", points, n, tris, np.zeros((len(p), 2)), weights, np.concatenate([rgb, np.where(rim, 0.86, 1.0)[:, None]], axis=1)))
    return out
