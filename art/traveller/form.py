"""The bare proportions of the traveller: a lean adult man of 1.80 m and about 7.5 heads, his joints and his skin weights.

Only a form to build on: what lies under his clothes is never part of the game's mesh.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from source import BODY_POINTS, METRES, Source

HEIGHT = 1.80
SOLE = 0.022  # the boots' soles: the bare foot stands this far over the ground
# adult shapes of the source and their shares
BUILD = {
    "macrodetails/caucasian-male-young": 0.5,
    "macrodetails/asian-male-young": 0.3,
    "macrodetails/african-male-young": 0.2,
    "macrodetails/universal-male-young-averagemuscle-minweight": 0.55,
    "macrodetails/universal-male-young-averagemuscle-averageweight": 0.25,
    "macrodetails/universal-male-young-maxmuscle-averageweight": 0.20,
    "macrodetails/proportions/male-young-averagemuscle-averageweight-idealproportions": 0.8,
    "torso/torso-vshape-incr": 0.35,
    "torso/torso-muscle-pectoral-decr": 0.4,
    "hip/hip-scale-horiz-decr": 0.35,
    "neck/neck-scale-horiz-decr": 0.35,
    "neck/neck-scale-depth-decr": 0.25,
}
# along the limb, across it: how much longer and thicker each part is than the source's
STRETCH = {
    "thigh": (1.075, 0.96), "calf": (1.09, 0.95), "foot": (1.0, 1.0), "clavicle": (0.82, 0.92), "upperarm": (1.12, 0.90), "lowerarm": (1.06, 0.92), "hand": (1.04, 1.02),
    "spine": (0.98, 0.95), "pelvis": (0.98, 0.98), "neck": (1.02, 0.96), "head": (1.045, 1.045),
}


@dataclass
class Form:
    points: np.ndarray  # metres, standing on the soles of his boots, looking along +z, left is +x
    quads: np.ndarray
    bones: list[str]
    parents: list[int]
    joints: np.ndarray
    weights: np.ndarray
    eyes: np.ndarray  # centres, left and right
    height: float

    def bone(self, name: str) -> int:
        return self.bones.index(name)

    def joint(self, name: str) -> np.ndarray:
        return self.joints[self.bone(name)]

    def share(self, *names: str) -> np.ndarray:
        """How much of each point belongs to bones whose names begin so."""
        return self.weights[:, [i for i, b in enumerate(self.bones) if b.startswith(names)]].sum(axis=1)


def part_of(bone: str) -> str:
    name = bone.split("_")[0]
    return "hand" if name in ("thumb", "index", "middle", "ring", "pinky") else "foot" if name == "ball" else name


def stretched(src: Source, points: np.ndarray, joints: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Every bone's part grows along the bone and across it; what hangs on it moves along."""
    child = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "head"}
    for s in "lr":
        child |= {f"clavicle_{s}": f"upperarm_{s}", f"thigh_{s}": f"calf_{s}", f"calf_{s}": f"foot_{s}", f"upperarm_{s}": f"lowerarm_{s}", f"lowerarm_{s}": f"hand_{s}", f"hand_{s}": f"middle_01_{s}"}
    maps, moved = [], joints.copy()
    for b, name in enumerate(src.bones):
        parent = src.parents[b]
        along, across = STRETCH.get(part_of(name), (1.0, 1.0))
        if parent >= 0:
            m = maps[parent][0]
            # hips and shoulders keep their sides' distance; limbs carry their ends along
            moved[b] = maps[parent][1] + m @ (joints[b] - joints[parent])
        hinge = child.get(name) or (child.get(src.bones[parent]) and name if part_of(name) == "hand" else None)
        if name in child:
            way = joints[src.bones.index(child[name])] - joints[b]
            way /= np.linalg.norm(way)
            m = across * np.eye(3) + (along - across) * np.outer(way, way)
        elif part_of(name) == "hand" and hinge:
            m = maps[parent][0]
        else:
            m = along * np.eye(3)
        maps.append((m, moved[b]))
    out = np.zeros_like(points)
    for b in range(len(src.bones)):
        w = src.weights[:, b:b + 1]
        out += w * ((points - joints[b]) @ maps[b][0].T + maps[b][1])
    loose = src.weights.sum(axis=1) < 0.5
    out[loose] = points[loose]
    return out, moved


def build(src: Source) -> Form:
    points = src.points + sum(share * src.target(name) for name, share in BUILD.items())
    eyes = np.array([points[np.unique(src.quads[f"helper-{s}-eye"])].mean(axis=0) for s in "lr"])
    joints = src.joints(points)
    # the helpers have no weights; eyes go with the head
    points, moved = stretched(src, points, joints)
    grow = STRETCH["head"][0]
    head = src.bones.index("head")
    eyes = (eyes - joints[head]) * grow + moved[head]
    points, joints = points[:BODY_POINTS] * METRES, moved * METRES
    eyes = eyes * METRES
    low, high = points[:, 1].min(), points[:, 1].max()
    size = HEIGHT / (high - low)
    lift = np.array([0, SOLE - low * size, 0])
    points, joints, eyes = points * size + lift, joints * size + lift, eyes * size + lift
    joints[src.bones.index("Root")] = 0
    # exactly even sides: the source is off by hairs
    for b, name in enumerate(src.bones):
        if name.endswith("_l"):
            r = src.bones.index(name[:-1] + "r")
            mean = (joints[b] + joints[r] * [-1, 1, 1]) / 2
            joints[b], joints[r] = mean, mean * [-1, 1, 1]
        elif not name.endswith("_r"):
            joints[b, 0] = 0
    mean = (eyes[0] + eyes[1] * [-1, 1, 1]) / 2
    return Form(points, src.quads["body"], src.bones, src.parents, joints, src.weights[:BODY_POINTS], np.array([mean, mean * [-1, 1, 1]]), HEIGHT + SOLE)
