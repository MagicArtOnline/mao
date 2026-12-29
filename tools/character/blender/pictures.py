"""Small helpers to render curves in Blender without light and to read or write pictures as arrays."""
from __future__ import annotations

import tempfile
from pathlib import Path

import bpy
import numpy as np


def read(path: Path) -> np.ndarray:
    """A picture as height x width x 4 floats, first row at the top."""
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = "Non-Color"
    w, h = image.size
    a = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(a)
    bpy.data.images.remove(image)
    return a.reshape(h, w, 4)[::-1].copy()


def write(path: Path, a: np.ndarray, channels: str = "RGBA") -> None:
    """Writes values 0 to 1 as an 8 bit PNG, exactly as given."""
    h, w = a.shape[:2]
    full = np.ones((h, w, 4), np.float32)
    full[..., : a.shape[2]] = a
    image = bpy.data.images.new("out", w, h, alpha=channels == "RGBA")
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(full[::-1].astype(np.float32).ravel())
    path.parent.mkdir(exist_ok=True)
    image.filepath_raw, image.file_format = str(path), "PNG"
    image.save()
    bpy.data.images.remove(image)


def clear() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def wipe() -> None:
    """Takes away what add_curves and render left, for many pictures in one run."""
    for kind in (bpy.data.objects, bpy.data.hair_curves, bpy.data.cameras, bpy.data.materials):
        for one in list(kind):
            kind.remove(one)


def add_curves(strands: list[tuple[np.ndarray, np.ndarray, np.ndarray]]) -> None:
    """Each strand: points (n x 3), radii (n), values (n x 3) that the picture will show."""
    data = bpy.data.hair_curves.new("strands")
    data.add_curves([len(p) for p, _, _ in strands])
    data.points.foreach_set("position", np.concatenate([p for p, _, _ in strands]).astype(np.float32).ravel())
    data.points.foreach_set("radius", np.concatenate([r for _, r, _ in strands]).astype(np.float32))
    values = np.concatenate([v for _, _, v in strands]).astype(np.float32)
    shown = data.attributes.new("shown", "FLOAT_VECTOR", "POINT")
    shown.data.foreach_set("vector", values.ravel())
    material = bpy.data.materials.new("shown")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    attribute, glow, out = nodes.new("ShaderNodeAttribute"), nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
    attribute.attribute_name = "shown"
    links.new(attribute.outputs["Vector"], glow.inputs["Color"])
    links.new(glow.outputs[0], out.inputs["Surface"])
    data.materials.append(material)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("strands", data))


def render(width: int, height: int, size: tuple[float, float], samples: int = 24) -> np.ndarray:
    """Looks straight down on the rectangle (0,0)-(size). Returns premultiplied values and cover in the fourth channel."""
    scene = bpy.context.scene
    camera = bpy.data.cameras.new("camera")
    camera.type, camera.ortho_scale = "ORTHO", max(size)
    camera.clip_end = 100
    eye = bpy.data.objects.new("camera", camera)
    eye.location = (size[0] / 2, size[1] / 2, 50)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.use_adaptive_sampling = samples, False, False
    scene.cycles.max_bounces = 0
    scene.cycles.pixel_filter_type = "BOX"
    scene.cycles_curves.shape = "RIBBONS"
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = width, height, 100
    scene.view_settings.view_transform = "Raw"
    settings = scene.render.image_settings
    settings.file_format, settings.color_mode, settings.color_depth = "OPEN_EXR", "RGBA", "32"
    with tempfile.TemporaryDirectory() as folder:
        scene.render.filepath = str(Path(folder) / "strands.exr")
        bpy.ops.render.render(write_still=True)
        return read(Path(folder) / "strands.exr")


def shrink(a: np.ndarray, by: int) -> np.ndarray:
    h, w, c = a.shape
    return a.reshape(h // by, by, w // by, by, c).mean(axis=(1, 3))


def spread_colour(premultiplied: np.ndarray, empty: tuple[float, float, float], rounds: int = 24) -> np.ndarray:
    """Undoes the premultiplication and fills uncovered pixels from their neighbours, so filtering shows no dark rims."""
    cover = premultiplied[..., 3:4]
    colour = np.where(cover > 1e-3, premultiplied[..., :3] / np.maximum(cover, 1e-3), 0)
    known = (cover > 1e-3).astype(np.float32)
    for _ in range(rounds):
        near = sum(np.roll(colour * known, s, axis=x) for x in (0, 1) for s in (1, -1))
        count = sum(np.roll(known, s, axis=x) for x in (0, 1) for s in (1, -1))
        fill = (known == 0) & (count > 0)
        colour = np.where(fill, near / np.maximum(count, 1), colour)
        known = np.where(fill, 1, known)
    colour = np.where(known > 0, colour, np.array(empty, np.float32))
    return np.concatenate([colour, cover], axis=2)
