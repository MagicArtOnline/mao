"""How each garment is drafted from the measures of a form: outlines in metres, seams, and where the pieces start before they are sewn.

Upper garments are drawn with y as the height on the standing form; legs too; sleeves with y along the arm (0 at the armpit line)."""
from __future__ import annotations

import numpy as np

from form import Form, neck_field, smooth, unit
from pattern import Garment, Piece, curve, length


class Tape:
    """What a tailor would measure once for all garments."""

    def __init__(self, f: Form):
        self.f = f
        self.chest = max(f.round(0.40), f.round(0.36))
        self.waist, self.hip = f.round(0.20), max(f.round(0.0), f.round(-0.03), f.round(0.05), f.round(0.118))
        ring = f.neck_ring()
        self.neck_x = ring[:, 0].max()
        self.neck_side = ring[ring[:, 0] > 0.85 * self.neck_x][:, 1].mean()
        self.neck_front, self.neck_back = ring[ring[:, 2] > ring[:, 2].max() - 0.01][:, 1].mean(), ring[ring[:, 2] < ring[:, 2].min() + 0.01][:, 1].mean()
        self.neck_z = (ring[:, 2].min(), ring[:, 2].max())
        near = f.is_cloth & (np.abs(f.along + 0.006) < 0.008) & (f.home[:, 0] > 0)
        band = f.rest[near]
        self.tip = band[band[:, 1].argmax()]
        self.armpit = f.rest[f.is_cloth & (np.abs(f.along - 0.012) < 0.012) & (f.home[:, 0] > 0)][:, 1].min()
        torso = f.rest[f.is_cloth & (f.along < -0.004)]
        self.torso = torso
        middle = f.rest[f.is_cloth & (np.abs(f.home[:, 0]) < 0.010) & (f.home[:, 1] < 0.1)]
        self.crotch = middle[:, 1].min()
        self.levels = np.linspace(self.crotch + 0.01, self.tip[1] + 0.03, 40)
        self.halves = np.array([self._half(y) for y in self.levels])

    def _half(self, y):
        """Half width, front and back of the torso at a height."""
        p = self.torso[np.abs(self.torso[:, 1] - y) < 0.02]
        top = smooth(self.armpit - 0.02, self.armpit + 0.05, y)
        return [np.abs(p[:, 0]).max() * (1 - top) + (self.tip[0] + 0.01) * top, p[:, 2].max(), p[:, 2].min()]

    def ring(self, y, turn, off):
        """A place on an oval round the torso; turn 0 is the front, a quarter turn the left side."""
        wide, front, back = (np.interp(y, self.levels, self.halves[:, k]) for k in range(3))
        deep = np.where(np.cos(turn) > 0, front, back)
        side = 0.35 * front + 0.65 * back + 0.015
        return np.stack([np.sin(turn) * (wide + off), y, side + np.abs(np.cos(turn)) * (deep - side + np.where(np.cos(turn) > 0, off, -off))], 1)

    def arm_place(self, along, turn, radius, side):
        """A place round the arm at rest: turn 0 is its upper outside, positive to the front."""
        f = self.f
        shoulder, elbow, hand = f.joint("upperarm_l"), f.joint("lowerarm_l"), f.joint("hand_l")
        upper, fore = elbow - shoulder, hand - elbow
        a, b = np.linalg.norm(upper), np.linalg.norm(fore)
        t = smooth(a - 0.04, a + 0.04, along)[:, None]
        at = (shoulder + unit(upper) * along[:, None]) * (1 - t) + (elbow + unit(fore) * (along - a)[:, None]) * t
        axis = unit(unit(upper) * (1 - t) + unit(fore) * t)
        front = unit(np.array([0, 0, 1.0]) - axis * axis[:, 2:3])
        up = np.cross(front, axis)
        up *= np.sign(up[:, 1:2])
        p = at + radius[:, None] * (np.cos(turn)[:, None] * up + np.sin(turn)[:, None] * front)
        return p * [side, 1, 1]

    @property
    def arm_length(self):
        f = self.f
        return np.linalg.norm(f.joint("lowerarm_l") - f.joint("upperarm_l")) + np.linalg.norm(f.joint("hand_l") - f.joint("lowerarm_l"))

    def over(self, low, high, back=False):
        """How much longer the way over chest and belly (or the seat) is than the height it covers."""
        p = self.f.rest[self.f.is_cloth & (self.f.along < 0) & (np.abs(self.f.home[:, 0]) < 0.09)]
        low = max(low, self.crotch + 0.03)
        ys = np.linspace(low, high, 24)
        z = np.array([(p[np.abs(p[:, 1] - y) < 0.02][:, 2].min() if back else p[np.abs(p[:, 1] - y) < 0.02][:, 2].max()) for y in ys])
        z = -z if back else z
        # cloth spans the hollows
        for i in range(len(ys)):
            for j in range(i + 2, len(ys)):
                line = np.interp(ys[i:j + 1], [ys[i], ys[j]], [z[i], z[j]])
                z[i:j + 1] = np.maximum(z[i:j + 1], line)
        return np.hypot(np.diff(ys), np.diff(z)).sum() - (high - low)


def mirrored(line):
    return line[::-1] * [-1, 1]


# which line round the neck a neckband lies on (Form.neck_line): metres outside the middle of the neck
NECK = {"shirt": 0.076, "robe": 0.079, "belted": 0.079, "jumper": 0.074, "coat": 0.085}


def upper(t: Tape, ease, hem, hem_wide, neck=NECK["shirt"], drop=0.0, arm_deep=0.035, off=0.02):
    """Front and back of a shirt-like garment, whole, with the outline anticlockwise from the left end of the hem (wearer's right)."""
    quarter = (t.chest + ease) / 4
    line, round_neck = t.f.neck_line(neck)
    nx, tip = line[:, 0].max(), t.tip + np.array([drop, -0.35 * drop, 0])
    under = t.armpit - arm_deep
    low = min(quarter * 0.93, tip[0] - 0.012)
    pieces = []
    sides = (("front", line[len(line) // 2, 1], 0.012, t.over(hem, t.neck_front)), ("back", line[0, 1], 0.016, 0.55 * t.over(hem, t.neck_back, True)))
    beside = line[line[:, 0] > 0.9 * nx][:, 1].mean()

    def opening(neck_y, ny, more):
        """Half a neck opening, let out sideways and downwards by `more`."""
        wide, deep = nx * (1 + 0.4 * more), (ny - neck_y) * (1 + more)
        return curve((wide, ny), (wide * 0.93, ny - 0.60 * deep), (wide * 0.52, ny - 0.94 * deep), (0, ny - deep))
    # as long as the neck is round: it can neither stand open nor choke
    low_, high_ = -0.5, 3.0
    for _ in range(30):
        let = (low_ + high_) / 2
        long = sum(2 * length(opening(neck_y, beside + raise_, let)) for _, neck_y, raise_, _ in sides)
        low_, high_ = (let, high_) if long < round_neck else (low_, let)
    for name, neck_y, raise_, more in sides:
        ny, sy = beside + raise_, tip[1] + raise_ + 0.004
        side = curve((hem_wide / 4, hem), (quarter, under), bend=0.0 if hem_wide > t.chest + ease else -0.01)
        inset = 0.016 if name == "front" else 0.006
        arm = curve((quarter, under), (quarter - 0.028, under + 0.022), (low - inset, under + 0.45 * (sy - under)), (tip[0], sy))
        shoulder = curve((tip[0], sy), (nx * (1 + 0.4 * let), ny))
        half = opening(neck_y, ny, let)
        neck = np.concatenate([half, mirrored(half)[1:]])
        foot = curve((-hem_wide / 4, hem), (0, hem - more), (hem_wide / 4, hem))
        edges = {"hem": foot, "side_l": side, "arm_l": arm, "shoulder_l": shoulder, "neck": neck, "shoulder_r": mirrored(shoulder), "arm_r": mirrored(arm), "side_r": mirrored(side)}
        back = name == "back"
        wide = max(quarter, 0.01)

        def place(p, back=back, more=more, raise_=raise_):
            y = p[:, 1] + 0.0
            half_w = np.where(y < under, np.interp(y, [hem, under], [hem_wide / 4, wide]), wide)
            u = np.clip(p[:, 0] / half_w, -1.02, 1.02)
            turn = u * np.pi / 2
            y3 = np.minimum(y, y - raise_ * smooth(under, t.tip[1], y)) + 0.012
            y3 = np.where(y < hem, hem + (y - hem) * 0.3, y3)
            at = t.ring(y3, np.pi - turn if back else turn, off + 0.10 * np.maximum(0, hem_wide - t.hip - 0.1) * smooth(t.f.level(0.1), hem, y))
            # over the shoulders both pieces lean towards each other
            top = smooth(under + 0.03, t.tip[1] + 0.01, y)[:, None]
            seam = np.stack([p[:, 0], y3, np.full(len(p), 0.012 + (-0.022 if back else 0.022))], 1)
            # beside the neck the front comes down in front of it
            neck = smooth(0.13, 0.07, np.abs(p[:, 0]))[:, None] * smooth(t.neck_side + 0.02, t.neck_front - 0.02, y)[:, None]
            seam[:, 2:] = seam[:, 2:] * (1 - neck) + (t.neck_z[0] - 0.03 if back else t.neck_z[1] + 0.03) * neck
            return at * (1 - top) + seam * top
        pieces.append(Piece(name, edges, place))
    seams = [("front", "side_l", "back", "side_l"), ("front", "side_r", "back", "side_r"), ("front", "shoulder_l", "back", "shoulder_l"), ("front", "shoulder_r", "back", "shoulder_r")]
    return pieces, seams


def mirror(piece, name):
    """The same piece for the other side."""
    place = piece.place
    swap = {"_l": "_r", "_r": "_l"}
    edges = {(e[:-2] + swap[e[-2:]] if e[-2:] in swap else e): line[::-1] * [-1, 1] for e, line in reversed(piece.edges.items())}
    return Piece(name, edges, lambda q: place(q * [-1, 1]) * [-1, 1, 1], piece.stiff)


def split_front(front: Piece):
    """An open front: the left half of a whole front piece, and the same for the right."""
    foot, neck = front.edges["hem"], front.edges["neck"]
    foot, neck = foot[len(foot) // 2:], neck[:len(neck) // 2 + 1]
    edges = {"hem": foot, "side_l": front.edges["side_l"], "arm_l": front.edges["arm_l"], "shoulder_l": front.edges["shoulder_l"], "neck": neck, "centre": curve(neck[-1], foot[0])}
    # the two edges start well apart, or they catch on each other
    left = Piece("front_l", edges, lambda q: front.place(q * [0.86, 1] + [0.045, 0]))
    return [left, mirror(left, "front_r")]


def flip(pieces):
    """A back piece is seen from behind: its outline runs the other way round when the garment is worn, so it is drawn mirrored."""
    for p in pieces:
        if p.name.startswith("back"):
            place = p.place
            p.edges = {e: line[::-1] * [-1, 1] for e, line in reversed(p.edges.items())}
            p.place = lambda q, place=place: place(q * [-1, 1])
    return pieces


def sleeve(t: Tape, side, arm_front, arm_back, bicep, wrist, end, off=0.012, name="sleeve"):
    """One sleeve with a cap as long as the armhole it is sewn into. `end` is metres along the arm where the cloth ends."""
    want = (length(arm_front) + length(arm_back)) * 1.015

    def cap(high):
        half = curve((bicep / 2, 0), (bicep * 0.40, high * 0.16), (bicep * 0.20, high * 0.80), (0, high))
        return half
    low, high = 0.02, 0.30
    for _ in range(30):
        mid = (low + high) / 2
        low, high = (mid, high) if 2 * length(cap(mid)) < want else (low, mid)
    high = low
    bottom = high - end
    half = cap(high)
    seam = curve((wrist / 2, bottom), (bicep / 2, 0), bend=-0.012)
    edges = {"end": curve((-wrist / 2, bottom), (wrist / 2, bottom)), "seam_f": seam, "cap_f": half, "cap_b": mirrored(half), "seam_b": mirrored(seam)}
    # seen from outside, the front of the left arm is on the left; the right sleeve is the same piece turned over
    if side > 0:
        edges = {e: line[::-1] * [-1, 1] for e, line in reversed(edges.items())}

    def place(p):
        x = p[:, 0] * -side
        wide = np.where(p[:, 1] > 0, bicep, np.interp(p[:, 1], [bottom, 0], [wrist, bicep]))
        return t.arm_place(high - p[:, 1], x / wide * 2 * np.pi, wide / (2 * np.pi) + off, side)
    n = f"{name}_{'l' if side > 0 else 'r'}"
    return Piece(n, edges, place), high


def strip(name, long, high, place, stiff):
    """A band: cuff, collar, waistband. Its lower and upper edges run the same way round the body."""
    return Piece(name, {"low": curve((0, 0), (long, 0)), "end_b": curve((long, 0), (long, high)), "top": curve((long, high), (0, high)), "end_a": curve((0, high), (0, 0))}, place, stiff)


def cuffs(t: Tape, sleeve_end, high, round_, radius, stiff=1.0):
    out = []
    for side, s in ((1, "l"), (-1, "r")):
        def place(p, side=side):
            turn = (p[:, 0] / round_ - 0.5) * 2 * np.pi * -side
            return t.arm_place(sleeve_end + high - p[:, 1], turn, np.full(len(p), radius), side)
        out.append(strip(f"cuff_{s}", round_, high, place, stiff))
    return out


def sleeves(t, pieces, seams, bicep, wrist, end):
    """Both sleeves, sewn into the armholes of whichever pieces have them."""
    holes = {}
    for p in pieces:
        for e in p.edges:
            if e.startswith("arm_"):
                holes[(e[-1], "b" if p.name.startswith("back") else "f")] = (p.name, e, p.edges[e])
    for side, s in ((1, "l"), (-1, "r")):
        f, b = holes[(s, "f")], holes[(s, "b")]
        arm, _ = sleeve(t, side, f[2], b[2], bicep, wrist, end)
        pieces.append(arm)
        seams += [(arm.name, "seam_f", arm.name, "seam_b"), (arm.name, "cap_f", *f[:2]), (arm.name, "cap_b", *b[:2])]


def shirt(f: Form):
    t = Tape(f)
    hem, ease = f.level(0.0) - 0.17, 0.13
    pieces, seams = upper(t, ease, hem, max(t.hip + 0.10, t.chest + ease) + 0.02)
    flip(pieces)
    round_, high = f.arm_round(0.43) + 0.040, 0.058
    sleeves(t, pieces, seams, f.arm_round(0.08) + 0.115, round_ * 1.42, t.arm_length - high + 0.050)
    pieces += cuffs(t, t.arm_length - high + 0.004, high, round_, round_ / (2 * np.pi) + 0.004)
    for s in "lr":
        seams += [(f"cuff_{s}", "end_a", f"cuff_{s}", "end_b"), (f"cuff_{s}", "top", f"sleeve_{s}", "end")]
    return Garment(pieces, seams)


def robe(f: Form):
    """Falls from the shoulders to the ankle, with wide straight sleeves."""
    t = Tape(f)
    ease = 0.15
    pieces, seams = upper(t, ease, f.level(-0.70), max(t.hip, t.chest) + 0.80, neck=NECK["robe"])
    flip(pieces)
    sleeves(t, pieces, seams, f.arm_round(0.08) + 0.14, f.arm_round(0.43) + 0.20, t.arm_length + 0.050)
    return Garment(pieces, seams)


def jumper(f: Form):
    """Thick knitting that blouses over a ribbed band at hip and wrists."""
    t = Tape(f)
    ease, high = 0.17, 0.055
    hem = f.level(0.02)
    wide = max(t.hip + 0.13, t.chest + ease)
    pieces, seams = upper(t, ease, hem, wide, neck=NECK["jumper"], drop=0.025, arm_deep=0.05, off=0.024)
    flip(pieces)
    round_ = f.arm_round(0.43) + 0.022
    sleeves(t, pieces, seams, f.arm_round(0.08) + 0.15, round_ * 1.5, t.arm_length - high + 0.055)
    pieces += cuffs(t, t.arm_length - high + 0.004, high, round_, round_ / (2 * np.pi) + 0.004)
    for s in "lr":
        seams += [(f"cuff_{s}", "end_a", f"cuff_{s}", "end_b"), (f"cuff_{s}", "top", f"sleeve_{s}", "end")]
    pieces.append(ring_band(t, "rib", t.hip + 0.015, high, hem - high, 0.012, ["front", "back"], top=True, stiff=0.3))
    seams += [("rib", "front", "front", "hem"), ("rib", "back", "back", "hem"), ("rib", "end_a", "rib", "end_b")]
    return Garment(pieces, seams)


def coat(f: Form):
    """Heavy, open in front, to the calf."""
    t = Tape(f)
    ease = 0.26
    pieces, seams = upper(t, ease, f.level(-0.52), max(t.hip, t.chest) + 0.62, neck=NECK["coat"], drop=0.022, arm_deep=0.05, off=0.034)
    front, back = pieces
    pieces = split_front(front) + [back]
    seams = [(f"front_{s}", f"{e}_{s}", "back", f"{e}_{s}") for s in "lr" for e in ("side", "shoulder")]
    flip(pieces)
    sleeves(t, pieces, seams, f.arm_round(0.08) + 0.19, f.arm_round(0.43) + 0.125, t.arm_length + 0.045)
    return Garment(pieces, seams)


def fan(inner, wide, angle, count=41):
    """Part of a ring cut flat, its middle pointing down. `wide` gives the width at every share (-1 to 1) of the angle."""
    turn = np.linspace(-angle / 2, angle / 2, count)
    ray = np.stack([np.sin(turn), -np.cos(turn)], 1)
    outer = ray * (inner + np.array([wide(s) for s in np.linspace(-1, 1, count)]))[:, None]
    return {"hem": curve(*outer), "front_l": curve(outer[-1], ray[-1] * inner), "neck": curve(*(ray * inner)[::-1]), "front_r": curve(ray[0] * inner, outer[0])}


def cloak(f: Form):
    """Most of a circle hung from the neck, with a hood that lies on the back."""
    t = Tape(f)
    neck, angle, hood_angle = 0.47, 3.3, 4.3
    y0, z0 = t.neck_side + 0.010, 0.5 * sum(t.neck_z)
    long = y0 - f.level(-0.56) + 0.03

    def spread(p, inner, angle):
        far = np.linalg.norm(p, axis=1) - inner
        return far, np.pi - np.arctan2(p[:, 0], -p[:, 1]) / (angle / 2) * np.pi * 0.88

    def shape(p):
        far, turn = spread(p, neck / angle, angle)
        r = 0.076 + far * angle / (2 * np.pi)
        down = far * np.sqrt(1 - (angle / (2 * np.pi)) ** 2)
        back = np.clip(-np.cos(turn), 0, 1)
        y = y0 - down + (0.012 - 0.0) * back - 0.030 * np.clip(np.cos(turn), 0, 1)
        return np.stack([np.sin(turn) * (r * 1.12 + 0.01), y, z0 + np.cos(turn) * (r * 0.95 + 0.012)], 1)

    def lying(p):
        far, turn = spread(p, neck / hood_angle, hood_angle)
        up = np.minimum(far, 0.055)
        over = np.maximum(far - 0.055, 0)
        r = 0.080 + up * 0.35 + smooth(0, 0.03, over) * 0.022 + over * 0.70
        y = y0 + 0.004 + up * 0.93 - over * 0.62 - 0.030 * np.clip(np.cos(turn), 0, 1)
        return np.stack([np.sin(turn) * r * 1.10, y, z0 + np.cos(turn) * r], 1)

    cape = Piece("cape", fan(neck / angle, lambda s: long, angle), shape)
    hood = Piece("hood", fan(neck / hood_angle, lambda s: 0.15 + 0.23 * np.cos(s * np.pi / 2) ** 1.5, hood_angle, 21), lying)
    return Garment([cape, hood], [("hood", "neck", "cape", "neck", "along")])


# --- from the waist down --------------------------------------------------------------------------------------------------


def ring_band(t: Tape, name, round_, high, low, off, parts, top=False, stiff=1.0):
    """A closed band round the body, its ends at the right side seam or the middle of the back. `parts` names the pieces of its sewn edge as they
    follow each other: from the back over the right side, the front and the left side, or, for two, front then back from the right side."""
    n = len(parts)
    cut = np.linspace(0, round_, n + 1)
    first = -np.pi if n == 4 else -np.pi / 2
    edge = {p: curve((a, high if top else 0), (b, high if top else 0)) for p, a, b in zip(parts, cut, cut[1:])}
    if top:
        edge = {p: line[::-1] for p, line in reversed(edge.items())}
        edges = {"low": curve((0, 0), (round_, 0)), "end_b": curve((round_, 0), (round_, high)), **edge, "end_a": curve((0, high), (0, 0))}
    else:
        edges = {**edge, "end_b": curve((round_, 0), (round_, high)), "top": curve((round_, high), (0, high)), "end_a": curve((0, high), (0, 0))}
    return Piece(name, edges, lambda p: t.ring(low + p[:, 1], first + p[:, 0] / round_ * 2 * np.pi, off), stiff)


WAISTBAND = 0.038


def trousers(f: Form):
    t = Tape(f)
    top, crotch, knee, hem = f.level(0.118) - WAISTBAND, t.crotch - 0.012, f.level(-0.369), f.level(-0.745) - 0.012
    band = f.round(0.118) + 0.006
    hip = t.hip + 0.075
    thigh, knees, calf = f.leg_round(-0.06), f.leg_round(-0.37), f.leg_round(-0.5)
    halves = {"front": hip / 4 - 0.008, "back": hip / 4 + 0.008}
    want = thigh * 1.09 + 0.02
    more = max(0.10 * hip, want - hip / 2)
    points = {"front": more * 0.34, "back": more * 0.66}
    pieces = []
    for name in ("front", "back"):
        w, ext, back = halves[name], points[name], name == "back"
        mid = (w - ext) / 2
        k = (max(knees + 0.10, 0.44) + (0.012 if back else -0.012)) / 2
        h = (max(calf + 0.045, 0.40) + (0.012 if back else -0.012)) / 2
        up = band / 4 + 0.012
        hip_y = f.level(0.0)
        rise = 0.022 if back else -0.004
        lean = 0.018 if back else 0.0
        side = curve((mid + h / 2, hem), (mid + k / 2, knee), (w, hip_y - 0.03), (max(up + lean, w - 0.035), top))
        waist = curve(tuple(side[-1]), (lean, top + rise))
        centre = curve((lean, top + rise), (0.0, crotch + 0.085), (-0.22 * ext, crotch + 0.022), (-ext, crotch))
        inner = curve((-ext, crotch), (mid - k / 2, knee), (mid - h / 2, hem))
        edges = {"hem": curve((mid - h / 2, hem), (mid + h / 2, hem)), "side": side, "waist": waist, "centre": centre, "inner": inner}

        def place(p, w=w, ext=ext, mid=mid, k=k, h=h, back=back):
            x, y = p[:, 0], p[:, 1]
            hips = t.ring(y, (np.pi - x / w * np.pi / 2) if back else x / w * np.pi / 2, 0.016)
            wide = np.interp(y, [hem, knee, crotch], [h, k, w + ext])
            joints = np.array([f.joint(j) for j in ("foot_l", "calf_l", "thigh_l")])
            c = np.stack([np.interp(y, joints[:, 1], joints[:, i]) for i in (0, 2)], 1)
            turn = np.clip((x - mid) / wide, -0.5, 0.5) * np.pi
            r = wide / np.pi + 0.006
            leg = np.stack([c[:, 0] + r * np.sin(turn), y, c[:, 1] + r * np.cos(turn) * (-1 if back else 1)], 1)
            s = smooth(crotch - 0.03, crotch + 0.09, y)[:, None]
            return leg * (1 - s) + hips * s
        left = Piece(f"{name}_l", edges, place)
        pieces += [left, mirror(left, f"{name}_r")]
    seams = [(f"front_{s}", e, f"back_{s}", e) for s in "lr" for e in ("side", "inner")] + [(f"{n}_l", "centre", f"{n}_r", "centre") for n in ("front", "back")]
    flip(pieces)
    pieces.append(ring_band(t, "waistband", band, WAISTBAND, top, 0.004, ["back_r", "front_r", "front_l", "back_l"]))
    seams += [("waistband", p, p, "waist") for p in ("back_r", "front_r", "front_l", "back_l")] + [("waistband", "end_a", "waistband", "end_b")]
    return Garment(pieces, seams)


def skirt(f: Form):
    """Two wide lengths gathered into a band."""
    t = Tape(f)
    top, hem = f.level(0.118) - WAISTBAND, f.level(-0.70)
    band = f.round(0.118) + 0.006
    high, low = band * 0.72, (t.hip + 0.85) / 2
    pieces = []
    for name in ("front", "back"):
        side = curve((low / 2, hem), (high / 2, top))
        edges = {"hem": curve((-low / 2, hem), (low / 2, hem)), "side_l": side, "waist": curve((high / 2, top), (0, top - 0.004), (-high / 2, top)), "side_r": mirrored(side)}

        def place(p, back=name == "back"):
            y = np.maximum(p[:, 1], hem)
            half = np.interp(y, [hem, top], [low / 2, high / 2])
            turn = p[:, 0] / half * np.pi / 2
            return t.ring(y, np.pi - turn if back else turn, 0.012 + 0.14 * smooth(top, hem, y))
        pieces.append(Piece(name, edges, place))
    seams = [("front", "side_l", "back", "side_l"), ("front", "side_r", "back", "side_r")]
    flip(pieces)
    pieces.append(ring_band(t, "waistband", band, WAISTBAND, top, 0.004, ["front", "back"]))
    seams += [("waistband", "front", "front", "waist"), ("waistband", "back", "back", "waist"), ("waistband", "end_a", "waistband", "end_b")]
    return Garment(pieces, seams)


ALL = {"shirt": shirt, "robe": robe, "jumper": jumper, "belted": robe, "coat": coat, "cloak": cloak, "trousers": trousers, "skirt": skirt}
