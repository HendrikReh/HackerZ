"""Creates the first version of every model as a .blend file.

    Blender -b --factory-startup -P blender/create_models.py [-- name ...]

Never touches a .blend that already exists, so your own edits are safe.
Delete a file to have it made again.

Conventions the game relies on:
  * one .blend per model, everything parented to an empty called `model`
  * objects whose name starts with `edge`  glow in the colour of the node's state
  * objects whose name starts with `core`  stay dark
  * objects whose name starts with `spin`  turn slowly around their vertical axis
  * objects whose name starts with `light` glow white
Colours and materials in Blender are only a preview. The game sets its own.
"""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
COLOURS = {"edge": (0.05, 0.85, 1.0), "spin": (0.05, 0.85, 1.0), "core": (0.004, 0.012, 0.025), "light": (0.9, 0.97, 1.0)}


def material(kind):
    name = "preview_" + kind
    found = bpy.data.materials.get(name)
    if found:
        return found
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0, 0, 0, 1)
    shader.inputs["Roughness"].default_value = 1
    shader.inputs["Emission Color"].default_value = (*COLOURS[kind], 1)
    shader.inputs["Emission Strength"].default_value = 1
    return made


def root():
    empty = bpy.data.objects.get("model")
    if not empty:
        empty = bpy.data.objects.new("model", None)
        bpy.context.scene.collection.objects.link(empty)
    return empty


def adopt(name, kind):
    """Takes the object that was just added."""
    thing = bpy.context.object
    thing.name = thing.data.name = name
    thing.parent = root()
    thing.data.materials.clear()
    thing.data.materials.append(material(kind))
    return thing


def apply_all(thing):
    bpy.context.view_layer.objects.active = thing
    bpy.ops.object.select_all(action="DESELECT")
    thing.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    for modifier in list(thing.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def cage(name, add, thickness=0.035, kind="edge", core=0.94):
    """A shape as glowing edges, with a dark body inside so that it hides what is behind it."""
    if core:
        add()
        body = adopt("core_" + name, "core")
        body.scale = [s * core for s in body.scale]
        apply_all(body)
    add()
    wire = adopt(f"{kind}_{name}", kind)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    modifier = wire.modifiers.new("wire", "WIREFRAME")
    modifier.thickness = thickness
    modifier.use_even_offset = False
    apply_all(wire)
    return wire


def cube(size, at=(0, 0, 0), turn=0.0):
    def add():
        bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=(0, 0, turn))
        bpy.context.object.scale = size
    return add


def drum(sides, radius, height, at=(0, 0, 0), top=None, turn=0.0):
    def add():
        bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=radius if top is None else top,
                                        depth=height, location=at, rotation=(0, 0, turn))
    return add


def ball(detail, radius, at=(0, 0, 0)):
    return lambda: bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=radius, location=at)


def ring(name, radius, thickness=0.03, at=(0, 0, 0), turn=(0, 0, 0), kind="edge", sides=48):
    bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=thickness, major_segments=sides,
                                     minor_segments=6, location=at, rotation=turn)
    thing = adopt(f"{kind}_{name}", kind)
    apply_all(thing)
    return thing


def bar(name, size, at, kind="edge"):
    cube(size, at)()
    thing = adopt(f"{kind}_{name}", kind)
    apply_all(thing)
    return thing


def base():
    """Every node stands on the same thin ring, so that they read as one family."""
    ring("base", 1.05, 0.018, at=(0, 0, -0.95), sides=6)


# One function per model. Z is up here, the exporter turns it for the game.

def hub():
    base()
    cage("body", ball(1, 0.72))
    ring("orbit", 1.0, 0.018, turn=(math.radians(68), 0, 0), kind="spin")


def data():
    base()
    for level in range(4):
        cage(f"slab{level}", cube((1.05, 0.78, 0.24), (0, 0, -0.6 + level * 0.4), turn=0.12 * (level % 2)), 0.026)
    for level in range(4):
        bar(f"lamp{level}", (0.16, 0.02, 0.05), (0.32, -0.42, -0.6 + level * 0.4), "light")


def gate():
    base()
    ring("arch", 0.92, 0.045, turn=(0, math.radians(90), 0), sides=6)
    ring("inner", 0.68, 0.02, turn=(0, math.radians(90), 0), sides=6)
    cage("left", cube((0.2, 0.2, 1.7), (0, -1.0, -0.1)), 0.026)
    cage("right", cube((0.2, 0.2, 1.7), (0, 1.0, -0.1)), 0.026)


def cold():
    base()
    for row in range(2):
        for place in range(3):
            at = (-0.55 + place * 0.55, -0.32 + row * 0.64, -0.15)
            cage(f"pod{row}{place}", drum(6, 0.2, 1.35, at), 0.02)
            bar(f"pulse{row}{place}", (0.06, 0.06, 0.06), (at[0], at[1], 0.66), "light")


def vault():
    base()
    cage("body", drum(8, 1.05, 1.5, turn=math.radians(22.5)), 0.045)
    ring("door", 0.62, 0.04, at=(-1.02, 0, 0), turn=(0, math.radians(90), 0))
    ring("dial", 0.3, 0.03, at=(-1.06, 0, 0), turn=(0, math.radians(90), 0), sides=12)
    for step in range(4):
        angle = step * math.pi / 2
        bar(f"spoke{step}", (0.05, 0.05 + 0.3 * abs(math.cos(angle)), 0.05 + 0.3 * abs(math.sin(angle))),
            (-1.06, 0.45 * math.cos(angle), 0.45 * math.sin(angle)))
    ring("halo", 1.45, 0.02, at=(0, 0, 0.95), kind="spin", sides=8)


def dead():
    base()
    # A node that something has bitten into.
    dice = random.Random(26)
    for shard in range(9):
        angle = shard / 9 * math.tau
        height = 0.35 + dice.random() * 1.1
        at = (0.62 * math.cos(angle), 0.62 * math.sin(angle), -0.9 + height / 2)
        cage(f"shard{shard}", drum(3, 0.2 + dice.random() * 0.1, height, at, top=0.02, turn=dice.random() * 3), 0.018)
    bar("heart", (0.12, 0.12, 0.12), (0, 0, -0.2), "light")


def sentry():
    cage("body", ball(1, 0.3), 0.024)
    ring("eye", 0.46, 0.02, turn=(math.radians(90), 0, 0), kind="spin", sides=24)
    ring("brow", 0.46, 0.02, turn=(0, math.radians(20), 0), kind="spin", sides=24)
    bar("pupil", (0.1, 0.1, 0.1), (0, 0, 0), "light")


def black():
    """Tall, narrow and without a face."""
    cage("body", drum(4, 0.42, 1.9, (0, 0, 0.25), top=0.12), 0.03)
    cage("head", ball(1, 0.2, (0, 0, 1.42)), 0.022)
    for side in (-1, 1):
        cage(f"arm{side}", drum(3, 0.09, 1.3, (0, side * 0.5, 0.2), top=0.01), 0.018)
    ring("crown", 0.42, 0.016, at=(0, 0, 1.5), kind="spin", sides=3)
    ring("skirt", 0.75, 0.014, at=(0, 0, -0.7), kind="spin", sides=4)


def echo():
    """What is left of you: a figure, kneeling."""
    cage("head", ball(1, 0.17, (0.1, 0, 0.55)), 0.016)
    cage("chest", drum(5, 0.3, 0.6, (0, 0, 0.08), top=0.2), 0.016)
    cage("legs", cube((0.75, 0.46, 0.16), (0.12, 0, -0.34)), 0.016)
    ring("halo", 0.72, 0.012, at=(0, 0, -0.45), kind="spin")


def record():
    cage("shell", ball(1, 0.24), 0.018, kind="light", core=0)
    ring("belt", 0.36, 0.014, kind="spin", sides=26)


def you():
    """Where you are."""
    ring("inner", 1.3, 0.03, sides=48, kind="spin")
    for step in range(3):
        angle = step * math.tau / 3
        bpy.ops.mesh.primitive_cone_add(vertices=3, radius1=0.16, radius2=0, depth=0.34,
                                        location=(1.55 * math.cos(angle), 1.55 * math.sin(angle), 0),
                                        rotation=(0, -math.pi / 2, angle))
        thing = adopt(f"spin_arrow{step}", "spin")
        # Turn around the middle of the model, not around itself.
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def skyline():
    """Kessel, standing around the drained basin. Far away, so only edges."""
    dice = random.Random(1986)
    towers = []
    for index in range(150):
        angle = index / 150 * math.tau + dice.uniform(-0.015, 0.015)
        far = dice.uniform(40, 58)
        height = dice.uniform(3, 9) + (dice.random() ** 4) * 26
        width = dice.uniform(1.0, 2.8)
        cube((width, width * dice.uniform(0.6, 1.3), height),
             (far * math.cos(angle), far * math.sin(angle), height / 2 - 14), turn=angle)()
        towers.append(bpy.context.object)
    for tower in towers:
        tower.select_set(True)
    bpy.context.view_layer.objects.active = towers[0]
    bpy.ops.object.join()
    body = adopt("core_towers", "core")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.duplicate()
    wire = bpy.context.object
    wire.name = wire.data.name = "edge_towers"
    wire.data.materials.clear()
    wire.data.materials.append(material("edge"))
    modifier = wire.modifiers.new("wire", "WIREFRAME")
    modifier.thickness = 0.09
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    for vertex in body.data.vertices:
        vertex.co *= 1.002


MODELS = [hub, data, gate, cold, vault, dead, sentry, black, echo, record, you, skyline]


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for make in MODELS:
        name = make.__name__
        target = HERE / f"{name}.blend"
        if wanted and name not in wanted:
            continue
        if target.exists():
            print(f"KEPT {target.name}")
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        make()
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
        print(f"MADE {target.name}")


main()
