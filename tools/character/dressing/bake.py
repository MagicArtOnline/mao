"""Turns the draped garments into what the game reads: clothes.bin in game/body/data and one picture per garment (textures/cloth_NAME.webp).

  MAO_DRESSING=DIR blender -b --factory-startup -t 3 -P tools/character/dressing/bake.py [-- shirt trousers]

The coarse points of the cut become the game mesh. For every dress form a garment stores where each of its points lies, as the distance from a
soft average of the body's surface near it, taken back from the stance into the rest pose. The fine points, which the game does not draw, are
kept as a picture: how far the fine surface leans from the coarse one (red, green) and how much light reaches it (blue)."""
from __future__ import annotations

import struct
import sys
import time
from pathlib import Path

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).parent))
import relief  # noqa: E402
import sew  # noqa: E402
from form import WORK, Form, smooth, unit  # noqa: E402

DATA = Path(__file__).resolve().parents[3] / "game" / "body" / "data"
# Footwear is modelled, not draped: it has no finer surface, only its drawn relief
FORMS, HOLDS, PICTURE, MARGIN, RAYS = 6, 8, 1024, 0.010, 40
ORDER = ["shirt", "robe", "belted", "jumper", "trousers", "skirt", "coat", "cloak", "boots", "shoes"]
# below the hips these hang round both legs together
TUBES = {"shirt": 1, "robe": 1, "belted": 1, "skirt": 1, "coat": 1.05, "cloak": 1}
# rounds of evening out before the fine surface is drawn
STIFF = {"coat": 3, "cloak": 1, "jumper": 2, "trousers": 1, "skirt": 4, "robe": 2, "belted": 2}
# rounds of evening out the bones that move it; close cloth follows the skin more exactly
EVEN = {"trousers": 0}
# what the game must tell apart in one garment
TAGS = {"sole": 1, "cord": 2, "cuff": 3, "rib": 3, "waistband": 3, "front_l": 4, "front_r": 5, "hood": 6}


def spread(values, side, count, rounds):
    """Evens values out along the sides of a mesh."""
    load = np.maximum(np.bincount(side.ravel(), minlength=count), 1)[:, None]
    for _ in range(rounds):
        total = np.zeros_like(values)
        np.add.at(total, side[:, 0], values[side[:, 1]])
        np.add.at(total, side[:, 1], values[side[:, 0]])
        values = 0.5 * values + 0.5 * total / load
    return values


class Garment:
    def __init__(self, kind, forms):
        self.kind, self.forms = kind, forms
        self.made = [dict(np.load(WORK / "draped" / f"{kind}-{f.number}.npz")) for f in forms]
        d = self.made[0]
        self.count = int(d["coarse_count"])
        self.names, self.piece = [str(n) for n in d["names"]], d["piece"]
        self.coarse, self.fine, self.sewn = d["coarse"], d["fine"], d["sewn"]
        self.share_of_stance = 0.0 if "resting" in d else 1.0
        self.about = {k[6:]: v for k, v in d.items() if k.startswith("about:")}
        self.edges = {k[5:]: v for k, v in d.items() if k.startswith("edge:")}
        n = self.count
        head = sew.joined(len(d["at"]), self.sewn)
        self.head = head
        _, first, back = np.unique(head[:n], return_index=True, return_inverse=True)
        self.whole, self.first = back, first
        self.side = np.unique(np.sort(back[sew.sides(self.coarse)], 1), axis=0)
        self._lay_out(d["flat"])
        self._distances(d["flat"])
        self._hold()
        self._rest()

    def _lay_out(self, flat):
        """All pieces beside each other on one square; the grain stays upright, so the same numbers serve weave and picture."""
        boxes = [(flat[self.piece == k].min(0), flat[self.piece == k].max(0)) for k in range(len(self.names))]
        sizes = [hi - lo + 2 * MARGIN for lo, hi in boxes]
        order = sorted(range(len(sizes)), key=lambda k: -sizes[k][1])
        best = None
        for wide in np.arange(max(s[0] for s in sizes), sum(s[0] for s in sizes) + 0.01, 0.02):
            x = y = row = 0.0
            at = {}
            for k in order:
                if x + sizes[k][0] > wide + 1e-9:
                    x, y, row = 0.0, y + row, 0.0
                at[k] = (x, y)
                x, row = x + sizes[k][0], max(row, sizes[k][1])
            size = max(wide, y + row)
            if best is None or size < best[0]:
                best = (size, at)
        self.size = best[0]
        self.uv = flat.copy()
        for k, (lo, _) in enumerate(boxes):
            self.uv[self.piece == k] += np.array(best[1][k]) + MARGIN - lo
        self.moved = [np.array(best[1][k]) + MARGIN - lo for k, (lo, _) in enumerate(boxes)]
        self.boxes = boxes

    def _distances(self, flat):
        """Metres to the nearest seam and to the nearest open edge, along the piece."""
        n = len(flat)
        sewn = np.zeros(n, bool)
        sewn[self.sewn.ravel()] = True
        self.seam, self.edge = np.ones(n), np.ones(n)
        for name, line in self.edges.items():
            k = self.names.index(name.split(":")[0])
            own = np.nonzero(self.piece == k)[0]
            a, b = flat[line[:-1]], flat[line[1:]]
            way = b - a
            to = flat[own][:, None] - a[None]
            t = np.clip((to * way).sum(-1) / np.maximum((way * way).sum(-1), 1e-12), 0, 1)
            far = np.linalg.norm(to - t[..., None] * way, axis=-1).min(1)
            into = self.seam if sewn[line].all() else self.edge
            into[own] = np.minimum(into[own], far)

    def _could(self, f, own):
        """Which places of the body each piece may take hold of: sleeves only their arm, footwear only its foot, the rest anything but arms."""
        out = {}
        for k, n in enumerate(self.names):
            side = 1 if n.endswith("_l") else -1
            if n.startswith(("sleeve", "cuff")):
                out[k] = own[(f.along[own] > -0.015) & (f.home[own, 0] * side > 0)]
            elif self.share_of_stance == 0:
                out[k] = own[(f.along[own] < 0) & (f.home[own, 0] * side > 0) & (f.home[own, 1] < -0.3)]
            elif self.kind == "trousers":
                out[k] = own[(f.along[own] < 0.015) & (f.home[own, 0] * side > -0.01)]
            else:
                out[k] = own[f.along[own] < 0.015]
        return out

    def _tube(self, f, at, full):
        """Cloth that hangs round both legs moves with the middle of them, and further down a little with the calves."""
        bone = [f.bones.index(n) for n in ("pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r")]
        start = f.level(0.03)
        down = np.maximum(start - at[:, 1], 0)
        # quickly, as the thigh right under the cloth does: a leg put forward would come through the front
        half = 0.10 + 0.14 * smooth(0.05, 0.45, down)
        left = smooth(-half, half, at[:, 0])
        leg = 0.92 * TUBES[self.kind] * smooth(-0.02, 0.10, down)
        low = 0.70 * smooth(0.36, 0.66, down)
        tube = np.zeros_like(full)
        for b, w in zip(bone, ((1 - leg) * (1 - low), leg * left * (1 - low), leg * (1 - left) * (1 - low), low * left, low * (1 - left))):
            tube[:, b] = w
        t = smooth(0, 0.05, down)[:, None] * np.isin(self.piece[:len(at)], [k for k, n in enumerate(self.names) if not n.startswith(("sleeve", "cuff"))])[:, None]
        return full * (1 - t) + tube * t

    def _hold(self):
        """For each coarse point the places of the body's cloth surface it goes with, and the bones that move it."""
        f, n = self.forms[0], self.count
        body = f.body(self.share_of_stance)
        at = self.made[0]["at"][:n]
        own = np.nonzero(f.is_cloth)[0]
        self.hold, self.share = np.zeros((n, HOLDS), int), np.zeros((n, HOLDS))
        for k, could in self._could(f, own).items():
            mine = np.nonzero(self.piece[:n] == k)[0]
            for part in np.array_split(mine, max(1, len(mine) // 400)):
                far = ((at[part][:, None] - body[could][None]) ** 2).sum(-1)
                nearest = could[far.argmin(1)]
                far = ((body[nearest][:, None] - body[could][None]) ** 2).sum(-1)
                pick = np.argsort(far, 1)[:, :HOLDS]
                self.hold[part] = could[pick]
                self.share[part] = np.exp(-np.take_along_axis(far, pick, 1) / (2 * 0.018 ** 2))
        self.share /= self.share.sum(1, keepdims=True)
        # points sewn together must go together
        for k in range(len(self.first)):
            same = np.nonzero(self.whole == k)[0]
            self.hold[same], self.share[same] = self.hold[same[0]], self.share[same[0]]
        full = np.zeros((n, len(f.bones)))
        # close cloth bends exactly where the skin under it does
        near = self.share ** (6 if self.kind == "trousers" else 1)
        near /= near.sum(1, keepdims=True)
        for k in range(HOLDS):
            for b in range(4):
                np.add.at(full, (np.arange(n), f.bone[self.hold[:, k], b]), near[:, k] * f.weight[self.hold[:, k], b])
        if self.kind == "cloak":
            # it lies over hanging arms and stays when they move (Pose lets them swing little)
            arm = [b for b, n in enumerate(f.bones) if n[-2:] in ("_l", "_r") and not n.startswith(("clavicle", "thigh", "calf", "foot", "ball"))]
            full[:, f.bones.index("spine_03")] += full[:, arm].sum(1)
            full[:, arm] = 0
        full = spread(full[self.first], self.side, len(self.first), EVEN.get(self.kind, 6))[self.whole]
        if self.kind in TUBES:
            full = self._tube(f, at, full)
        self.bone = np.argsort(-full, 1)[:, :4]
        self.weight = np.take_along_axis(full, self.bone, 1)
        self.weight = np.round(self.weight / self.weight.sum(1, keepdims=True) * 255)
        self.weight[:, 0] += 255 - self.weight.sum(1)
        self.home = self._level(f, at, (f.home[self.hold] * self.share[..., None]).sum(1))

    def _level(self, f, at, home):
        """A garment is shortened along its place on the average body, so that place must run evenly: by the height the cloth hangs at,
        and on sleeves by the length along the pattern."""
        flat, home = self.made[0]["flat"][:self.count], home.copy()
        steps = np.linspace(-0.755, 0.40, 60)
        height = np.interp(at[:, 1], np.maximum.accumulate([f.level(h) for h in steps]), steps)
        steady = smooth(0.40, 0.28, home[:, 1]) * smooth(-0.76, -0.70, np.maximum(height, home[:, 1]))
        for k, n in enumerate(self.names):
            own = np.nonzero(self.piece[:self.count] == k)[0]
            if n.startswith(("sleeve", "cuff")):
                even = np.polyval(np.polyfit(flat[own, 1], f.arm_line(home[own])[1], 3), flat[own, 1])
                # at the elbow the direction changes on the way
                for _ in range(8):
                    axis, along = f.arm_line(home[own])
                    home[own] += axis * 0.7 * (even - along)[:, None]
            elif self.kind != "cloak" or n == "cape":
                home[own, 1] += (height[own] - home[own, 1]) * steady[own]
        return home

    def _rest(self):
        n = self.count
        self.off = []
        for f, d in zip(self.forms, self.made):
            rest = f.unskinned(d["at"][:n], self.bone, self.weight / 255, self.share_of_stance)
            self.off.append(rest - (f.rest[self.hold] * self.share[..., None]).sum(1))

    # --- the picture ---------------------------------------------------------------------------------------------------

    def picture(self, number=0):
        """The fine surface as seen from the coarse one, on one of the forms."""
        d, f, n = self.made[number], self.forms[number], self.count
        subdivided = len(self.fine) > len(self.coarse)
        at = d["at"]
        if self.kind in STIFF:
            # thick cloth has no small ripples; those of the simulation come from its points
            side = np.unique(np.sort(self.head[sew.sides(self.fine)], 1), axis=0)
            _, one = np.unique(self.head, return_index=True)
            at = spread(at[one], side, len(one), STIFF[self.kind])[self.head]
        thick = normals_joined(at, self.fine, self.head)
        coarse = normals_joined(at[:n], self.coarse, self.head[:n])
        light = self._light(at, thick, f)
        m = len(self.coarse)
        parent = self.coarse[np.arange(len(self.fine)) % m]
        # the coarse normal at a fine point lies between those at the ends of its side
        ends = np.zeros((len(at), 3))
        ends[:n] = coarse
        for a, b, c in ((0, 0, 1), (1, 1, 2), (2, 2, 0)) if subdivided else ():
            ends[self.fine[3 * m:, a]] = (coarse[self.coarse[:, b]] + coarse[self.coarse[:, c]]) / 2
        p, uv = at[parent], self.uv[parent]
        e1, e2, d1, d2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0], uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
        det = (d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0])[:, None]
        along, up = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) / det, (e2 * d1[:, :1] - e1 * d2[:, :1]) / det
        values = np.zeros((len(self.fine), 3, 4))
        for k in range(3):
            i = self.fine[:, k]
            nc = unit(ends[i])
            t = unit(along - nc * (along * nc).sum(1, keepdims=True))
            b = unit(up - nc * (up * nc).sum(1, keepdims=True) - t * (up * t).sum(1, keepdims=True))
            z = np.maximum((thick[i] * nc).sum(1), 0.25)
            values[:, k, 0], values[:, k, 1] = (thick[i] * t).sum(1) / z, (thick[i] * b).sum(1) / z
            values[:, k, 2], values[:, k, 3] = light[i], np.minimum(self.seam[i], self.edge[i])
        size = PICTURE
        image, seen = np.zeros((size, size, 4)), np.zeros((size, size), bool)
        corner = self.uv[self.fine] / self.size * size - 0.5
        for c, v in zip(corner, values):
            lo, hi = np.floor(c.min(0)).astype(int), np.ceil(c.max(0)).astype(int) + 1
            x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
            (ax, ay), (bx, by), (cx, cy) = c
            area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            u, w = ((x - ax) * (cy - ay) - (y - ay) * (cx - ax)) / area, ((bx - ax) * (y - ay) - (by - ay) * (x - ax)) / area
            ok = (u > -0.02) & (w > -0.02) & (u + w < 1.02)
            image[y[ok], x[ok]] = v[0] + u[ok][:, None] * (v[1] - v[0]) + w[ok][:, None] * (v[2] - v[0])
            seen[y[ok], x[ok]] = True
        # the needle draws the cloth together: small puckers along every seam and hem
        metre = self.size / size
        rng = np.random.default_rng(7)
        noise = sum(a * blur(rng.standard_normal((size, size)), s / metre) for a, s in ((1, 0.0022), (1.3, 0.0045)))
        height = np.where(seen, 0.00042 * noise * np.exp(-image[..., 3] / 0.009), 0)
        drawn, lost = self._relief(size, metre)
        gy, gx = np.gradient(height + np.where(seen, drawn, 0), metre)
        image[..., 2] *= 1 - np.clip(lost, 0, 0.85)
        image[..., 0] -= gx
        image[..., 1] -= gy
        for _ in range(8):
            image, seen = grow(image, seen)
        lean = image[..., :2] / np.sqrt(1 + (image[..., :2] ** 2).sum(-1, keepdims=True))
        out = np.ones((size, size, 4), np.float32)
        out[..., :2] = np.where(seen[..., None], lean * 0.5 + 0.5, 0.5)
        out[..., 2] = np.where(seen, image[..., 2], 1)
        path = DATA / "textures" / f"cloth_{self.kind}.webp"
        save(out, path)
        return path

    def _relief(self, size, metre):
        height, lost = np.zeros((size, size)), np.zeros((size, size))
        draw = relief.ALL.get(self.kind)
        relief.grid = metre
        for k, (lo, hi) in enumerate(self.boxes if draw else []):
            x0, y0 = np.maximum((lo + self.moved[k] - 0.006) / metre, 0).astype(int)
            x1, y1 = ((hi + self.moved[k] + 0.006) / metre).astype(int) + 1
            u, v = np.meshgrid((np.arange(x0, min(x1, size)) + 0.5) * metre - self.moved[k][0], (np.arange(y0, min(y1, size)) + 0.5) * metre - self.moved[k][1])
            neck = self.edges.get(f"{self.names[k]}:neck")
            flat = self.made[0]["flat"]
            about = {"top": hi[1], "high": hi[1] - lo[1], "wide": hi[0] - lo[0], "neck_y": flat[neck][:, 1].min() if neck is not None else hi[1], "waist": self.forms[0].level(0.18), **self.about}
            made = draw(self.names[k], u, v, about)
            if made is not None:
                part = (slice(y0, y0 + u.shape[0]), slice(x0, x0 + u.shape[1]))
                height[part], lost[part] = height[part] + made[0], lost[part] + made[1]
        return height, lost

    def _light(self, at, normal, f):
        """How open each fine point is to the sky, with the body and the cloth in the way."""
        body = f.body(self.share_of_stance)
        solid = np.concatenate([f.cloth, f.skin])
        tree = BVHTree.FromPolygons(np.concatenate([at, body]).tolist(), np.concatenate([self.fine, solid + len(at)]).tolist())
        rng = np.random.default_rng(3)
        ray = unit(rng.standard_normal((RAYS, 3)))
        open_ = np.zeros(len(at))
        _, one = np.unique(self.head, return_index=True)
        for i in one:
            d = ray * np.sign(ray @ normal[i])[:, None]
            d = unit(d + 0.35 * normal[i])
            start = (at[i] + normal[i] * 0.0025).tolist()
            open_[i] = sum(1 if (hit := tree.ray_cast(start, r, 0.16))[3] is None else 0.8 * hit[3] / 0.16 for r in d.tolist()) / RAYS
        value = open_[one]
        side = np.unique(np.sort(self.head[sew.sides(self.fine)], 1), axis=0)
        value = spread(value[:, None], side, len(one), 1)[:, 0]
        return value[self.head]

    # --- the file --------------------------------------------------------------------------------------------------------

    def pack(self):
        n = self.count
        name = self.kind.encode()
        out = [struct.pack("<B", len(name)), name, struct.pack("<iif", n, len(self.coarse), self.size)]

        def fixed(values, scale, kind):
            whole = np.round(np.asarray(values) * scale)
            info = np.iinfo(kind)
            if whole.min() < info.min or whole.max() > info.max:
                raise ValueError(f"{self.kind}: a value does not fit its place in the file")
            out.append(whole.astype(kind).tobytes())
        fixed(self.whole, 1, "<u2")
        tags = np.array([next((v for t, v in TAGS.items() if name_.startswith(t)), 0) for name_ in self.names])
        fixed(tags[self.piece[:n]], 1, "u1")
        fixed(self.home, 20000, "<i2")
        fixed(self.uv[:n], 65535 / self.size, "<u2")
        fixed(np.stack([np.minimum(self.edge[:n], 1), np.minimum(self.seam[:n], 1)], 1), 50000, "<u2")
        fixed(self.bone, 1, "u1")
        fixed(self.weight, 1, "u1")
        fixed(self.hold - self.forms[0].cloth_first, 1, "<u2")
        fixed(self.share, 65535, "<u2")
        for off in self.off:
            fixed(off, 20000, "<i2")
        fixed(self.coarse, 1, "<u2")
        return b"".join(out)


def normals_joined(at, tris, head):
    face = np.cross(at[tris[:, 1]] - at[tris[:, 0]], at[tris[:, 2]] - at[tris[:, 0]])
    total = np.zeros((head.max() + 1, 3))
    for k in range(3):
        np.add.at(total, head[tris[:, k]], face)
    return unit(total)[head]


def blur(image, size):
    n = image.shape[0]
    f = np.fft.fftfreq(n)
    keep = np.exp(-2 * (np.pi * size) ** 2 * (f[:, None] ** 2 + f[None] ** 2))
    out = np.fft.ifft2(np.fft.fft2(image) * keep).real
    return out / out.std()


def grow(image, seen):
    """Runs the colours on past the edge of a piece, so that no gap shows from afar."""
    total, count = np.zeros_like(image), np.zeros(seen.shape)
    for way in ((0, 1), (0, -1), (1, 1), (1, -1)):
        total += np.roll(image * seen[..., None], way[1], way[0])
        count += np.roll(seen, way[1], way[0])
    new = ~seen & (count > 0)
    image[new] = total[new] / count[new][:, None]
    return image, seen | new


def save(pixels, path):
    image = bpy.data.images.new(path.stem, pixels.shape[1], pixels.shape[0], alpha=False)
    image.colorspace_settings.name = "Non-Color"
    # Blender's first row is the lowest one; the game's first row is v = 0, so the picture is stored as it is read
    image.pixels.foreach_set(pixels[::-1].astype(np.float32).ravel())
    settings = bpy.context.scene.render.image_settings
    settings.file_format, settings.quality, settings.color_mode = "WEBP", 88, "RGB"
    bpy.context.scene.view_settings.view_transform = "Raw"
    image.save_render(str(path))


def main(words):
    forms = [Form(n) for n in range(FORMS)]
    parts, began = [], time.time()
    for kind in (k for k in ORDER if all((WORK / "draped" / f"{k}-{n}.npz").exists() for n in range(FORMS))):
        g = Garment(kind, forms)
        parts.append(g.pack())
        told = f"{kind}: {g.count} points, {len(g.coarse)} triangles, {len(parts[-1]) // 1024} KB, picture of {g.size:.2f} m"
        if not words or kind in words:
            told += f", {g.picture().stat().st_size // 1024} KB"
        print(told, f"({time.time() - began:.0f} s)", flush=True)
    (DATA / "clothes.bin").write_bytes(b"MCLO" + struct.pack("<iiii", 1, len(parts), FORMS, HOLDS) + b"".join(parts))


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
