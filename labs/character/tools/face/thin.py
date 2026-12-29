"""Fewer triangles over the same points: edges close onto one of their ends, cheapest first, judged in several poses at once."""
from __future__ import annotations

import heapq
from collections import defaultdict

import numpy as np

EDGE_WEIGHT = 30.0


def thin(tris: np.ndarray, poses: list[np.ndarray], importance: np.ndarray, fixed: np.ndarray, targets: list[int], normal_limit: float = 0.2) -> list[np.ndarray]:
    """One triangle list per target. `fixed` points never go; `importance` makes a point's surroundings dearer to change."""
    around: dict[int, set[int]] = defaultdict(set)
    face = {i: tuple(t) for i, t in enumerate(tris.tolist())}
    for i, t in face.items():
        for v in t:
            around[v].add(i)
    used = sorted(around)
    quadric = np.zeros((len(poses), len(importance), 4, 4))
    uses: dict[tuple[int, int], list[int]] = defaultdict(list)
    for i, (a, b, c) in face.items():
        for u, v in ((a, b), (b, c), (c, a)):
            uses[(min(u, v), max(u, v))].append(i)
    for k, p in enumerate(poses):
        n = np.cross(p[tris[:, 1]] - p[tris[:, 0]], p[tris[:, 2]] - p[tris[:, 0]])
        area = np.linalg.norm(n, axis=1)
        n = n / np.maximum(area, 1e-15)[:, None]
        plane = np.c_[n, -(n * p[tris[:, 0]]).sum(axis=1)]
        q = plane[:, :, None] * plane[:, None, :] * area[:, None, None]
        for c in range(3):
            np.add.at(quadric[k], tris[:, c], q)
        for (a, b), owners in uses.items():
            if len(owners) == 1:
                along = p[b] - p[a]
                side = np.cross(along, n[owners[0]])
                side /= max(np.linalg.norm(side), 1e-15)
                e = np.r_[side, -side @ p[a]]
                q1 = np.outer(e, e) * (along @ along) * EDGE_WEIGHT
                quadric[k, a] += q1
                quadric[k, b] += q1
    rim = defaultdict(int)
    for (a, b), owners in uses.items():
        if len(owners) == 1:
            rim[a] += 1
            rim[b] += 1
    homes = [np.c_[p, np.ones(len(p))] for p in poses]
    base = poses[0]

    def cost(gone: int, kept: int) -> float:
        total = 0.0
        for k, h in enumerate(homes):
            total += float(h[kept] @ (quadric[k, gone] + quadric[k, kept]) @ h[kept])
        length = base[gone] - base[kept]
        return (max(total, 0.0) + 2e-7 * float(length @ length)) * max(importance[gone], importance[kept])

    beside = {v: {u for i in around[v] for u in face[i]} - {v} for v in used}
    stamp = defaultdict(int)
    heap: list[tuple[float, int, int, int, int]] = []

    def offer(a: int, b: int) -> None:
        for gone, kept in ((a, b), (b, a)):
            if not fixed[gone] and not (rim[gone] and not rim[kept]):
                heapq.heappush(heap, (cost(gone, kept), gone, kept, stamp[gone], stamp[kept]))

    for a in used:
        for b in beside[a]:
            if a < b:
                offer(a, b)
    results = []
    for target in targets:
        while len(face) > target and heap:
            _, gone, kept, s1, s2 = heapq.heappop(heap)
            if gone not in around or kept not in around or stamp[gone] != s1 or stamp[kept] != s2:
                continue
            shared = around[gone] & around[kept]
            if not shared or len(beside[gone] & beside[kept]) != len(shared):
                continue
            if not _keeps_shape(gone, kept, shared, around, face, poses, normal_limit):
                continue
            for i in shared:
                for v in face[i]:
                    around[v].discard(i)
                del face[i]
            for i in list(around[gone]):
                face[i] = tuple(kept if v == gone else v for v in face[i])
                around[kept].add(i)
            quadric[:, kept] += quadric[:, gone]
            touched = beside.pop(gone)
            del around[gone]
            for v in touched:
                beside[v].discard(gone)
                if v != kept:
                    beside[v].add(kept)
                    beside[kept].add(v)
            stamp[kept] += 1
            for v in beside[kept]:
                offer(kept, v)
        results.append(np.array(list(face.values())))
    return results


def _keeps_shape(gone, kept, shared, around, face, poses, limit) -> bool:
    for i in around[gone] - shared:
        t = face[i]
        moved = [kept if v == gone else v for v in t]
        for p in poses:
            a = np.cross(p[t[1]] - p[t[0]], p[t[2]] - p[t[0]])
            b = np.cross(p[moved[1]] - p[moved[0]], p[moved[2]] - p[moved[0]])
            la, lb = np.sqrt(a @ a), np.sqrt(b @ b)
            if lb < 1e-12 or a @ b < limit * la * lb:
                return False
            edge = max(np.sum((p[moved[k]] - p[moved[k - 1]]) ** 2) for k in range(3))
            if lb < 0.06 * edge and lb < 0.5 * la:
                return False
    return True
