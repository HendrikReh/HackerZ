"""Draws the app icon: a neon Z on a dark tile. Writes a 1024 px PNG.

    Blender -b --factory-startup -P blender/create_icon.py -- icon.png
"""
import math
import sys

import bpy
from mathutils import Matrix

out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def glow(name, colour, strength):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes = made.node_tree.nodes
    nodes.clear()
    shine, end = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
    shine.inputs["Color"].default_value = (*colour, 1)
    shine.inputs["Strength"].default_value = strength
    made.node_tree.links.new(shine.outputs[0], end.inputs[0])
    return made


def tile(name, size, depth, y, material, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, y, 0))
    thing = bpy.context.object
    thing.name = name
    thing.scale = (size, depth, size)
    bpy.ops.object.transform_apply(scale=True)
    # Round only the four corners that face the viewer.
    modifier = thing.modifiers.new("round", "BEVEL")
    modifier.width, modifier.segments, modifier.limit_method = bevel, 24, "WEIGHT"
    weights = thing.data.attributes.new("bevel_weight_edge", "FLOAT", "EDGE")
    for edge in thing.data.edges:
        a, b = (thing.data.vertices[i].co for i in edge.vertices)
        weights.data[edge.index].value = 1.0 if abs(a.y - b.y) > depth / 2 else 0.0
    thing.data.materials.append(material)
    return thing


def stroke(points, radius, material, y):
    """One tube per segment and a ball at each corner. A single curve would twist and taper there."""
    for (ax, az), (bx, bz) in zip(points, points[1:]):
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=48, radius=radius, depth=math.dist((ax, az), (bx, bz)),
            location=((ax + bx) / 2, y, (az + bz) / 2), rotation=(0, math.atan2(bx - ax, bz - az), 0))
        # Flat, so that the layers of the halo stay in order.
        bpy.context.object.data.materials.append(material)
        bpy.context.object.matrix_world = flat(y) @ bpy.context.object.matrix_world
    for x, z in points:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=radius, location=(x, y, z))
        bpy.context.object.data.materials.append(material)
        bpy.context.object.matrix_world = flat(y) @ bpy.context.object.matrix_world


def flat(y):
    return Matrix.Translation((0, y, 0)) @ Matrix.Diagonal((1, 0.01, 1, 1)) @ Matrix.Translation((0, -y, 0))


# macOS icons keep a margin of about ten percent.
tile("rim", 0.824, 0.02, 0.1, glow("rim", (0.02, 0.16, 0.24), 1), 0.185)
tile("face", 0.806, 0.02, 0.07, glow("face", (0.003, 0.007, 0.016), 1), 0.177)
for i in range(1, 8):
    offset = -0.4 + i * 0.1
    stroke([(offset, -0.39), (offset, 0.39)], 0.0012, glow("grid", (0.01, 0.05, 0.08), 1), 0.05)
    stroke([(-0.39, offset), (0.39, offset)], 0.0012, glow("grid", (0.01, 0.05, 0.08), 1), 0.05)
letter = [(-0.2, 0.2), (0.2, 0.2), (-0.2, -0.2), (0.2, -0.2)]
# Halos are stacked, wide and faint to narrow and bright.
for step in range(14):
    share = step / 13
    level = 0.012 + 0.10 * share ** 2.4
    stroke(letter, 0.115 - 0.083 * share, glow("halo", (0.02 * level * 10, 0.55 * level * 1.6, 0.8 * level * 1.6), 1), 0.03 - step * 0.012)
stroke(letter, 0.027, glow("z", (0.06, 0.78, 1.0), 1), -0.2)
stroke(letter, 0.011, glow("heart", (0.85, 1.0, 1.0), 1), -0.3)

camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.type, camera.data.ortho_scale = "ORTHO", 1.0
camera.location, camera.rotation_euler = (0, -5, 0), (math.radians(90), 0, 0)
scene.collection.objects.link(camera)
scene.camera = camera
scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 1024
scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "PNG", "RGBA"
scene.view_settings.view_transform = "Standard"
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
