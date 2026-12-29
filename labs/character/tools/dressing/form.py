"""A dress form: one of our own bodies (written by `checks -- --forms DIR`), standing still or moving into its relaxed stance.
Lengths are metres, y is up, z is forward. "Home" is the place of a point on the average body; cuts are found by it."""
from __future__ import annotations

import json
import os
from pathlib import Path

import numpy as np

WORK = Path(os.environ.get("MAO_DRESSING", "dressing-work"))
FORMS = WORK / "forms"


def smooth(low, high, v):
    t = np.clip((np.asarray(v, float) - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def normals(points, tris):
    c = points[tris]
    face = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    out = np.zeros_like(points)
    for k in range(3):
        np.add.at(out, tris[:, k], face)
    return unit(out)


def turn_matrix(q):
    w, x, y, z = np.moveaxis(np.asarray(q, float), -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
                     2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(*np.shape(q)[:-1], 3, 3)


def girth(xz):
    """Length of a tape round these points."""
    p = xz[np.lexsort((xz[:, 1], xz[:, 0]))]

    def chain(points):
        out = []
        for q in points:
            while len(out) > 1 and np.cross(np.append(out[-1] - out[-2], 0), np.append(q - out[-1], 0))[2] <= 0:
                out.pop()
            out.append(q)
        return out[:-1]
    hull = np.array(chain(p) + chain(p[::-1]))
    return np.linalg.norm(hull - np.roll(hull, 1, 0), axis=1).sum()


def neck_field(p, size=0.070):
    """BodyPlan.Neck: metres outside the neck opening."""
    front = np.where(p[:, 2] > 0.012, 0.72, 1.1)
    return np.where(p[:, 1] < 0.44, 0.1, np.sqrt(1.2 * p[:, 0] ** 2 + 0.8 * (p[:, 1] - 0.58) ** 2 + front * (p[:, 2] - 0.012) ** 2) - size)


class Form:
    def __init__(self, number: int):
        about = json.loads((FORMS / "forms.json").read_text())
        own = about["forms"][number]

        def raw(name, kind, wide):
            return np.fromfile(FORMS / f"{name}.raw", kind).reshape(-1, wide)
        self.number, self.name, self.height = number, own["name"], own["height"]
        self.bones, self.parents = about["bones"], about["parents"]
        self.home, self.rest = raw("home", "<f4", 3).astype(float), raw(f"form{number}", "<f4", 3).astype(float)
        self.along = raw("arm", "<f4", 1)[:, 0].astype(float)
        self.bone, self.weight = raw("bone", "<i4", 4), raw("weight", "<f4", 4).astype(float)
        self.cloth_first, self.cloth_count, self.skin_count = about["clothFirst"], about["clothCount"], about["skinCount"]
        self.cloth, self.skin = raw("cloth", "<i4", 3), raw("skin", "<i4", 3)
        self.joints, self.turns, self.shift = np.array(own["joints"]), np.array(own["turns"]), np.array(own["shift"])
        self.joint_home = np.array(about["jointHome"])
        self.is_cloth = np.zeros(len(self.home), bool)
        self.is_cloth[self.cloth_first:self.cloth_first + self.cloth_count] = True

    def joint(self, name):
        return self.joints[self.bones.index(name)]

    def matrices(self, share=1.0):
        """Turn and shift of every bone, with only a share of the way from rest to the stance."""
        q = self.turns * np.where(self.turns[:, :1] < 0, -1, 1)
        q = unit((1 - share) * np.array([1.0, 0, 0, 0]) + share * q)
        turn = turn_matrix(q)
        place = np.zeros_like(self.joints)
        for b, parent in enumerate(self.parents):
            place[b] = self.joints[b] if parent < 0 else place[parent] + turn[parent] @ (self.joints[b] - self.joints[parent])
            if self.bones[b] == "pelvis":
                place[b] += share * self.shift
        return turn, place - np.einsum("bij,bj->bi", turn, self.joints)

    def skinned(self, points, bone, weight, share=1.0):
        turn, shift = self.matrices(share)
        return np.einsum("nk,nkij,nj->ni", weight, turn[bone], points) + np.einsum("nk,nki->ni", weight, shift[bone])

    def unskinned(self, points, bone, weight, share=1.0):
        """The rest place of points that hang on the standing form: the inverse of what the game does to them."""
        turn, shift = self.matrices(share)
        whole = np.einsum("nk,nkij->nij", weight, turn[bone])
        return np.linalg.solve(whole, (points - np.einsum("nk,nki->ni", weight, shift[bone]))[..., None])[..., 0]

    def body(self, share=0.0):
        return self.rest if share == 0 else self.skinned(self.rest, self.bone, self.weight, share)

    def arm_line(self, home):
        """Direction of the arm on the average body beside these places, and the metres along it (BodyPlan.Arm)."""
        side = np.sign(home[:, :1]) * [1, 0, 0] + [0, 1, 1]
        shoulder, elbow, wrist = (self.joint_home[self.bones.index(j)] for j in ("upperarm_l", "lowerarm_l", "hand_l"))
        upper, fore = unit(elbow - shoulder), unit(wrist - elbow)
        p = home * side
        beyond = (p - elbow) @ fore
        low = beyond > 0
        along = np.where(low, np.linalg.norm(elbow - shoulder) + beyond, (p - shoulder) @ upper)
        return np.where(low[:, None], fore, upper) * side, along

    # --- the tape -----------------------------------------------------------------------------------------------------

    def band(self, height, reach=0.012):
        """Points of the torso or the legs at a height of the average body."""
        return self.rest[self.is_cloth & (self.along < 0) & (np.abs(self.home[:, 1] - height) < reach)]

    def round(self, height):
        return girth(self.band(height)[:, [0, 2]])

    def level(self, height):
        return self.band(height)[:, 1].mean()

    def arm_round(self, along):
        near = self.is_cloth & (np.abs(self.along - along) < 0.010) & (self.home[:, 0] > 0)
        p = self.rest[near]
        axis = unit(self.joint("lowerarm_l") - self.joint("upperarm_l")) if along < 0.26 else unit(self.joint("hand_l") - self.joint("lowerarm_l"))
        side = unit(np.cross(axis, [0, 0, 1.0]))
        return girth(np.stack([p @ side, p @ np.cross(axis, side)], 1))

    def leg_round(self, height):
        p = self.band(height)
        return girth(p[p[:, 0] > 0][:, [0, 2]])

    def neck_line(self, size, count=64):
        """The line round the foot of the neck on which a neckband lies: evenly spaced points from the back over the left side, and its length."""
        foot = self.is_cloth & (np.abs(self.home[:, 0]) < 0.13) & (self.home[:, 1] > 0.40) & (self.along < 0)
        p, on = self.rest[foot], np.abs(neck_field(self.home[foot], size)) < 0.005
        middle = 0.5 * (p[on, 2].min() + p[on, 2].max())
        turn = np.arctan2(-p[:, 0], -(p[:, 2] - middle))
        want = np.linspace(-np.pi, np.pi, 48, endpoint=False)
        aside = np.exp(-((np.abs((turn[None] - want[:, None] + np.pi) % (2 * np.pi) - np.pi)) / 0.13) ** 2)
        share = aside * on
        line = share @ p / share.sum(1, keepdims=True)
        # the field of the average body dips at the nape; a neckband runs on from the sides and a little upwards
        behind = np.maximum(np.cos(want), 0)
        beside = line[np.abs(want) > np.pi / 2 - 0.07][:, 1].max()
        level = np.where(behind > 0, beside + 0.012 * behind, line[:, 1])
        share = aside * np.exp(-((p[None, :, 1] - level[:, None]) / 0.006) ** 2)
        share = np.where((behind > 0)[:, None], share, aside * on)
        line = share @ p / share.sum(1, keepdims=True)
        line = np.roll(line, -int(np.argmin(np.abs(want))), 0)[::-1]
        line = np.concatenate([line[-1:], line])
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        spots = np.linspace(0, along[-1], count + 1)
        return np.stack([np.interp(spots, along, line[:, k]) for k in range(3)], 1), along[-1]

    def neck_ring(self, size=0.070):
        near = self.is_cloth & (np.abs(neck_field(self.home, size)) < 0.006)
        return self.rest[near]


if __name__ == "__main__":
    for n in range(6):
        f = Form(n)
        ring = f.neck_ring()
        tip = f.rest[f.is_cloth & (np.abs(f.along) < 0.008) & (f.home[:, 0] > 0)]
        c = f.rest[f.is_cloth]
        print(f.name, "cloth y", c[:, 1].min().round(3), c[:, 1].max().round(3), "neck ring y", ring[:, 1].min().round(3), ring[:, 1].max().round(3), "x", ring[:, 0].max().round(3), "z", ring[:, 2].min().round(3), ring[:, 2].max().round(3),
              "| shoulder top", tip[tip[:, 1].argmax()].round(3), "low", tip[tip[:, 1].argmin()].round(3), "| chest", *(f.round(h).round(2) for h in (0.40, 0.36, 0.20, 0.118, 0.0)), "| arm", *(f.arm_round(a).round(3) for a in (0.08, 0.2, 0.35, 0.42)), "max along", f.along[f.is_cloth].max().round(3),
              "| leg", *(f.leg_round(h).round(2) for h in (-0.05, -0.2, -0.37, -0.5, -0.70)), "| levels", *(f.level(h).round(3) for h in (0.44, 0.40, 0.2, 0.118, 0, -0.369, -0.745)))
