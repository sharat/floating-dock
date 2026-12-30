"""Renders the logo and the GitHub preview image.

    blender --background --factory-startup --python assets/blender/render.py -- icon out.png [size] [samples]
    blender --background --factory-startup --python assets/blender/render.py -- social out.png [width] [samples]
"""
import math
import os
import sys

import bpy
import numpy as np

KIND, OUT, SIZE, SAMPLES = (sys.argv[sys.argv.index("--") + 1:] + [None] * 4)[:4]
SIZE = int(SIZE or (1024 if KIND == "icon" else 1280))
SAMPLES = int(SAMPLES or 256)

# (x, y, colour), with x and y from 0 at the bottom left to 1 at the top right.
GRADIENT = [
    (1.00, 1.00, "FFC800"), (0.55, 1.00, "FF7A1C"), (0.18, 0.98, "F066B0"),
    (1.00, 0.52, "FF5A30"), (0.55, 0.55, "F0609A"), (0.00, 0.60, "B776FF"),
    (0.95, 0.12, "D862DC"), (0.50, 0.00, "A878F8"), (0.00, 0.00, "55C8FF"),
]


def linear(hex_colour):
    channels = [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]


def gradient_image(size=512):
    """Blends the colour points smoothly, nearest counting most."""
    ys, xs = np.mgrid[0:size, 0:size] / (size - 1)
    total, weights = np.zeros((size, size, 3)), np.zeros((size, size, 1))
    for x, y, colour in GRADIENT:
        weight = np.exp(-((xs - x) ** 2 + (ys - y) ** 2) / (2 * 0.21 ** 2))[..., None]
        total += weight * np.array(linear(colour))
        weights += weight
    pixels = np.ones((size, size, 4), dtype=np.float32)
    pixels[..., :3] = total / weights
    image = bpy.data.images.new("gradient", size, size, float_buffer=True)
    image.colorspace_settings.name = "Linear Rec.709"
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    return image


def material(name, **inputs):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    shader = result.node_tree.nodes["Principled BSDF"]
    for key, value in inputs.items():
        shader.inputs[key.replace("_", " ")].default_value = value
    return result, shader


def gradient_material(width, height, glow):
    """The gradient spread over `width` by `height`, centred on the object.

    Mostly lit from within, so that lamps shape it without washing the colour out.
    """
    result, shader = material("gradient", Roughness=0.45, Specular_IOR_Level=0.25)
    nodes, links = result.node_tree.nodes, result.node_tree.links
    where, scale, picture = (nodes.new(f"ShaderNode{kind}") for kind in ("TexCoord", "Mapping", "TexImage"))
    scale.inputs["Scale"].default_value = (1 / width, 1 / height, 1)
    scale.inputs["Location"].default_value = (0.5, 0.5, 0)
    picture.image = gradient_image()
    picture.extension = "EXTEND"
    links.new(where.outputs["Object"], scale.inputs["Vector"])
    links.new(scale.outputs["Vector"], picture.inputs["Vector"])
    links.new(picture.outputs["Color"], shader.inputs["Base Color"])
    links.new(picture.outputs["Color"], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = glow
    return result


def rounded(name, width, height, radius, depth, bevel, look, power=2.6, parent=None, at=(0, 0, 0)):
    """A slab with smooth corners and soft edges. `at` is the centre of its back face."""
    points = []
    for corner_x, corner_y, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for step in range(25):
            angle = math.radians(start + 90 * step / 24)
            c, s = math.cos(angle), math.sin(angle)
            points.append((
                corner_x * (width / 2 - radius) + radius * math.copysign(abs(c) ** (2 / power), c),
                corner_y * (height / 2 - radius) + radius * math.copysign(abs(s) ** (2 / power), s)))
    # Where two corners meet they share a point, and a doubled point leaves a notch in the bevel.
    points = [p for i, p in enumerate(points) if math.dist(p, points[i - 1]) > 1e-5]
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions, curve.fill_mode = "2D", "BOTH"
    curve.extrude, curve.bevel_depth = depth / 2 - bevel, bevel
    curve.offset, curve.bevel_resolution = -bevel, 8
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for point, (x, y) in zip(spline.points, points):
        point.co = (x, y, 0, 1)
    spline.use_cyclic_u = True
    thing = bpy.data.objects.new(name, curve)
    thing.location = (at[0], at[1], at[2] + depth / 2)
    thing.data.materials.append(look)
    thing.parent = parent
    bpy.context.collection.objects.link(thing)
    return thing


def dock(scale=1.0):
    """The bar as it looks in the app: glass, four icons, one lifted by the pointer."""
    handle = bpy.data.objects.new("dock", None)
    bpy.context.collection.objects.link(handle)
    glass, _ = material("glass", Base_Color=(1, 1, 1, 1), Roughness=0.16, IOR=1.32, Transmission_Weight=1.0,
                        Coat_Weight=1.0, Coat_Roughness=0.04, Emission_Color=(1, 1, 1, 1), Emission_Strength=0.05)
    tile, _ = material("tile", Base_Color=(0.96, 0.92, 0.95, 1), Roughness=0.28, Coat_Weight=0.8, Coat_Roughness=0.08,
                       Emission_Color=(1, 0.93, 0.96, 1), Emission_Strength=0.5)
    size, gap, padding = 1.36, 0.30, 0.42
    rounded("bar", size + 2 * padding, 4 * size + 3 * gap + 2 * padding, 0.86, 0.5, 0.2, glass, parent=handle)
    for index in range(4):
        lifted = index == 1
        side = size * (1.14 if lifted else 1)
        y = (1.5 - index) * (size + gap)
        rounded(f"tile {index}", side, side, side * 0.3, 0.42, 0.15, tile, parent=handle,
                at=(0, y, 1.0 if lifted else 0.56))
    handle.scale = (scale,) * 3
    return handle


def light(name, location, size, power, colour=(1, 1, 1), target=(0, 0, 0)):
    data = bpy.data.lights.new(name, "AREA")
    data.size, data.energy, data.color = size, power, colour
    lamp = bpy.data.objects.new(name, data)
    lamp.location = location
    bpy.context.collection.objects.link(lamp)
    aim(lamp, target)


def aim(thing, target):
    from mathutils import Vector
    thing.rotation_euler = (Vector(target) - thing.location).to_track_quat("-Z", "Y").to_euler()


def camera(location, target=None, ortho=None, lens=50):
    data = bpy.data.cameras.new("camera")
    if ortho:
        data.type, data.ortho_scale = "ORTHO", ortho
    data.lens = lens
    thing = bpy.data.objects.new("camera", data)
    thing.location = location
    bpy.context.collection.objects.link(thing)
    if target:
        aim(thing, target)
    bpy.context.scene.camera = thing


def text(body, size, location, weight, look):
    """Set in Inter, which comes with Blender."""
    curve = bpy.data.curves.new(body, "FONT")
    curve.body, curve.size = body, size
    folder = os.path.join(bpy.utils.system_resource("DATAFILES"), "fonts")
    curve.font = bpy.data.fonts.load(os.path.join(folder, "Inter.woff2"))
    curve.offset = weight  # Blender can't pick a weight from a variable font, so thicken the outline.
    thing = bpy.data.objects.new(body, curve)
    thing.location = location
    thing.data.materials.append(look)
    thing.visible_diffuse = False  # Or the glowing letters light up the wall behind them.
    bpy.context.collection.objects.link(thing)


def icon():
    # One unit is 100 pixels of a 1024 pixel canvas; the shape fills Apple's 824 pixel grid.
    rounded("base", 8.24, 8.24, 4.12, 0.9, 0.16, gradient_material(8.24, 8.24, 0.62), power=5, at=(0, 0, -0.9))
    bar = dock(1.02)
    bar.location = (-0.1, 0, 1.1)
    bar.rotation_euler = (math.radians(-15), math.radians(15), math.radians(-11))
    light("key", (-6, 9, 13), 4, 560)
    light("rim", (9, 3, 6), 3, 150, (1, 0.9, 0.8))
    light("fill", (0, -10, 9), 9, 90, (0.85, 0.88, 1))
    camera((0, 0, 30), ortho=10.24)


def social():
    rounded("wall", 60, 40, 0.1, 0.2, 0.01, gradient_material(24, 13, 0.58), at=(0, 0, -0.2))
    bar = dock(1.18)
    bar.location = (5.1, 0.1, 1.5)
    bar.rotation_euler = (math.radians(-10), math.radians(-30), math.radians(9))
    light("key", (-6, 9, 14), 5, 900)
    light("rim", (12, 2, 7), 3, 220, (1, 0.9, 0.8))
    light("fill", (0, -10, 10), 9, 130, (0.85, 0.88, 1))
    white, _ = material("text", Base_Color=(1, 1, 1, 1), Emission_Color=(1, 1, 1, 1), Emission_Strength=0.9)
    text("Floating Dock", 1.62, (-8.3, 0.75, 0.05), 0.022, white)
    text("A quiet glass launcher for your Mac.", 0.62, (-8.22, -0.55, 0.05), 0.004, white)
    text("Snaps to any edge. One shortcut finds the rest.", 0.62, (-8.22, -1.45, 0.05), 0.004, white)
    camera((0, 0, 34), target=(0, 0, 0), lens=62)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.16
    scene.world = world
    {"icon": icon, "social": social}[KIND]()

    scene.render.engine = "CYCLES"
    try:
        preferences = bpy.context.preferences.addons["cycles"].preferences
        preferences.compute_device_type = "METAL"
        preferences.get_devices()
        for device in preferences.devices:
            device.use = device.type == "METAL"
        scene.cycles.device = "GPU"
    except (KeyError, TypeError):
        pass  # No Metal here: the processor gives the same picture, slower.
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.seed = 1
    scene.view_settings.view_transform = "Standard"  # Keeps the gradient as vivid as it was chosen.
    scene.render.resolution_x = SIZE
    scene.render.resolution_y = SIZE if KIND == "icon" else SIZE // 2
    scene.render.film_transparent = KIND == "icon"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if KIND == "icon" else "RGB"
    scene.render.filepath = os.path.abspath(OUT)
    bpy.ops.render.render(write_still=True)


main()
