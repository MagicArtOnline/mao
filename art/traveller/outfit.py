"""What the traveller wears, from the skin out: trousers and boots, a shirt, a dark vest, a long coat split in front and behind, and half a
mantle over the left shoulder, so that the right arm, which casts, is free. All sizes in metres; the tables run from the top down."""
from __future__ import annotations

import numpy as np

import cloth
from cloth import Sheet, Trim, along, facing, lump, mirror, ribbon, round_body, sew
from form import Form
from glb import Surface
from shape import smooth

FRONT, UP = np.array([0.0, 0, 1]), np.array([0.0, 1, 0])


class Tailor:
    """Knows the body it dresses: where its joints are and which bone carries what."""

    def __init__(self, f: Form, bones: list[str], joints: np.ndarray):
        self.f, self.bones, self.joints = f, bones, joints
        self.swap = np.array([bones.index(b[:-2] + {"_l": "_r", "_r": "_l"}[b[-2:]]) if b[-2:] in ("_l", "_r") else i for i, b in enumerate(bones)])

    def joint(self, name: str) -> np.ndarray:
        return self.joints[self.bones.index(name)]

    def by(self, count: int, **shares: np.ndarray) -> np.ndarray:
        w = np.zeros((count, len(self.bones)))
        for name, share in shares.items():
            w[:, self.bones.index(name)] += share
        return w / np.maximum(w.sum(axis=1, keepdims=True), 1e-9)

    def trunk(self, p: np.ndarray, u=None, v=None) -> np.ndarray:
        """Hips to collar by height; the shoulders give a little to the arms."""
        y, x = p[:, 1], p[:, 0]
        steps = [("pelvis", 1.03), ("spine_01", 1.11), ("spine_02", 1.18), ("spine_03", 1.27)]
        up = [smooth(a[1] + 0.01, b[1] + 0.01, y) for a, b in zip(steps, steps[1:])]
        shares = {"pelvis": 1 - up[0], "spine_01": up[0] - up[1], "spine_02": up[1] - up[2], "spine_03": up[2]}
        arm = smooth(0.105, 0.215, np.abs(x)) * smooth(1.30, 1.43, y)
        neck = smooth(1.525, 1.60, y)
        out = self.by(len(p), **{k: s * (1 - arm) * (1 - neck) for k, s in shares.items()}, neck_01=neck * (1 - arm))
        for side, s in (("l", x >= 0), ("r", x < 0)):
            out[:, self.bones.index(f"clavicle_{side}")] += arm * 0.45 * s
            out[:, self.bones.index(f"upperarm_{side}")] += arm * 0.55 * s
        return out / out.sum(axis=1, keepdims=True)

    def limb(self, *chain: str, soft: float = 0.07):
        """Along a chain of joints, each hands over to the next round its joint."""
        places = np.array([self.joint(b) for b in chain])

        def weigh(p: np.ndarray, u=None, v=None) -> np.ndarray:
            w = np.zeros((len(p), len(self.bones)))
            left = np.ones(len(p))
            for a, b, name in zip(places, places[1:], chain):
                way = (b - a) / np.linalg.norm(b - a)
                past = smooth(-soft, soft, (p - b) @ way)
                w[:, self.bones.index(name)] = left * (1 - past)
                left = left * past
            w[:, self.bones.index(chain[-1])] = left
            return w
        return weigh

    def one(self, name: str):
        return lambda p, u=None, v=None: self.by(len(p), **{name: np.ones(len(p))})

    def both(self, s: Surface) -> list[Surface]:
        return [s, mirror(s, self.swap)]


def folds(rows: list[tuple]):
    """Few drawn folds: (where round u, where along v, width in u, length in v, depth, slant)."""
    def fold(u: np.ndarray, v: np.ndarray) -> np.ndarray:
        out = 0 * (u + v)
        for at, down, wide, long, deep, slant in rows:
            d = (u - at - slant * (v - down) + 0.5) % 1 - 0.5
            out = out + deep * np.exp(-np.abs(d / wide) ** 1.6) * np.exp(-((v - down) / long) ** 2)
        return out
    return fold


# ---------------------------------------------------------------- pieces

def trousers(t: Tailor) -> list[Surface]:
    hip, knee, ankle = t.joint("thigh_l") + [0.0, 0.03, 0.010], t.joint("calf_l"), t.joint("foot_l")
    low = knee + (ankle - knee) * 0.32
    path = np.array([hip, hip * 0.5 + knee * 0.5 + [0.004, 0, 0.008], knee, low])
    rows = [(0.090, 0.085, 0.072, 0.080), (0.090, 0.084, 0.078, 0.085), (0.082, 0.076, 0.074, 0.076), (0.070, 0.064, 0.062, 0.062), (0.060, 0.062, 0.057, 0.056), (0.050, 0.054, 0.048, 0.047)]
    fold = folds([(0.02, 0.72, 0.06, 0.022, 0.005, 1.2), (0.95, 0.80, 0.07, 0.020, 0.005, -1.5), (0.55, 0.76, 0.10, 0.020, 0.006, 0.6), (0.15, 0.14, 0.05, 0.05, 0.005, 0.9)])
    grid = along(path, rows, FRONT, 48, 80, fold)
    # the hip stays well inside the coat, also when the leg swings
    outer = np.maximum(grid[..., 0] - 0.085, 0)
    grid[..., 0] -= outer * 0.62 * smooth(0.78, 0.93, grid[..., 1])
    leg = Sheet(grid, True)
    weigh = t.limb("thigh_l", "calf_l", "foot_l")

    def hipwards(p, u, v):
        w = weigh(p, u, v)
        share = smooth(0.93, 1.02, p[:, 1])[:, None] * 0.9
        return w * (1 - share) + t.one("pelvis")(p) * share
    return t.both(sew(leg, hipwards, "trousers", 20, 18, shade=lambda u, v: 1 - 0.7 * smooth(0.16, 0.02, v)))


def boots(t: Tailor) -> list[Surface]:
    knee, ankle, ball = t.joint("calf_l"), t.joint("foot_l"), t.joint("ball_l")
    way = (ankle - knee) / np.linalg.norm(ankle - knee)
    start = knee + way * (knee[1] - 0.50) / -way[1]
    shaft = np.array([start, start * 0.5 + ankle * 0.5 + [0, 0, -0.014], ankle + [0, 0.035, -0.004], ankle + [0, -0.055, -0.004]])
    rows = [(0.074, 0.078, 0.070, 0.068), (0.064, 0.074, 0.064, 0.060), (0.050, 0.056, 0.050, 0.048), (0.047, 0.050, 0.043, 0.043), (0.052, 0.052, 0.042, 0.042)]
    fold = folds([(0.0, 0.86, 0.16, 0.035, -0.004, 0.0), (0.0, 0.78, 0.14, 0.03, 0.004, 0.0), (0.5, 0.84, 0.12, 0.03, 0.004, 0.0)])
    shin = t.limb("calf_l", "foot_l", soft=0.05)
    out = [sew(Sheet(along(shaft, rows, FRONT, 40, 60, fold), True), shin, "boot", 16, 18, Trim("trim_dark", high=0.030, rise=0.004), "lining_dark", gloss=0.5)]
    # a strap over the instep, buckled outside
    ring = along(shaft, [tuple(r + 0.003 for r in row) for row in rows], FRONT, 60, 60, fold)[45]
    outwards = ring - ring.mean(axis=0)
    buckle = np.argmax(outwards[:, 0])
    out += [ribbon(ring[::3], outwards[::3], 0.022, 0.004, shin, "trim_dark", 0.5, closed=True),
            lump(ring[buckle] + [0.004, 0, 0], (0.012, 0.015, 0.004), facing(outwards[buckle]), shin, "brass", 1.0, 5.0, 12, 6)]
    # the foot: rings from the heel to the toe, a sole under them
    side = np.array([ball[0] - ankle[0], 0, ball[2] - ankle[2]])
    side /= np.linalg.norm(side)
    heel = np.array([ankle[0], 0, ankle[2]]) - side * 0.062
    v = np.linspace(0, 1, 50)
    # share, half width, height of the instep
    s, wide, tall = cloth.table([(0.0, 0.006, 0.060), (0.03, 0.030, 0.085), (0.12, 0.037, 0.105), (0.30, 0.037, 0.110), (0.48, 0.041, 0.085), (0.66, 0.047, 0.062), (0.82, 0.047, 0.054), (0.94, 0.039, 0.047), (1.0, 0.016, 0.032)], v).T
    a = np.arange(40) * 2 * np.pi / 40
    across = np.cross(UP, side)
    x = np.sin(a)[None] * wide[:, None]
    y = np.where(np.cos(a)[None] > 0, 0.018 + (tall[:, None] - 0.018) * np.abs(np.cos(a)[None]) ** 0.85, 0.018 - 0.004 * np.abs(np.cos(a)[None]))
    x = np.where(np.cos(a)[None] < 0, np.sign(x) * np.abs(np.sin(a)[None]) ** 0.35 * wide[:, None], x)
    foot = heel + side * (s * 0.292)[:, None, None] + across * x[..., None] + UP * y[..., None]
    toes = t.limb("foot_l", "ball_l", soft=0.03)
    out.append(sew(Sheet(foot[::-1], True), toes, "boot", 18, 18, gloss=0.5))
    # the sole
    rim = np.concatenate([np.stack([s * 0.292 - 0.003 + 0.006 * s, wide + 0.004], 1), np.stack([s * 0.292 - 0.003 + 0.006 * s, -wide - 0.004], 1)[::-1]])
    rim = rim[np.linspace(0, len(rim) - 1, 44).astype(int)]
    ring = heel + side * rim[:, :1] + across * rim[:, 1:]
    middle = ring.mean(axis=0)
    levels = [(0.985, 0.020), (1.0, 0.014), (0.985, 0.0), (0.02, 0.0)]
    sole = Sheet(np.array([middle + (ring - middle) * k + UP * y_ for k, y_ in levels])[:, ::-1], True)
    out.append(sew(sole, toes, "sole", 4, 26, gloss=0.3))
    return [b for piece in out for b in t.both(piece)]


def arm_line(t: Tailor) -> tuple[np.ndarray, list[tuple]]:
    """The sleeve's way from the collar bone to the wrist, and how wide it is there."""
    shoulder, elbow, wrist = t.joint("upperarm_l"), t.joint("lowerarm_l"), t.joint("hand_l")
    way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
    path = np.array([[0.100, 1.466, 0.010], shoulder + [-0.010, -0.014, -0.002], shoulder * 0.45 + elbow * 0.55, elbow, elbow * 0.45 + wrist * 0.55, wrist - way * 0.012])
    return path, [(0.066, 0.064, 0.056, 0.060), (0.066, 0.066, 0.062, 0.062), (0.058, 0.060, 0.055, 0.057), (0.053, 0.053, 0.051, 0.051), (0.050, 0.046, 0.048, 0.048), (0.045, 0.041, 0.043, 0.043)]


def sleeve(t: Tailor) -> list[Surface]:
    elbow, wrist = t.joint("lowerarm_l"), t.joint("hand_l")
    way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
    path, rows = arm_line(t)
    fold = folds([(0.05, 0.56, 0.10, 0.018, 0.010, 0.8), (0.92, 0.62, 0.10, 0.016, 0.009, -0.8), (0.10, 0.49, 0.08, 0.015, 0.008, 1.0), (0.45, 0.60, 0.12, 0.025, 0.006, 0.0), (0.70, 0.30, 0.06, 0.045, 0.006, 1.2), (0.30, 0.36, 0.05, 0.060, 0.005, -1.2), (0.95, 0.70, 0.09, 0.016, 0.006, 0.9)])
    limb = t.limb("upperarm_l", "lowerarm_l", "hand_l", soft=0.055)

    def weigh(p, u, v):
        share = smooth(0.205, 0.105, p[:, 0])[:, None]
        return limb(p) * (1 - share) + t.trunk(p) * share
    tube = sew(Sheet(along(path, rows, FRONT, 48, 90, fold), True), weigh, "coat", 26, 16)
    # the turned cuff stands off the sleeve, wider towards the elbow
    at = lambda back: wrist - way * back
    turned = [(0.066, 0.060, 0.062, 0.062), (0.060, 0.055, 0.057, 0.057), (0.052, 0.048, 0.050, 0.050)]
    cuff = sew(Sheet(along(np.array([at(0.125), at(0.065), at(0.004)]), turned, FRONT, 40, 30), True), t.one("lowerarm_l"), "mantle", 4, 20, Trim("trim", high=0.010), "lining")
    under = [(0.041, 0.038, 0.040, 0.040), (0.035, 0.030, 0.032, 0.032)]
    shirt_end = sew(Sheet(along(np.array([at(0.03), at(-0.014)]), under, FRONT, 32, 12), True), t.one("lowerarm_l"), "shirt", 4, 20, None, "shirt")
    return [b for piece in (tube, cuff, shirt_end) for b in t.both(piece)]


def shirt(t: Tailor) -> list[Surface]:
    """Only its collar and chest show."""
    chest = [(1.560, 0.066, 0.078, -0.052), (1.535, 0.074, 0.082, -0.060), (1.505, 0.105, 0.092, -0.072), (1.47, 0.140, 0.104, -0.080), (1.41, 0.168, 0.124, -0.084), (1.34, 0.150, 0.118, -0.074)]
    body = sew(Sheet(round_body(chest, 60, 40), True), t.trunk, "shirt", 8, 26, shade=lambda u, v: 1 - 0.5 * smooth(0.12, 0.0, v))
    collar = [(1.584, 0.073, 0.086, -0.060), (1.572, 0.080, 0.096, -0.064), (1.540, 0.092, 0.106, -0.068)]  # folded down
    stand = sew(Sheet(round_body(collar, 60, 20, [(1.584, 0.030), (1.540, 0.085)], [(1.584, 0.970), (1.540, 0.915)])), t.trunk, "shirt", 5, 36, None, "shirt")
    return [body, stand]


CHEST = [(1.528, 0.092, 0.080, -0.068), (1.505, 0.122, 0.092, -0.080), (1.470, 0.156, 0.112, -0.090), (1.400, 0.182, 0.138, -0.096), (1.320, 0.176, 0.144, -0.094), (1.220, 0.158, 0.138, -0.086), (1.130, 0.150, 0.137, -0.086), (1.050, 0.156, 0.138, -0.106)]


def vest(t: Tailor) -> list[Surface]:
    rows = [(y, w - 0.006, f - 0.006, b + 0.010) for y, w, f, b in CHEST[3:]] + [(0.985, 0.162, 0.124, -0.108), (0.930, 0.150, 0.100, -0.090)]
    return [sew(Sheet(round_body(rows, 80, 60), True), t.trunk, "vest", 10, 26)]


def coat(t: Tailor) -> list[Surface]:
    # it meets under the breast and opens to the collar and over the belt
    edge = [(1.53, 0.120), (1.47, 0.088), (1.38, 0.040), (1.30, 0.016), (1.15, 0.016), (1.05, 0.034)]
    other = [(y, 1 - e) for y, e in edge]
    body = sew(Sheet(round_body(CHEST, 110, 110, edge, other, fold=folds([(0.16, 0.74, 0.07, 0.035, 0.007, 0.9), (0.84, 0.74, 0.07, 0.035, 0.007, -0.9), (0.20, 0.86, 0.09, 0.030, 0.006, 0.6), (0.80, 0.86, 0.09, 0.030, 0.006, -0.6), (0.5, 0.80, 0.10, 0.035, 0.007, 0.0), (0.42, 0.70, 0.05, 0.030, 0.005, 1.0), (0.58, 0.70, 0.05, 0.030, 0.005, -1.0)]))), t.trunk, "coat", 14, 30,
               Trim("trim", sides=0.011), "lining")
    stand = [(1.612, 0.099, 0.094, -0.094), (1.575, 0.092, 0.088, -0.084), (1.515, 0.102, 0.084, -0.074)]
    collar = sew(Sheet(round_body(stand, 70, 30, [(1.612, 0.150), (1.515, 0.112)], [(1.612, 0.850), (1.515, 0.888)])), t.trunk, "mantle", 5, 32, Trim("trim", high=0.008, sides=0.008), "lining")
    return [body, collar] + skirts(t)


SKIRT = [(1.085, 0.153, 0.138, -0.090), (1.020, 0.172, 0.148, -0.118), (0.900, 0.212, 0.168, -0.152), (0.760, 0.246, 0.186, -0.186), (0.620, 0.268, 0.196, -0.214), (0.545, 0.276, 0.198, -0.226)]
# the chains that swing it: name, share of a turn; joints at these heights
TAILS = {"tail_front": 0.105, "tail_side": 0.265, "tail_back": 0.435}
TAIL_JOINTS = (1.000, 0.860, 0.710)


def tail_bones(side: float) -> dict[str, list[np.ndarray]]:
    out = {}
    for name, u in TAILS.items():
        grid = round_body(SKIRT, 3, 200, u - 0.001, u + 0.001, 2.2)[:, 1]
        out[name] = [grid[np.argmin(np.abs(grid[:, 1] - y))] * [side, 1, 1] for y in TAIL_JOINTS]
    return out


def skirts(t: Tailor) -> list[Surface]:
    fold = folds([(0.105, 1.0, 0.022, 0.55, 0.016, 0.02), (0.150, 1.0, 0.018, 0.45, -0.012, 0.0), (0.190, 1.0, 0.024, 0.62, 0.026, 0.0), (0.245, 1.0, 0.020, 0.50, -0.014, 0.0), (0.300, 1.0, 0.024, 0.58, 0.026, 0.01), (0.350, 1.0, 0.018, 0.45, -0.014, 0.0), (0.400, 1.0, 0.024, 0.66, 0.028, 0.0), (0.450, 1.0, 0.016, 0.50, -0.012, 0.0)])
    grid = round_body(SKIRT, 90, 90, [(1.085, 0.040), (0.545, 0.085)], [(1.085, 0.498), (0.545, 0.487)], 2.2, fold)
    # the hem falls a little to the back
    grid[..., 1] -= 0.045 * smooth(0.12, 0.45, np.linspace(0, 1, 90))[None] * smooth(0.95, 0.55, grid[..., 1])

    def weigh(p, u, v):
        turn = np.arctan2(p[:, 0], p[:, 2] + 0.015) / (2 * np.pi)
        near = np.stack([np.exp(-((turn - at) / 0.075) ** 2) for at in TAILS.values()], axis=1)
        near /= near.sum(axis=1, keepdims=True)
        w = np.zeros((len(p), len(t.bones)))
        down = [smooth(y + 0.055, y - 0.055, p[:, 1]) for y in TAIL_JOINTS]
        w[:, t.bones.index("pelvis")] = 1 - down[0]
        for k, name in enumerate(TAILS):
            for j in range(3):
                w[:, t.bones.index(f"{name}_{j + 1}_l")] = near[:, k] * (down[j] - (down[j + 1] if j < 2 else 0))
        # in front it lies on the thigh and gives way to it
        lies = 0.55 * smooth(0.36, 0.16, turn) * smooth(0.99, 0.86, p[:, 1])
        w *= 1 - lies[:, None]
        w[:, t.bones.index("thigh_l")] += lies
        return w
    drawn = lambda u, v: smooth(0.42, 0.95, v)
    return t.both(sew(Sheet(grid), weigh, "coat", 12, 34, Trim("trim", low=0.015, sides=0.011), "lining", shade=lambda u, v: 1 - 0.55 * smooth(0.09, 0.0, v), drawn=drawn))


MANTLE = [(1.556, 0.098, 0.094, -0.084), (1.540, 0.160, 0.112, -0.100), (1.508, 0.250, 0.130, -0.114), (1.440, 0.335, 0.164, -0.134), (1.355, 0.410, 0.186, -0.156), (1.265, 0.475, 0.196, -0.178)]


MANTLE_CHAINS = {"cape_arm_fore": 0.08, "cape_arm_side": 0.32, "cape_arm_rear": 0.52, "cape_arm_aft": 0.70, "cape": 0.90}  # where each hangs, from the front edge to the back one
MANTLE_JOINTS = (0.22, 0.55)  # from the neck down


def mantle_sheet() -> np.ndarray:
    fold = folds([(0.09, 1.0, 0.020, 0.55, 0.018, 0.0), (0.13, 1.0, 0.016, 0.50, -0.012, 0.0), (0.17, 1.0, 0.020, 0.62, 0.024, 0.0), (0.215, 1.0, 0.018, 0.50, -0.014, 0.0), (0.265, 1.0, 0.022, 0.60, 0.024, 0.0), (0.315, 1.0, 0.018, 0.50, -0.014, 0.0), (0.36, 1.0, 0.022, 0.64, 0.026, 0.0), (0.405, 1.0, 0.016, 0.50, -0.014, 0.0), (0.45, 1.0, 0.020, 0.62, 0.024, 0.0), (0.495, 1.0, 0.016, 0.50, -0.010, 0.0)])
    first, last = [(1.556, 0.120), (1.475, 0.055), (1.265, 0.095)], [(1.556, 0.60), (1.475, 0.585), (1.265, 0.530)]
    grid = round_body(MANTLE, 110, 80, first, last, 2.15, fold)
    u = np.linspace(0, 1, 110)[None]
    v = np.linspace(0, 1, 80)[:, None]
    # shorter in front, longest behind
    grid[..., 1] -= smooth(0.45, 0.95, u) * 0.21 * v ** 1.5
    grid[..., 2] -= smooth(0.50, 0.95, u) * 0.018 * v ** 1.5
    return grid


def mantle_bones() -> dict[str, list[np.ndarray]]:
    """The chains that hang over the arm, their joints on the cloth itself."""
    grid = mantle_sheet()
    row = [grid[round(v * 79)] for v in MANTLE_JOINTS]
    return {name: [r[round(at * 109)] for r in row] for name, at in MANTLE_CHAINS.items() if name != "cape"}


def mantle(t: Tailor) -> list[Surface]:
    def weigh(p, u, v):
        w = t.trunk(p)
        w[:, t.bones.index("clavicle_l")] += w[:, t.bones.index("upperarm_l")]  # the arm carries the cloth by touch alone
        w[:, t.bones.index("upperarm_l")] = 0
        hangs, low = smooth(MANTLE_JOINTS[0] - 0.12, MANTLE_JOINTS[0] + 0.12, v), smooth(MANTLE_JOINTS[1] - 0.16, MANTLE_JOINTS[1] + 0.16, v)
        w *= (1 - hangs)[:, None]
        for k, name in enumerate(MANTLE_CHAINS):
            near = np.interp(u, list(MANTLE_CHAINS.values()), np.eye(len(MANTLE_CHAINS))[k])
            w[:, t.bones.index(name + "_1")] += hangs * near * (1 - low)
            w[:, t.bones.index(name + "_2")] += hangs * near * low
        return w
    cloth_ = sew(Sheet(mantle_sheet()), weigh, "mantle", 12, 44, Trim("trim", low=0.016, sides=0.011), "lining", drawn=lambda u, v: smooth(0.30, 0.95, v))
    # held by a cord from the clasp over the breast and round the right shoulder's front
    clasp = np.array([0.036, 1.462, 0.126])
    cord = ribbon(np.array([clasp + [0.02, 0.004, 0.0], [0.0, 1.448, 0.139], [-0.055, 1.462, 0.130], [-0.098, 1.497, 0.092], [-0.104, 1.522, 0.040]]), np.array([(0.0, 0.1, 1), (0, 0.1, 1), (-0.2, 0.25, 1), (-0.5, 0.8, 0.8), (-0.4, 1, 0.0)]), 0.012, 0.005, t.trunk, "cord", 0.0, 40, rise=0.004)
    disc = facing(np.array([0.15, 0.2, 1.0]))
    return [cloth_, cord, lump(clasp + [0, 0, 0.008], (0.021, 0.021, 0.006), disc, t.one("spine_03"), "brass", 1.0, 2.0, 24, 8), lump(clasp + [0.001, 0.001, 0.013], (0.010, 0.010, 0.006), disc, t.one("spine_03"), "mantle", 1.0, 2.0, 18, 8)]


def belt(t: Tailor) -> list[Surface]:
    pelvis = t.trunk
    ring = round_body([(1.090, 0.158, 0.146, -0.098), (1.075, 0.160, 0.147, -0.102), (1.060, 0.162, 0.148, -0.107)], 90, 3)[1]
    middle = ring.mean(axis=0)
    out = [ribbon(ring, (ring - middle) * [1, 0, 1.2], 0.040, 0.006, pelvis, "belt", 0.5, closed=True, rise=0.001)]
    front = facing(FRONT)
    for x, y, a, b in ((0, 0.021, 0.026, 0.004), (0, -0.021, 0.026, 0.004), (-0.024, 0, 0.004, 0.024), (0.024, 0, 0.004, 0.024)):  # a square buckle
        out.append(lump(np.array([x, 1.075 + y, 0.155]), (a, b, 0.005), front, pelvis, "brass", 1.0, 5.0, 12, 6))
    # a pouch behind the right hip, and a roll of maps on the left
    hang = t.one("pelvis")
    way = np.array([-0.80, 0.02, -0.42])
    at = np.array([-0.158, 1.022, -0.052])
    out += [lump(at, (0.048, 0.050, 0.026), facing(way), hang, "belt", 0.5, 5.0), lump(at + way * 0.012 + UP * 0.022, (0.050, 0.031, 0.026), facing(way), hang, "boot", 0.5, 5.0), lump(at + way * 0.045 + UP * 0.000, (0.008, 0.008, 0.005), facing(way), hang, "brass", 1.0, 2.0, 14, 6)]
    roll = np.array([0.176, 1.020, -0.075])
    lie = facing(np.array([0.30, 0.42, 0.86]), np.array([0.0, 1, -0.4]))
    out += [lump(roll, (0.023, 0.023, 0.098), lie, hang, "paper", 0.0, 2.6, 20, 12), *(lump(roll + lie[:, 2] * d, (0.0250, 0.0250, 0.008), lie, hang, "boot", 0.5, 2.6, 20, 8) for d in (-0.052, 0.052)),
            *(lump(roll + lie[:, 2] * d, (0.0245, 0.0245, 0.008), lie, hang, "boot", 0.5, 2.6, 20, 8) for d in (-0.094, 0.094))]
    # the surveyor's bob on its cord
    bob = np.array([-0.092, 0.945, 0.147])
    out += [ribbon(np.array([[-0.090, 1.060, 0.143], [-0.092, 1.00, 0.147], bob + [0, 0.018, 0]]), FRONT, 0.004, 0.004, t.one("pelvis"), "cord", 0.0, 12),
            lump(bob, (0.0105, 0.020, 0.0105), np.eye(3), hang, "brass", 1.0, 1.6, 14, 10), lump(bob + [0, 0.017, 0], (0.007, 0.004, 0.007), np.eye(3), hang, "brass", 1.0, 3.0, 12, 6)]
    return out


def guard(t: Tailor) -> list[Surface]:
    """Two leather plates on the shoulder of the casting arm, the upper over the lower."""
    path, rows = arm_line(t)
    out = []
    for first, last, off in ((0.19, 0.31, 0.007), (0.07, 0.23, 0.011)):
        ring = along(path, [tuple(r + off for r in row) for row in rows], FRONT, 64, 100)[int(first * 100):int(last * 100)]
        outer = np.argsort(-(ring[len(ring) // 2] @ np.array([0.70, 0.71, 0.0])))[:30]
        plate = ring[:, np.sort(outer)]
        out.append(t.both(sew(Sheet(plate), t.limb("clavicle_l", "upperarm_l", "lowerarm_l", soft=0.05), "belt", 4, 14, Trim("trim_dark", low=0.007, sides=0.007, rise=0.001), "lining_dark", gloss=0.5))[1])
    return out


def dressed(t: Tailor) -> list[Surface]:
    return trousers(t) + boots(t) + shirt(t) + vest(t) + sleeve(t) + coat(t) + mantle(t) + guard(t) + belt(t)
