"""Closes the seams of a garment that stands round a form in loose pieces, before gravity is let in.

Blender's own sewing threads pull so hard that thin cloth jumps through the body. This does the same job slowly: points sewn together are one
point, every side goes back to the length it has in the pattern, and no point may enter the body."""
from __future__ import annotations

import numpy as np
from mathutils.bvhtree import BVHTree


class Body:
    """The solid things the cloth must stay out of."""

    def __init__(self, points, tris):
        self.points, self.tris = points, tris
        self.tree = BVHTree.FromPolygons(points.tolist(), tris.tolist())

    def clear(self, at, room):
        out = at.copy()
        for i, p in enumerate(at.tolist()):
            near, normal, _, _ = self.tree.find_nearest(p)
            high = sum((p[k] - near[k]) * normal[k] for k in range(3))
            if high < room:
                out[i] = [p[k] + normal[k] * (room - high) for k in range(3)]
        return out


    def hold(self, at):
        """Which place of the body each point goes with: a triangle and the shares of its corners."""
        corners = np.empty((len(at), 3), int)
        near = np.empty((len(at), 3))
        for i, p in enumerate(at.tolist()):
            place, _, face, _ = self.tree.find_nearest(p)
            corners[i], near[i] = self.tris[face], place
        a, b, c = (self.points[corners[:, k]] for k in range(3))
        n = np.cross(b - a, c - a)
        size = np.maximum((n * n).sum(1), 1e-18)
        u = (np.cross(b - near, c - near) * n).sum(1) / size
        v = (np.cross(c - near, a - near) * n).sum(1) / size
        return corners, np.stack([u, v, 1 - u - v], 1)[:, :, None]


def joined(count, sewn):
    """Points sewn together get one number."""
    head = np.arange(count)
    while True:
        low = np.minimum(head[sewn[:, 0]], head[sewn[:, 1]])
        new = head.copy()
        np.minimum.at(new, sewn[:, 0], low)
        np.minimum.at(new, sewn[:, 1], low)
        new = new[new]
        if (new == head).all():
            return np.unique(head, return_inverse=True)[1]
        head = new


def sides(tris):
    return np.unique(np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), 1), axis=0)


def close(start, flat, tris, sewn, body: Body, room, rounds, fixed=None):
    """The sewn garment, one place for each of the points; those of a seam share theirs. `fixed` ones stay where they are."""
    head = joined(len(start), sewn)
    n = head.max() + 1
    many = np.bincount(head)

    def gather(values):
        return np.stack([np.bincount(head, values[:, k], n) for k in range(3)], 1) / many[:, None]

    at = gather(start)
    side = sides(tris)
    rest = np.linalg.norm(flat[side[:, 0]] - flat[side[:, 1]], axis=1)
    a, b = head[side[:, 0]], head[side[:, 1]]
    use = a != b
    a, b, rest = a[use], b[use], rest[use]
    load = np.bincount(a, minlength=n) + np.bincount(b, minlength=n)
    before = at.copy()
    if fixed is not None and fixed.any():
        stay = np.unique(head[fixed])
        spot = np.stack([np.bincount(head[fixed], start[fixed, k], n) for k in range(3)], 1)[stay] / np.bincount(head[fixed], minlength=n)[stay, None]
        at[stay] = before[stay] = spot
    else:
        stay, spot = [], np.zeros((0, 3))
    for r in range(rounds):
        # carries its way on a little, which makes the slow large movements quick
        push = at + 0.9 * (at - before)
        before = at
        at = push
        for _ in range(4):
            way = at[b] - at[a]
            far = np.linalg.norm(way, axis=1)
            by = way * (0.5 * (far - rest) / np.maximum(far, 1e-9))[:, None]
            move = np.stack([np.bincount(a, by[:, k], n) - np.bincount(b, by[:, k], n) for k in range(3)], 1)
            at = at + move * (1.6 / load)[:, None]
        # a little evenness keeps it from crumpling
        even = np.stack([np.bincount(a, at[b, k], n) + np.bincount(b, at[a, k], n) for k in range(3)], 1) / load[:, None]
        at = at + (even - at) * (0.12 if r < rounds * 0.7 else 0.03)
        at = body.clear(at, room)
        at[stay] = spot
    strain = np.linalg.norm(at[b] - at[a], axis=1) / rest
    return at[head], strain
