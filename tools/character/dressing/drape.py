"""Sews and drapes one garment on dress forms with Blender's cloth simulation.

  MAO_DRESSING=DIR blender -b --factory-startup -t 3 -P tools/character/dressing/drape.py -- shirt 0 1 2

The pieces start round the form at rest, clear of it. sew.py closes the seams and brings form and garment into the
relaxed stance; Blender's cloth then hangs until it is still. What is kept is the place of every point of the cut (DIR/draped/shirt-0.npz)."""
from __future__ import annotations

import sys
import time
from dataclasses import dataclass
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import drafts  # noqa: E402
import sew  # noqa: E402
from form import WORK, Form, girth, normals, smooth  # noqa: E402
from pattern import Cutter  # noqa: E402


@dataclass(frozen=True)
class Cloth:
    """How a fabric behaves. Mass is for each point, as Blender counts it, not for each square metre."""
    size: float = 0.023
    mass: float = 0.0015
    tension: float = 18
    shear: float = 6
    bending: float = 0.02
    thick: float = 0.0035
    rough: float = 6
    air: float = 0.02
    # how long it hangs until it is still
    frames: int = 48
    # metres kept free for the clothes worn below
    room: float = 0.0
    # pieces that are tied to the body and do not slide
    tied: tuple[str, ...] = ()
    # edges pinned where they were put, as (piece, edge)
    held: tuple[tuple[str, str], ...] = ()
    # height on the average body at which a belt gathers the cloth
    belt: float | None = None
    # put on over hanging arms instead of being carried down with them
    over_arms: bool = False


FABRIC = {
    "shirt": Cloth(),
    "robe": Cloth(size=0.031, mass=0.0022, shear=7, bending=0.02, room=0.003, frames=80),
    "belted": Cloth(size=0.031, mass=0.0022, shear=7, bending=0.02, room=0.003, frames=80, belt=0.165),
    "cloak": Cloth(size=0.046, mass=0.0050, tension=26, shear=8, bending=0.06, thick=0.005, room=0.012, frames=220, air=0.18, held=(("cape", "neck"),), over_arms=True),
    "jumper": Cloth(size=0.025, mass=0.0024, tension=14, shear=3, bending=0.16, thick=0.005, tied=("rib",)),
    "trousers": Cloth(size=0.026, mass=0.0024, tension=24, shear=10, bending=0.08, tied=("waistband",)),
    "skirt": Cloth(size=0.029, mass=0.0024, bending=0.02, frames=100, tied=("waistband",)),
    "coat": Cloth(size=0.029, mass=0.0040, tension=30, shear=14, bending=0.35, thick=0.005, room=0.009, frames=64),
}
STEPS = 12


def to_blender(p):
    return np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)


def from_blender(p):
    return np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)


def new_object(name, points, faces, edges=()):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points.tolist(), [tuple(e) for e in edges], [tuple(f) for f in faces])
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def solid(name, points, tris, friction, thick=0.002):
    """Something the cloth lies on: a body, or clothes worn below."""
    used = np.unique(tris)
    number = np.full(tris.max() + 1, -1)
    number[used] = np.arange(len(used))
    ob = new_object(name, to_blender(points[used]), number[tris])
    ob.modifiers.new("Collision", "COLLISION")
    c = ob.collision
    c.thickness_outer, c.thickness_inner, c.cloth_friction, c.use_culling, c.use_normal = thick, 0.02, friction, True, True
    return ob


def outside_of(form):
    """The triangles that are the outside of the body."""
    tris = np.concatenate([form.cloth, form.skin])
    # the skin of neck, head and feet; hands would only catch in a hem. Elsewhere the closed cloth surface of the body is the outside
    keep = np.ones(len(tris), bool)
    home = form.home[form.skin].mean(1)
    keep[len(form.cloth):] = (home[:, 1] > 0.62) & (form.along[form.skin].max(1) < 0) | (home[:, 1] < -0.70)
    return tris[keep]


def stout(points, tris, room):
    """The body, a little thicker all round."""
    return points + normals(points, tris) * room if room else points


def set_up(cloth, fabric):
    s, c = cloth.settings, cloth.collision_settings
    s.quality, s.mass, s.air_damping = 5, fabric.mass, fabric.air
    s.bending_model = "ANGULAR"
    s.tension_stiffness = s.compression_stiffness = fabric.tension
    s.tension_stiffness_max = s.compression_stiffness_max = fabric.tension * 1.5
    s.shear_stiffness = s.shear_stiffness_max = fabric.shear
    s.bending_stiffness, s.bending_stiffness_max = fabric.bending, max(fabric.bending * 40, 1)
    s.vertex_group_structural_stiffness = s.vertex_group_bending = "stiff"
    s.tension_damping = s.compression_damping = 8
    s.shear_damping, s.bending_damping = 6, 0.6
    c.use_collision, c.collision_quality, c.distance_min, c.friction = True, 4, fabric.thick, fabric.rough
    c.use_self_collision, c.self_distance_min, c.self_friction = True, 0.003, 3


def gather(ob, settings, form, start, head, torso):
    """A belt is a band of cloth that wants to be as short as the waist; the rest falls into folds above and below it."""
    height = form.level(FABRIC["belted"].belt)
    near = smooth(0.032, 0.012, np.abs(start[:, 1] - height)) * torso
    ring = start[(near > 0.9)]
    group = ob.vertex_groups.new(name="belt")
    for i, value in dict(zip(head[near > 0].tolist(), near[near > 0].tolist())).items():
        group.add([i], value, "REPLACE")
    settings.vertex_group_shrink = "belt"
    settings.shrink_min, settings.shrink_max = 0, 0
    settings.keyframe_insert("shrink_max", frame=1)
    settings.shrink_max = 1 - (form.round(FABRIC["belted"].belt) + 0.05) / girth(ring[:, [0, 2]])
    settings.keyframe_insert("shrink_max", frame=24)


def band(form, cut, start, size, count):
    """Lays the sewn neck edges on their line round the neck, each point as far from the shoulder seam as in the pattern. A neckband does not
    stretch: the garment hangs from it."""
    line, round_ = form.neck_line(size)
    along = np.linspace(0, 1, len(line))
    middle = line.mean(0)
    on = np.zeros(len(start), bool)
    edges = {k: line_[line_ < count] for k, line_ in cut.edge.items() if k[1] == "neck"}
    long = {k: np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(cut.flat[e], axis=0), axis=1))]) for k, e in edges.items()}
    behind = 0.5 * long[("back", "neck")][-1]
    for (piece, _), e in edges.items():
        far, x = long[(piece, "neck")], start[e, 0]
        if piece == "back":
            from_back = np.abs(far - behind)
        elif piece == "front":
            from_back = behind + np.minimum(far, far[-1] - far)
        else:
            from_back = behind + (far if abs(x[0]) > abs(x[-1]) else far[-1] - far)
        side = np.sign(x) if piece in ("front", "back") else np.full(len(e), 1.0 if piece.endswith("_l") else -1.0)
        share = side * from_back / round_ % 1
        spot = np.stack([np.interp(share, along, line[:, k]) for k in range(3)], 1)
        out = (spot - middle) * [1, 0, 1]
        start[e] = spot + 0.004 * out / np.linalg.norm(out, axis=1, keepdims=True)
        on[e] = True
    return on


def drape(kind: str, number: int, cutters: dict):
    began = time.time()
    fabric = FABRIC[kind]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 25
    scene.gravity = (0, 0, -9.81)
    if kind not in cutters:
        cutters[kind] = Cutter(drafts.ALL[kind](Form(0)), fabric.size)
    form = Form(number)
    garment = drafts.ALL[kind](form)
    cut = cutters[kind].cut(garment)
    outside = outside_of(form)
    body = sew.Body(stout(form.body(1.0 if fabric.over_arms else 0.0), outside, fabric.room), outside)
    first = cut.coarse_count
    start = body.clear(cut.start[:first], 0.012)
    on = band(form, cut, start, drafts.NECK[kind], first) if kind in drafts.NECK else None
    start, strain = sew.close(start, cut.flat[:first], cut.coarse, cut.sewn[(cut.sewn < first).all(1)], body, 0.008, 160, on)
    start = np.concatenate([start, start[cut.between].mean(1)])
    on = band(form, cut, start, drafts.NECK[kind], len(start)) if kind in drafts.NECK else None
    start, strain = sew.close(start, cut.flat, cut.fine, cut.sewn, body, 0.006, 30, on)
    # Blender's cloth breaks through a body that moves, so the way into the stance is gone here, a step at a time
    corners, share = body.hold(start)
    for step in range(1, 1 if fabric.over_arms else STEPS + 1):
        to = stout(form.body(step / STEPS), outside, fabric.room)
        start = start + (share * (to - body.points)[corners]).sum(1)
        body = sew.Body(to, outside)
        start, strain = sew.close(start, cut.flat, cut.fine, cut.sewn, body, 0.006, 30 if step == STEPS else 6, on)
    print(f"  sewn after {time.time() - began:.0f} s, stretch {np.percentile(strain, [1, 5, 50, 95, 99, 100]).round(2)}", flush=True)
    solid("body", body.points, outside, 5)
    # sewn points become one point; the relaxed garment itself is what the cloth wants to be, as its sides already have the pattern's lengths
    head = sew.joined(len(start), cut.sewn)
    _, whole = np.unique(head, return_index=True)
    ob = new_object("cloth", to_blender(start[whole]), head[cut.fine])
    tied = np.isin(cut.piece, [cut.names.index(n) for n in fabric.tied])
    for key in fabric.held:
        tied[cut.edge[key]] = True
    if on is not None:
        tied |= on
    if tied.any():
        ob.vertex_groups.new(name="tied").add(np.unique(head[tied]).tolist(), 1.0, "REPLACE")
    group = ob.vertex_groups.new(name="stiff")
    stiff = np.zeros(len(whole))
    np.maximum.at(stiff, head, cut.stiff)
    for value in np.unique(stiff):
        group.add(np.nonzero(stiff == value)[0].tolist(), float(value), "REPLACE")
    cloth = ob.modifiers.new("Cloth", "CLOTH")
    set_up(cloth, fabric)
    if tied.any():
        cloth.settings.vertex_group_mass = "tied"
    if fabric.belt is not None:
        gather(ob, cloth.settings, form, start, head, np.array([n.startswith(("front", "back")) for n in cut.names])[cut.piece])
    cloth.point_cache.frame_start, cloth.point_cache.frame_end = 1, fabric.frames
    before = None
    for frame in range(1, fabric.frames + 1):
        scene.frame_set(frame)
        if frame % 8 == 0 or frame == fabric.frames:
            at = read(ob)[head]
            moved = 0 if before is None else np.linalg.norm(at - before, axis=1).mean()
            before = at
            print(f"  frame {frame}: {time.time() - began:.0f} s, moved {moved * 1000:.1f} mm, stretch {stretch(cut, at)}", flush=True)
    folder = WORK / "draped"
    folder.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(folder / f"{kind}-{number}.npz", at=read(ob)[head], flat=cut.flat, piece=cut.piece, coarse=cut.coarse, fine=cut.fine, coarse_count=cut.coarse_count,
                        sewn=cut.sewn, stiff=cut.stiff, names=np.array(cut.names), **{f"edge:{a}:{b}": line for (a, b), line in cut.edge.items()})
    print(f"{kind} on {form.name}: {len(cut.flat)} points, {len(cut.fine)} fine and {len(cut.coarse)} coarse triangles, {time.time() - began:.0f} s", flush=True)


def stretch(cut, at):
    sides = np.unique(np.sort(np.concatenate([cut.fine[:, [0, 1]], cut.fine[:, [1, 2]]]), 1), axis=0)
    now, rest = (np.linalg.norm(p[sides[:, 0]] - p[sides[:, 1]], axis=1) for p in (at, cut.flat))
    r = now / rest
    return f"{np.percentile(r, 5):.2f} {np.median(r):.2f} {np.percentile(r, 95):.2f} {r.max():.2f}"


def read(ob):
    mesh = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    out = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", out)
    return from_blender(out.reshape(-1, 3).astype(float))


if __name__ == "__main__":
    words = sys.argv[sys.argv.index("--") + 1:]
    made = {}
    for n in words[1:]:
        drape(words[0], int(n), made)
