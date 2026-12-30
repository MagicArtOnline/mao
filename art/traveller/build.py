#!/usr/bin/env python3
"""Makes game/body/traveller/traveller.glb and, for the folds of his clothes, cloth_folds.png beside it.

  git clone https://github.com/makehumancommunity/mpfb2 DIR && git -C DIR checkout <COMMIT in source.py>
  uv run --with numpy --with scipy --with embreex --with fast-simplification --with pillow art/traveller/build.py DIR
"""
from __future__ import annotations

import sys
from pathlib import Path

import fast_simplification
import numpy as np
from scipy.spatial import cKDTree

import cloth
import face_parts
import form
import glb
import hair
import head
import outfit
import shade
from express import Sculpt
from shape import compact, normals, smooth, triangles
from source import Source
from tokens import colour

OUT = Path(__file__).resolve().parents[2] / "game" / "body" / "traveller" / "traveller.glb"
FOLDS = OUT.with_name("cloth_folds.png")
HAND = ("hand", "thumb", "index", "middle", "ring", "pinky")


HEAD_SIZE = 1.055  # drawn a little larger than life
HEAD_FROM = np.array([0.0, 1.600, 0.030])


FAR_KEEPS = 0.45


def fewer(s: glb.Surface, share: float) -> glb.Surface:
    """The same surface with a share of its triangles, for a small picture: every point takes over what the nearest old one had."""
    points, triangles_ = fast_simplification.simplify(s.points.astype(np.float32), s.triangles.astype(np.int32), 1 - share)
    near = cKDTree(s.points).query(points)[1]
    uv2 = None if s.uv2 is None else s.uv2[near]
    uv3 = None if s.uv3 is None else s.uv3[near]
    return glb.Surface(s.material, points.astype(float), s.normals[near], triangles_, s.uv[near], s.weights[near], s.colour[near], uv2, uv3)


def hands(f: form.Form, share: float) -> glb.Surface:
    skin = triangles(f.quads)
    skin = skin[(f.share(*HAND)[skin] > 0.5).all(axis=1)]
    tris, points, weights = compact(skin, f.points, f.weights)
    n = normals(points, tris)
    whole = glb.Surface("skin", points, n, tris, np.zeros((len(points), 2)), weights, np.tile(colour("skin"), (len(points), 1)))
    return fewer(whole, share)


def head_surfaces(f: form.Form, tailor: outfit.Tailor, step: float) -> list[glb.Surface]:
    def turned(p: np.ndarray) -> np.ndarray:
        w = np.zeros((len(p), len(f.bones)))
        w[:, f.bone("head")] = 1
        return w

    def bent(p: np.ndarray) -> np.ndarray:
        w = np.zeros((len(p), len(f.bones)))
        up, down = smooth(1.560, 1.625, p[:, 1]), smooth(1.520, 1.478, p[:, 1])
        w[:, f.bone("head")], w[:, f.bone("spine_03")] = up, down
        w[:, f.bone("neck_01")] = 1 - up - down
        return w
    tail_ = tailor.limb("hair_1", "hair_2", "hair_3", soft=0.03)

    def tail(p: np.ndarray) -> np.ndarray:
        share = smooth(1.640, 1.612, p[:, 1])[:, None]
        return tail_(p) * share + tailor.one("head")(p) * (1 - share)
    face = head.Face()
    sculpt = Sculpt(face)
    face_, ears, eyes = face_parts.face_surface(face, sculpt, turned, step), face_parts.ear_surface(turned), face_parts.eye_surface(sculpt, turned)
    cap, locks = hair.cap(lambda k, p, v: turned(p)), hair.surface(hair.style(), lambda k, p, v: tail(p) if k.bone else turned(p))
    shade.under_fringe(face_, shade.scene([locks]), 0.15)
    out = [face_, ears, eyes, cap, locks]
    face_.uv2 = np.ones((len(face_.points), 2))  # it throws no shade
    for s in out:
        s.points = HEAD_FROM + (s.points - HEAD_FROM) * HEAD_SIZE
        s.shapes = {k: (move * HEAD_SIZE, turn) for k, (move, turn) in s.shapes.items()}
    return out + [face_parts.neck_surface(bent)]


SWINGS = {  # chains that nothing poses: parent and joints
    "hair": ("head", [(0.0, 1.632, -0.058), (0.0, 1.575, -0.092), (0.0, 1.515, -0.098)]),
    "cape": ("spine_03", [(0.075, 1.375, -0.122), (0.080, 1.220, -0.155)]),
}


def skeleton(f: form.Form) -> tuple[list[str], list[int], np.ndarray]:
    bones, parents, joints = f.bones + ["eye_l", "eye_r"], f.parents + [f.bone("head")] * 2, list(f.joints) + list(f.eyes)

    def chain(names: list[str], parent: str, places) -> None:
        for name, at in zip(names, places):
            parents.append(bones.index(parent))
            bones.append(name)
            joints.append(np.array(at))
            parent = name
    for name, (parent, places) in SWINGS.items():
        chain([f"{name}_{k + 1}" for k in range(len(places))], parent, places)
    for side, sign in (("l", 1), ("r", -1)):
        for name, places in outfit.tail_bones(sign).items():
            chain([f"{name}_{k + 1}_{side}" for k in range(len(places))], "pelvis", places)
    for name, places in outfit.mantle_bones().items():
        chain([f"{name}_{k + 1}" for k in range(len(places))], "clavicle_l", places)
    return bones, parents, np.array(joints)


LEVELS = {"near": (0.95, head.STEP, 0.42), "middle": (0.38, 0.015, 0.14), "far": (0.30, 0.020, 0.07)}  # detail, points of the face, share of the hands


def level(f: form.Form, tailor: outfit.Tailor, detail: float, step: float, hand: float) -> list[glb.Surface]:
    cloth.detail = hair.detail = detail
    skin = hands(f, hand)
    on_head = head_surfaces(f, tailor, step)
    clothes = glb.joined(outfit.dressed(tailor))
    around = shade.scene([skin, clothes] + on_head)
    shade.paint(clothes, around, 0.85)
    shade.paint(on_head[4], around, 0.40)  # the locks; the shell under them would only show as black holes
    pieces = [skin, *on_head, clothes]
    return [glb.joined([s for s in pieces if s.material == m]) for m in ("skin", "eyes", "hair", "cloth")]


def main() -> None:
    f = form.build(Source(Path(sys.argv[1])))
    bones, parents, joints = skeleton(f)
    tailor = outfit.Tailor(f, bones, joints)
    levels = {name: level(f, tailor, *how) for name, how in LEVELS.items()}
    levels["far"] = [fewer(s, FAR_KEEPS) for s in levels["far"]]
    extras = {"height": f.height, "lift": 0.0, "arms_out": 0.12, "feet_apart": 0.098}
    glb.write(OUT, bones, parents, joints, levels, extras)
    cloth.patches.save(FOLDS)
    print(f"{OUT.name}: {OUT.stat().st_size / 1e6:.2f} MB, {len(bones)} bones")
    for name, surfaces in levels.items():
        print(f"  {name}: {sum(len(s.triangles) for s in surfaces)} triangles; " + ", ".join(f"{s.material} {len(s.triangles)}" for s in surfaces))


if __name__ == "__main__":
    main()
