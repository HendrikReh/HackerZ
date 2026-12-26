"""Builds the flat of Z and takes its picture, once for every light in it.

    Blender -b --factory-startup -P blender/create_flat.py [-- preview | shape]

The game needs three things from here, all made by this script:
  * `flat.blend`: what stands in front, for `export_models.py`. The game only uses its shape.
  * `Resources/Flat/*.jpg`: the same things as this camera sees them, and the wall and the city behind them.
    The game throws the pictures back onto the shapes, and turns every light up and down by itself.
  * `Resources/Flat/flat.json`: where the camera, the screens and the things to click are.

Everything here is in metres. The desk is at z = 0, y goes away from you. The game counts from the middle of the
large screen instead, along the way you look: x to the right, y up, z towards you.
`preview` makes one small picture with all lights on, `preview.png` or the last argument, and touches nothing else.
`shape` leaves the pictures alone and only makes the other two. All of it takes about four minutes.
"""
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
TARGET = HERE.parent / "Sources/HackerZ/Resources/Flat"
PREVIEW, ONLY_SHAPE = "preview" in sys.argv, "shape" in sys.argv
WORK = Path(bpy.app.tempdir)

# How far the large screen leans back. You look at it from straight ahead, so you look down by as much.
LEAN = math.radians(14)
MIDDLE = Vector((0, 0, 0.40))
SCREEN = (0.84, 0.525)
AWAY, SINK = 1.62, 0.07
# What the picture covers, for one metre of distance. Far more than a window shows, for wide ones and for leaning about.
LEFT, RIGHT, BOTTOM, TOP = -1.15, 1.15, -0.66, 0.52
WALL = 0.62

UPRIGHT = Matrix.Rotation(-LEAN, 4, "X")
EYE = MIDDLE + UPRIGHT.to_3x3() @ Vector((0, -AWAY, -SINK))


def seen(point):
    """From here to where the game counts from."""
    x, y, z = UPRIGHT.to_3x3().inverted() @ (Vector(point) - MIDDLE)
    return [round(x, 5), round(z, 5), round(-y, 5)]


# Materials

def matter(name, colour, rough=0.5, metal=0.0, bump=0.0, grain=None, coat=0.0, spread=0.25):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = 0.12
    if grain:
        place = nodes.new("ShaderNodeTexCoord")
        shape = nodes.new("ShaderNodeMapping")
        shape.inputs["Scale"].default_value = grain
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 1
        noise.inputs["Detail"].default_value = 9
        noise.inputs["Roughness"].default_value = 0.62
        links.new(place.outputs["Object"], shape.inputs["Vector"])
        links.new(shape.outputs["Vector"], noise.inputs["Vector"])
        tone = nodes.new("ShaderNodeMapRange")
        tone.inputs["From Min"].default_value, tone.inputs["From Max"].default_value = 0.3, 0.7
        tone.inputs["To Min"].default_value, tone.inputs["To Max"].default_value = 1 - spread * 2, 1 + spread
        links.new(noise.outputs["Fac"], tone.inputs["Value"])
        scale = nodes.new("ShaderNodeVectorMath")
        scale.operation = "SCALE"
        scale.inputs[0].default_value = colour
        links.new(tone.outputs["Result"], scale.inputs["Scale"])
        links.new(scale.outputs["Vector"], shader.inputs["Base Color"])
        wear = nodes.new("ShaderNodeMapRange")
        wear.inputs["From Min"].default_value, wear.inputs["From Max"].default_value = 0.3, 0.7
        wear.inputs["To Min"].default_value, wear.inputs["To Max"].default_value = rough * 1.35, rough * 0.75
        links.new(noise.outputs["Fac"], wear.inputs["Value"])
        links.new(wear.outputs["Result"], shader.inputs["Roughness"])
        if bump:
            relief = nodes.new("ShaderNodeBump")
            relief.inputs["Strength"].default_value = bump
            relief.inputs["Distance"].default_value = 0.002
            links.new(noise.outputs["Fac"], relief.inputs["Height"])
            links.new(relief.outputs["Normal"], shader.inputs["Normal"])
    return made


def glow(name, colour, strength):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0.01, 0.01, 0.01, 1)
    shader.inputs["Emission Color"].default_value = (*colour, 1)
    shader.inputs["Emission Strength"].default_value = strength
    return made


# Shapes

class Room:
    """Every thing belongs to a layer: `front` stands on the desk, `back` is the wall, `light` only shines."""

    def __init__(self):
        self.layers = {"front": [], "back": [], "light": []}
        # Which light a shining thing belongs to.
        self.lights = {"lamp": [], "screens": [], "city": [], "neon": []}

    def keep(self, thing, layer, light=None):
        self.layers[layer].append(thing)
        if light:
            self.lights[light].append(thing)
        return thing

    def mesh(self, name, shape, stuff, layer="front", light=None, place=None, smooth=True):
        mesh = bpy.data.meshes.new(name)
        for face in shape.faces:
            face.smooth = smooth
        shape.to_mesh(mesh)
        shape.free()
        if smooth:
            mesh.set_sharp_from_angle(angle=math.radians(30))
        mesh.materials.append(stuff)
        thing = bpy.data.objects.new(name, mesh)
        thing.matrix_world = place or Matrix()
        bpy.context.scene.collection.objects.link(thing)
        return self.keep(thing, layer, light)

    def box(self, name, size, at, stuff, layer="front", light=None, turn=(0, 0, 0), bevel=0.0, within=None):
        shape = bmesh.new()
        bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Diagonal((*size, 1)))
        if bevel:
            bmesh.ops.bevel(shape, geom=shape.edges[:], offset=min(bevel, min(size) * 0.45), segments=3, profile=0.6, affect="EDGES")
        place = Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4()
        return self.mesh(name, shape, stuff, layer, light, (within or Matrix()) @ place)

    def turned(self, name, outline, at, stuff, layer="front", sides=64, turn=(0, 0, 0), light=None, within=None):
        """Turned on a lathe. The outline is a list of (radius, height)."""
        shape = bmesh.new()
        rows = []
        for radius, height in outline:
            rows.append([shape.verts.new((radius * math.cos(s / sides * math.tau), radius * math.sin(s / sides * math.tau), height)) for s in range(sides)])
        for low, high in zip(rows, rows[1:]):
            for s in range(sides):
                shape.faces.new((low[s], low[(s + 1) % sides], high[(s + 1) % sides], high[s]))
        shape.faces.new(rows[0][::-1])
        shape.faces.new(rows[-1])
        bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
        place = Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4()
        return self.mesh(name, shape, stuff, layer, light, (within or Matrix()) @ place)

    def cable(self, name, points, thick, stuff, layer="front", steps=12):
        curve = bpy.data.curves.new(name, "CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = thick
        curve.bevel_resolution = 4 if steps > 4 else 1
        curve.resolution_u = steps
        line = curve.splines.new("BEZIER")
        line.bezier_points.add(len(points) - 1)
        for knot, point in zip(line.bezier_points, points):
            knot.co = point
            knot.handle_left_type = knot.handle_right_type = "AUTO"
        curve.materials.append(stuff)
        thing = bpy.data.objects.new(name, curve)
        bpy.context.scene.collection.objects.link(thing)
        # The game wants shapes, not curves.
        solid = bpy.data.objects.new(name, bpy.data.meshes.new_from_object(thing.evaluated_get(bpy.context.evaluated_depsgraph_get())))
        bpy.context.scene.collection.objects.link(solid)
        bpy.data.objects.remove(thing)
        return self.keep(solid, layer)


def monitor(room, size, place, stuff, thick=0.034, rim=0.013, chin=0.02, is_open=False, power=1.0):
    """Only a frame, if the screen is a way out. Otherwise there is dark glass in it."""
    (wide, high), (body, glass) = size, stuff
    outer_w, outer_h = wide + rim * 2, high + rim + chin
    drop = (rim - chin) / 2
    for name, piece, at in (("top", (outer_w, thick, rim), (0, thick / 2, high / 2 + rim / 2)), ("chin", (outer_w, thick, chin), (0, thick / 2, -high / 2 - chin / 2)),
                            ("left", (rim, thick, outer_h), (-wide / 2 - rim / 2, thick / 2, drop)), ("right", (rim, thick, outer_h), (wide / 2 + rim / 2, thick / 2, drop))):
        room.box("frame_" + name, piece, at, body, bevel=0.004, within=place)
    if not is_open:
        room.box("glass", (wide, 0.004, high), (0, 0.006, 0), glass, within=place)
        room.box("shell", (outer_w * 0.92, 0.05, outer_h * 0.9), (0, thick + 0.02, 0), body, bevel=0.02, within=place)
    shine = room.box("shine", (wide * 0.98, 0.001, high * 0.98), (0, -0.002, 0), glow("shine", (0.75, 0.95, 1.0), power), "light", "screens", within=place)
    shine.visible_camera = False
    return [seen(place @ Vector((x * wide / 2, 0, z * high / 2))) for x, z in ((-1, 1), (1, 1), (1, -1), (-1, -1))]


def flat_quad(x0, x1, y0, y1, z, turn=0.0, slope=0.0):
    """The corners of something that lies on the desk, from the far left one onwards."""
    middle = Vector(((x0 + x1) / 2, (y0 + y1) / 2, z))
    turned = Euler((slope, 0, turn)).to_matrix()
    return [seen(middle + turned @ Vector((x * (x1 - x0) / 2, y * (y1 - y0) / 2, 0))) for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))]


# The keyboard

def outline_of(points, by=0.0):
    """The same outline, smaller by so much on every side. Counted against the clock."""
    if not by:
        return [Vector(point) for point in points]
    result = []
    for index, point in enumerate(points):
        here, last, following = Vector(point), Vector(points[index - 1]), Vector(points[(index + 1) % len(points)])
        a, b = (here - last).normalized(), (following - here).normalized()
        a, b = Vector((-a.y, a.x)), Vector((-b.y, b.x))
        result.append(here + (a + b) * by / max(1 + a.dot(b), 0.3))
    return result


def layered(layers, cuts=0.0, height=None):
    """A solid out of outlines at several heights. `height` bends it, for which it needs `cuts` that far apart."""
    shape = bmesh.new()
    rows = [[shape.verts.new((point[0], point[1], z)) for point in outline] for outline, z in layers]
    count = len(rows[0])
    for low, high in zip(rows, rows[1:]):
        for index in range(count):
            shape.faces.new((low[index], low[(index + 1) % count], high[(index + 1) % count], high[index]))
    shape.faces.new(rows[0][::-1])
    shape.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
    if height:
        for axis in (0, 1):
            low, high = min(v.co[axis] for v in shape.verts), max(v.co[axis] for v in shape.verts)
            for step in range(1, int((high - low) / cuts) + 1):
                at, along = [0, 0, 0], [0, 0, 0]
                at[axis], along[axis] = low + step * cuts, 1
                bmesh.ops.bisect_plane(shape, geom=shape.verts[:] + shape.edges[:] + shape.faces[:], plane_co=at, plane_no=along)
        for corner in shape.verts:
            corner.co.z += height(corner.co.x, corner.co.y)
    return shape


def carved(shape, cutters):
    """What is left of a solid without the others."""
    def thing_of(part):
        mesh = bpy.data.meshes.new("part")
        part.to_mesh(mesh)
        part.free()
        thing = bpy.data.objects.new("part", mesh)
        bpy.context.scene.collection.objects.link(thing)
        return thing
    body, others = thing_of(shape), [thing_of(cutter) for cutter in cutters]
    for other in others:
        cut = body.modifiers.new("cut", "BOOLEAN")
        cut.operation, cut.solver, cut.object = "DIFFERENCE", "EXACT", other
    left = bmesh.new()
    left.from_mesh(bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get())))
    for thing in [body] + others:
        bpy.data.objects.remove(thing)
    return left


def cap_of(wide, deep, tall, taper=1.0):
    """A key, narrower at the top. `taper` is how wide the near end is, compared with the far one."""
    cap = bmesh.new()
    bmesh.ops.create_cube(cap, size=1, matrix=Matrix.Diagonal((wide, deep, tall, 1)))
    for corner in cap.verts:
        if corner.co.y < 0:
            corner.co.x *= taper
        if corner.co.z > 0:
            corner.co.x -= math.copysign(0.0026, corner.co.x)
            corner.co.y -= math.copysign(0.0024, corner.co.y) - 0.0007
    bmesh.ops.bevel(cap, geom=cap.edges[:], offset=0.0013, segments=2, profile=0.6, affect="EDGES")
    return cap


def keyboard(room, shell, hide, caps, steel, rubber):
    """Everything is made for the right hand, x from the middle outwards and y away from you, and mirrored for the left."""
    pitch, row = 0.0240, 0.0232
    # For every finger: how far its column is moved, and its first and last row. 0 is where the fingers rest.
    columns = [(-0.001, -1, 1), (0.003, -1, 2), (0.0125, -1, 2), (0.0075, -1, 2), (-0.004, -1, 2), (-0.010, -1, 1)]
    inside, rest = 0.066, 0.137
    middle = inside + pitch * 3

    def hollow(x, y):
        """How the keys follow the fingers: lowest where they rest, higher all around."""
        across, along = min(abs(x - middle), 0.078), y - rest
        return across**2 / 0.40 + along**2 / 0.19

    def surface(x, y):
        """The shell goes along with it, and falls towards the palm."""
        edge = rest - 0.036
        if y > edge:
            return hollow(x, y)
        return hollow(x, edge) * (1 - 0.6 * min(1, (edge - y) / 0.05)) - (edge - y) * 0.075

    outline = [(0.030, 0.0), (0.198, 0.0), (0.221, 0.026), (0.221, 0.158), (0.204, 0.196), (0.152, 0.224), (0.098, 0.224), (0.046, 0.204), (0.020, 0.158), (0.010, 0.088), (0.010, 0.022)]
    gap = 0.0017
    upper, lower = [], []
    for index, (shift, first, last) in enumerate(columns):
        x0, x1 = inside + index * pitch, inside + (index + 1) * pitch
        x0, x1 = x0 - (gap if index == 0 else 0), x1 + (gap if index == len(columns) - 1 else 0)
        low, high = rest + shift + (first - 0.5) * row - gap, rest + shift + (last + 0.5) * row + gap
        lower += [(x0, low), (x1, low)]
        upper += [(x0, high), (x1, high)]
    well = lower + upper[::-1]

    # The thumb turns around here, and its keys stand around it like a fan.
    pivot, near, far, turns = Vector((0.128, 0.012)), 0.056, 0.086, (104, 126, 148, 170)

    def around(angle, radius):
        return (pivot.x + radius * math.cos(math.radians(angle)), pivot.y + radius * math.sin(math.radians(angle)))
    steps = [turns[0] - 11.5 + (turns[-1] - turns[0] + 23) * step / 12 for step in range(13)]
    fan = [around(angle, far + gap) for angle in steps] + [around(angle, near - gap) for angle in reversed(steps)]

    def sunk(points, deep):
        return layered([(points, -deep), (points, 0.05)], 0.008, lambda x, y: surface(x, y))

    pad = [around(angle, near - 0.008) for angle in (97, 115, 133, 151, 168)] + [(0.082, 0.0075), (0.194, 0.0075), (0.2125, 0.029), (0.2125, 0.092), (0.200, 0.0965), (0.140, 0.0965)]

    # Lower outside than in the middle, and turned a little, the way the arms come in. A bit larger than life, like the notebook.
    corner, size = Matrix.Translation((-0.221, 0, 0)), Matrix.Scale(1.12, 4)
    hand = Matrix.Translation((0.262, -0.532, 0.0185)) @ Euler((0.045, 0, 0.115)).to_matrix().to_4x4() @ Matrix.Rotation(math.radians(15), 4, "Y") @ size @ corner
    flat = Matrix.Translation((0.262, -0.532, 0.003)) @ Matrix.Rotation(0.115, 4, "Z") @ size @ corner
    ends = {}
    for side in (-1, 1):
        mirror = Matrix.Diagonal((side, 1, 1, 1))

        def put(name, shape, stuff, place, light=None, smooth=True):
            shape.transform(mirror @ place)
            if side < 0:
                bmesh.ops.reverse_faces(shape, faces=shape.faces[:])
            return room.mesh(name, shape, stuff, light=light, smooth=smooth)
        body = layered([(outline_of(outline, 0.006), -0.0165), (outline_of(outline, 0.001), -0.012), (outline, -0.0045), (outline_of(outline, 0.0045), 0)], 0.008, surface)
        put("shell", carved(body, [sunk(well, 0.0095), sunk(fan, 0.0085)]), shell, hand)
        for points, deep in ((well, 0.0092), (fan, 0.0082)):
            put("under", layered([(outline_of(points, 0.0006), -deep), (outline_of(points, 0.0006), -deep + 0.0004)], 0.008, surface), glow("under", (0.25, 0.85, 1.0), 0.65), hand, "screens")
        put("pad", layered([(pad, -0.002), (pad, 0.0022), (outline_of(pad, 0.0035), 0.0048)], 0.008, surface), hide, hand)

        for index, (shift, first, last) in enumerate(columns):
            for number in range(first, last + 1):
                x, y = inside + (index + 0.5) * pitch, rest + shift + number * row
                slope = Euler((math.atan((y - rest) / 0.095), -math.atan((x - middle) / 0.20), 0)).to_matrix().to_4x4()
                kind = "home" if number == 0 and 1 <= index <= 4 else "accent" if (side, index, number) == (-1, 5, 1) else "key"
                put("key", cap_of(pitch - 0.0022, row - 0.0022, 0.0125), caps[kind], hand @ Matrix.Translation((x, y, hollow(x, y) + 0.0010)) @ slope)
        for index, angle in enumerate(turns):
            x, y = around(angle, (near + far) / 2)
            wide = 2 * far * math.sin(math.radians(11)) - 0.0024
            kind = "accent" if (side, index) == (1, 1) else "key"
            put("key", cap_of(wide, far - near - 0.0016, 0.0125, (near / far)), caps[kind], hand @ Matrix.Translation((x, y, surface(x, y) + 0.0018)) @ Matrix.Rotation(math.radians(angle - 90), 4, "Z"))

        # What holds it up: a plate, and two legs on the inner side
        foot = [(0.050, 0.030), (0.205, 0.030), (0.215, 0.045), (0.215, 0.160), (0.200, 0.185), (0.060, 0.185), (0.044, 0.165), (0.040, 0.045)]
        put("foot", layered([(foot, 0), (foot, 0.003), (outline_of(foot, 0.0015), 0.0045)]), rubber, flat)
        for y in (0.055, 0.150):
            top, bottom = hand @ Vector((0.050, y, -0.010)), flat @ Vector((0.075, y, 0.004))
            way = top - bottom
            leg = bmesh.new()
            bmesh.ops.create_cube(leg, size=1, matrix=Matrix.Diagonal((0.006, 0.022, way.length, 1)))
            bmesh.ops.bevel(leg, geom=leg.edges[:], offset=0.0015, segments=2, affect="EDGES")
            put("leg", leg, steel, Matrix.Translation((top + bottom) / 2) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4())
        lamp = bmesh.new()
        bmesh.ops.create_cube(lamp, size=1, matrix=Matrix.Diagonal((0.0025, 0.016, 0.001, 1)))
        put("sign", lamp, glow("sign", (0.3, 1.0, 0.8), 7), hand @ Matrix.Translation((0.032, 0.140, surface(0.032, 0.140) + 0.0004)), "screens")
        ends[side] = mirror @ hand @ Vector((0.034, 0.182, 0.004))

    # The cord, wound up like the one of an old telephone
    start, end, loops, points = ends[-1], ends[1], 17, []
    for step in range(loops * 8 + 1):
        t = step / (loops * 8)
        bow = math.sin(math.pi * t)
        at = start.lerp(end, t) + Vector((0, 0.045 * bow, -0.043 * bow**0.7))
        wide, turn = 0.0052 * min(1, 9 * t, 9 * (1 - t)), t * loops * math.tau
        points.append(at + Vector((0, math.cos(turn) * wide, math.sin(turn) * wide)))
    room.cable("cord", points, 0.0015, rubber, steps=2)
    room.cable("lead", [ends[1] + Vector((0.022, 0.006, -0.004)), ends[1] + Vector((0.03, 0.05, -0.045)), (0.09, -0.20, 0.004), (0.02, -0.11, 0.004), (0.1, 0.05, 0.004)], 0.0026, rubber)


def build():
    room, dice = Room(), random.Random(26)
    spots = {}
    wood = matter("wood", (0.105, 0.058, 0.038), 0.42, grain=(2.2, 46, 46), bump=0.25, coat=0.08, spread=0.34)
    black = matter("black", (0.028, 0.032, 0.04), 0.42, metal=0.35, grain=(90, 90, 90), bump=0.06, spread=0.12)
    old = matter("old", (0.085, 0.08, 0.075), 0.55, grain=(60, 60, 60), bump=0.1, spread=0.2)
    steel = matter("steel", (0.2, 0.21, 0.24), 0.32, metal=0.95, grain=(30, 30, 200), bump=0.08, spread=0.15)
    glass = matter("glass", (0.006, 0.008, 0.011), 0.12, coat=0.4)
    # Behind what the game writes on it.
    dark = matter("dark", (0.004, 0.005, 0.007), 1.0)
    dark.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0
    brass = matter("brass", (0.36, 0.2, 0.09), 0.34, metal=0.9, grain=(50, 50, 50), spread=0.25)
    clay = matter("clay", (0.33, 0.075, 0.05), 0.3, grain=(28, 28, 28), bump=0.08, coat=0.5, spread=0.12)
    paper = matter("paper", (0.62, 0.55, 0.42), 0.85, grain=(16, 16, 16), spread=0.1)
    key = matter("key", (0.022, 0.025, 0.031), 0.5, grain=(120, 120, 120), bump=0.08, spread=0.1)
    accent = matter("accent", (0.42, 0.11, 0.05), 0.5)
    rubber = matter("rubber", (0.014, 0.014, 0.017), 0.62)
    plaster = matter("plaster", (0.085, 0.075, 0.09), 0.85, grain=(5, 5, 5), bump=0.4, spread=0.3)
    frame = matter("frame", (0.045, 0.045, 0.055), 0.5, metal=0.3, grain=(24, 24, 24), bump=0.1, spread=0.25)

    # The desk
    room.box("desk", (3.6, 1.45, 0.045), (0, -0.42, -0.0225), wood, bevel=0.006)
    room.box("mat", (0.62, 0.30, 0.003), (0, -0.42, 0.0015), rubber, bevel=0.001)

    # Three screens
    place = Matrix.Translation(MIDDLE) @ UPRIGHT
    spots["center"] = monitor(room, SCREEN, place, (black, glass), is_open=True, power=2.6)
    room.box("led", (0.016, 0.002, 0.0025), (0.395, -0.001, -0.2735), glow("led", (0.3, 1.0, 0.8), 14), light="screens", within=place)
    room.box("neck", (0.07, 0.03, 0.24), (0, 0.13, 0.14), black, bevel=0.008, turn=(-0.18, 0, 0))
    room.turned("foot", [(0.13, 0), (0.135, 0.004), (0.13, 0.012), (0.05, 0.016)], (0, 0.09, 0), black)
    for name, side in (("left", -1), ("right", 1)):
        place = Matrix.Translation((side * 0.705, -0.17, 0.345 if side < 0 else 0.36)) @ Euler((-0.16, 0, side * -0.46)).to_matrix().to_4x4()
        spots[name] = monitor(room, (0.40, 0.25), place, (old if side < 0 else black, dark), thick=0.04 if side < 0 else 0.026, rim=0.017 if side < 0 else 0.009, chin=0.028 if side < 0 else 0.015, power=1.7)
        foot = place @ Vector((0, 0.085, 0))
        room.box("neck", (0.045, 0.022, foot.z - 0.03), (foot.x, foot.y, foot.z / 2), old if side < 0 else black, bevel=0.006, turn=(0, 0, side * -0.46))
        room.turned("foot", [(0.085, 0), (0.09, 0.004), (0.085, 0.012), (0.03, 0.016)], (foot.x, foot.y, 0), old if side < 0 else black)

    # The keyboard: two halves that Z built, and a cord between them that has seen a telephone
    shell = matter("shell", (0.105, 0.110, 0.120), 0.40, metal=0.6, grain=(150, 150, 150), bump=0.05, spread=0.07)
    hide = matter("hide", (0.088, 0.020, 0.013), 0.5, grain=(260, 260, 260), bump=0.5, spread=0.16)
    bone = matter("bone", (0.50, 0.47, 0.40), 0.5, grain=(60, 60, 60), spread=0.08)
    keyboard(room, shell, hide, {"key": key, "home": bone, "accent": accent}, steel, rubber)

    # The deck: what Z would carry out of a fire
    deck = Matrix.Translation((0.60, -0.40, 0)) @ Euler((0, 0, -0.10)).to_matrix().to_4x4()
    shape = bmesh.new()
    bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Diagonal((0.36, 0.215, 0.05, 1)))
    for corner in shape.verts:
        if corner.co.z > 0 and corner.co.y < 0:
            corner.co.z -= 0.026
        if corner.co.z > 0:
            corner.co.x *= 0.965
    bmesh.ops.bevel(shape, geom=shape.edges[:], offset=0.005, segments=3, profile=0.6, affect="EDGES")
    room.mesh("deck", shape, black, place=deck @ Matrix.Translation((0, 0, 0.027)))
    slope = math.atan2(0.026, 0.215)
    top = deck @ Matrix.Translation((0, 0, 0.0392)) @ Euler((slope, 0, 0)).to_matrix().to_4x4()
    for index in range(9):
        room.box("vent", (0.005, 0.052, 0.004), (-0.148 + index * 0.0105, 0.058, 0.0002), rubber, bevel=0.0015, within=top)
    room.box("plate", (0.31, 0.088, 0.0016), (0, -0.046, 0.0002), glass, bevel=0.0006, within=top)
    for index in range(4):
        room.box("slot", (0.034, 0.05, 0.006), (0.0 + index * 0.0425, 0.058, 0.0004), rubber if index else steel, bevel=0.0015, within=top)
    for x in (-0.166, 0.166):
        for y in (-0.094, 0.094):
            room.turned("screw", [(0.0036, 0), (0.0036, 0.0012), (0.003, 0.0016)], (x, y, 0), steel, sides=16, within=top)
    spots["deck"] = [seen(top @ Vector((x * 0.155, -0.046 + y * 0.044, 0.0012))) for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
    spots["deckBody"] = [seen(top @ Vector((x * 0.18, y * 0.108, 0))) for x, y in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
    for shift, thick in ((0.1, 0.004), (0.125, 0.0032), (0.146, 0.0025)):
        start = deck @ Vector((shift, 0.105, 0.028))
        room.cable("line", [start, start + Vector((0.01, 0.06, -0.018)), (0.52 + shift, -0.12, 0.004), (0.34 + shift, 0.06, 0.004), (0.25 + shift, 0.29, 0.004)], thick, rubber)

    # The lamp: a brass cone on a bent arm
    head = Matrix.Translation((-0.515, -0.10, 0.665)) @ Euler((-0.34, 0.10, 0)).to_matrix().to_4x4()
    outline = [(0.118, 0), (0.121, 0.002), (0.112, 0.012), (0.05, 0.092), (0.036, 0.104), (0.03, 0.135), (0.022, 0.142)]
    shape = bmesh.new()
    sides = 72
    rows = []
    for radius, height in outline + [(radius - 0.004, height - 0.002) for radius, height in reversed(outline[2:5])]:
        rows.append([shape.verts.new((radius * math.cos(s / sides * math.tau), radius * math.sin(s / sides * math.tau), height)) for s in range(sides)])
    for low, high in zip(rows, rows[1:] + rows[:1]):
        for s in range(sides):
            shape.faces.new((low[s], low[(s + 1) % sides], high[(s + 1) % sides], high[s]))
    shape.faces.new(rows[6])
    bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
    room.mesh("shade", shape, brass, place=head)
    room.turned("bulb", [(0.012, 0.09), (0.03, 0.06), (0.034, 0.04), (0.026, 0.02), (0.01, 0.012)], (0, 0, 0), glow("bulb", (1.0, 0.62, 0.3), 34), sides=32, light="lamp", within=head).visible_shadow = False
    joint = head @ Vector((0, 0, 0.142))
    elbow, base = Vector((-1.02, 0.02, 0.70)), Vector((-0.98, 0.08, 0.0))
    room.cable("arm", [joint, joint + Vector((-0.03, 0.01, 0.045)), joint + Vector((-0.12, 0.02, 0.055)), elbow + Vector((0.05, 0, 0.075)), elbow, base + Vector((0, 0, 0.2)), base + Vector((0, 0, 0.01))], 0.0075, brass)
    room.turned("base", [(0.095, 0), (0.1, 0.005), (0.098, 0.018), (0.06, 0.03), (0.012, 0.036)], base, brass)
    spots["lamp"] = [seen(head @ Vector(at)) for at in ((-0.125, 0, 0.15), (0.125, 0, 0.15), (0.125, 0, -0.01), (-0.125, 0, -0.01))]

    # A mug, a notebook, books, and what is left of dinner
    mug = Vector((-0.335, -0.385, 0))
    room.turned("mug", [(0.034, 0), (0.0365, 0.003), (0.04, 0.09), (0.0405, 0.094), (0.038, 0.094), (0.0365, 0.09), (0.034, 0.012)], mug, clay)
    room.turned("coffee", [(0.0365, 0.078), (0.0364, 0.0785)], mug, matter("coffee", (0.02, 0.009, 0.004), 0.08))
    room.cable("handle", [mug + Vector((0.037, -0.005, 0.078)), mug + Vector((0.066, -0.012, 0.07)), mug + Vector((0.068, -0.012, 0.035)), mug + Vector((0.036, -0.005, 0.02))], 0.0052, clay)
    sign = [(-0.011, 0.066), (0.011, 0.066), (-0.011, 0.034), (0.011, 0.034)]
    pale = matter("pale", (0.75, 0.55, 0.36), 0.5)
    for a, b in zip(sign, sign[1:]):
        points = []
        for step in range(7):
            x, z = a[0] + (b[0] - a[0]) * step / 6, a[1] + (b[1] - a[1]) * step / 6
            angle, radius = -math.pi / 2 + 0.12 + x / 0.0385, 0.0366 + z * 0.037 + 0.0012
            points.append(mug + Vector((radius * math.cos(angle), radius * math.sin(angle), z)))
        room.cable("sign", points, 0.0021, pale)
    spots["mug"] = [seen(mug + Vector(at)) for at in ((-0.045, 0, 0.1), (0.07, 0, 0.1), (0.07, 0, 0), (-0.045, 0, 0))]

    note = (-0.80, -0.50, -0.505, -0.305)
    turn = 0.16
    middle = Vector(((note[0] + note[1]) / 2, (note[2] + note[3]) / 2, 0))
    room.box("cover", (0.312, 0.212, 0.004), middle + Vector((0, 0, 0.002)), rubber, bevel=0.002, turn=(0, 0, turn))
    for side in (-1, 1):
        room.box("pages", (0.148, 0.2, 0.006), middle + Euler((0, 0, turn)).to_matrix() @ Vector((side * 0.0755, 0, 0.007)), paper, bevel=0.002, turn=(0, side * 0.012, turn))
    room.cable("pen", [middle + Vector((0.165, -0.06, 0.006)), middle + Vector((0.185, 0.07, 0.006))], 0.0042, steel)
    spots["notebook"] = flat_quad(*note, 0.0108, turn)

    for index, (size, tone) in enumerate((((0.2, 0.15, 0.028), (0.05, 0.075, 0.1)), ((0.19, 0.14, 0.022), (0.16, 0.05, 0.04)), ((0.17, 0.13, 0.03), (0.04, 0.05, 0.045)))):
        room.box("book", size, (-1.10 + index * 0.008, -0.30, 0.014 + index * 0.027), matter(f"book{index}", tone, 0.6, grain=(30, 30, 30), spread=0.15), bevel=0.003, turn=(0, 0, 0.12 - index * 0.16))
    box = Matrix.Translation((0.415, -0.115, 0)) @ Euler((0, 0, 0.5)).to_matrix().to_4x4()
    shape = bmesh.new()
    bmesh.ops.create_cone(shape, cap_ends=True, segments=4, radius1=0.045, radius2=0.06, depth=0.085, matrix=Matrix.Translation((0, 0, 0.0425)) @ Matrix.Rotation(math.pi / 4, 4, "Z"))
    room.mesh("dinner", shape, matter("carton", (0.5, 0.46, 0.4), 0.7), place=box, smooth=False)
    room.box("print", (0.05, 0.001, 0.03), (0, -0.0375, 0.045), accent, within=box, turn=(-0.13, 0, 0))
    for lean in (0.0, 0.05):
        room.cable("stick", [box @ Vector((0.01, 0.0, 0.03)), box @ Vector((0.05 + lean, 0.03 + lean * 0.4, 0.19))], 0.0027, brass)

    # The wall with its window, as wide as the room
    sill, head_, half = 0.115, 1.52, 2.3
    room.box("wall", (7, 0.16, 1.4), (0, WALL + 0.08, sill - 0.7), plaster, "back")
    room.box("wall", (7, 0.16, 1.2), (0, WALL + 0.08, head_ + 0.6), plaster, "back")
    room.box("sill", (7, 0.22, 0.03), (0, WALL + 0.03, sill + 0.0), frame, "back", bevel=0.006)
    for x in (-1.92, -1.02, 0.62, 1.55):
        room.box("post", (0.05, 0.09, head_ - sill), (x, WALL + 0.08, (sill + head_) / 2), frame, "back", bevel=0.006)
    room.box("rail", (7, 0.05, 0.03), (0, WALL + 0.09, 0.985), frame, "back", bevel=0.005)
    # Blinds, pulled up most of the way and not quite straight
    for index in range(7):
        room.box("blind", (3.1, 0.045, 0.0025), (0.2, WALL - 0.045, 0.90 + index * 0.032 + index * index * 0.001), frame, "back", turn=(0.5, 0.004 * index - 0.012, 0))
    for x in (-0.9, 0.15, 1.2):
        room.cable("cord", [(x, WALL - 0.045, 1.4), (x, WALL - 0.045, 0.89)], 0.0016, rubber, "back")
    room.cable("cord", [(1.02, WALL - 0.05, 1.4), (1.015, WALL - 0.05, 0.7), (1.03, WALL - 0.05, 0.42)], 0.0018, rubber, "back")
    room.box("strip", (3.4, 0.006, 0.005), (0.05, WALL - 0.083, sill + 0.004), glow("strip", (1.0, 0.16, 0.2), 5), "back", "neon")
    for x in (-2.6, 2.6):
        room.box("side", (0.1, 4, 4), (x, -1, 0.8), plaster, "back")
    for index, x in enumerate((0.98, 1.10, 1.19)):
        room.cable("wire", [(x, WALL - 0.02, 1.5), (x + 0.02, WALL - 0.03, 0.9), (x - 0.06 + index * 0.03, WALL - 0.06, 0.45), (x - 0.12, WALL - 0.1, 0.13)], 0.006 - index * 0.001, rubber, "back")

    # What shines in from outside. The picture of the city is added later, see `outside`.
    def area(name, light, colour, power, size, at, to):
        lamp = bpy.data.lights.new(name, "AREA")
        lamp.shape, lamp.size, lamp.size_y, lamp.energy, lamp.color = "RECTANGLE", size[0], size[1], power, colour
        thing = bpy.data.objects.new(name, lamp)
        thing.matrix_world = Matrix.Translation(at) @ (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_matrix().to_4x4()
        bpy.context.scene.collection.objects.link(thing)
        thing.visible_camera = False
        room.keep(thing, "light", light)
    area("night", "city", (0.36, 0.45, 1.0), 26, (4.2, 1.2), (0, 1.35, 1.3), (0, -0.5, 0.0))
    area("fill", "city", (0.4, 0.42, 0.8), 1.6, (2.6, 1.8), (0, -2.6, 2.2), (0, 0, 0.2))
    area("pink", "neon", (1.0, 0.12, 0.42), 11, (0.35, 1.1), (1.75, 1.3, 1.05), (0.1, -0.5, 0.05))
    area("violet", "neon", (0.5, 0.16, 1.0), 9, (0.35, 1.1), (-1.75, 1.35, 1.05), (-0.2, -0.5, 0.05))
    bulb = bpy.data.lights.new("bulb", "SPOT")
    bulb.energy, bulb.color, bulb.spot_size, bulb.spot_blend, bulb.shadow_soft_size = 34, (1.0, 0.56, 0.24), math.radians(128), 0.8, 0.03
    thing = bpy.data.objects.new("bulb_light", bulb)
    thing.matrix_world = head @ Matrix.Translation((0, 0, 0.045))
    bpy.context.scene.collection.objects.link(thing)
    room.keep(thing, "light", "lamp")
    return room, spots


# The city

def city():
    """Kessel at night, as seen from up here. Nothing but light, so it needs no lamps."""
    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    dice = random.Random(9)
    fog = (0.026, 0.032, 0.080)

    def wall(name, lit, tones, scale):
        """Windows by the hundreds, and mist in front of them."""
        made = bpy.data.materials.new(name)
        made.use_nodes = True
        nodes, links = made.node_tree.nodes, made.node_tree.links
        nodes.clear()

        def node(kind, **values):
            new = nodes.new(kind)
            for key, value in values.items():
                setattr(new, key, value)
            return new

        def sums(kind, *inputs):
            new = node("ShaderNodeMath", operation=kind)
            for index, value in enumerate(inputs):
                if isinstance(value, (int, float)):
                    new.inputs[index].default_value = value
                else:
                    links.new(value, new.inputs[index])
            return new.outputs[0]
        place = node("ShaderNodeUVMap")
        split = node("ShaderNodeSeparateXYZ")
        links.new(place.outputs[0], split.inputs[0])
        u, v = sums("MULTIPLY", split.outputs[0], scale[0]), sums("MULTIPLY", split.outputs[1], scale[1])
        cell = node("ShaderNodeCombineXYZ")
        links.new(sums("FLOOR", u), cell.inputs[0])
        links.new(sums("FLOOR", v), cell.inputs[1])
        luck = node("ShaderNodeTexWhiteNoise", noise_dimensions="3D")
        links.new(cell.outputs[0], luck.inputs[0])
        floor_ = node("ShaderNodeTexWhiteNoise", noise_dimensions="1D")
        links.new(sums("FLOOR", v), floor_.inputs["W"])
        inside = sums("MULTIPLY", sums("MULTIPLY", sums("GREATER_THAN", sums("FRACT", u), 0.22), sums("LESS_THAN", sums("FRACT", u), 0.8)),
                      sums("MULTIPLY", sums("GREATER_THAN", sums("FRACT", v), 0.3), sums("LESS_THAN", sums("FRACT", v), 0.72)))
        share = sums("ADD", lit, sums("MULTIPLY", sums("GREATER_THAN", floor_.outputs[0], 0.86), 0.4))
        on = sums("MULTIPLY", inside, sums("LESS_THAN", luck.outputs[0], share))
        ramp = node("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = "CONSTANT"
        ramp.color_ramp.elements[0].color = (*tones[0], 1)
        ramp.color_ramp.elements[1].color = (*tones[1], 1)
        ramp.color_ramp.elements[1].position = 0.55
        extra = ramp.color_ramp.elements.new(0.86)
        extra.color = (*tones[2], 1)
        links.new(luck.outputs[1], ramp.inputs[0])
        bright = sums("MULTIPLY", on, sums("ADD", 0.25, sums("MULTIPLY", floor_.outputs[0], 0.9)))
        lamp = node("ShaderNodeVectorMath", operation="SCALE")
        links.new(ramp.outputs[0], lamp.inputs[0])
        links.new(bright, lamp.inputs["Scale"])
        skin = node("ShaderNodeVectorMath", operation="ADD")
        links.new(lamp.outputs[0], skin.inputs[0])
        skin.inputs[1].default_value = (0.0045, 0.005, 0.012)
        depth = node("ShaderNodeCameraData")
        high = node("ShaderNodeSeparateXYZ")
        links.new(node("ShaderNodeNewGeometry").outputs["Position"], high.inputs[0])
        # Thicker near the streets, which light it up from below.
        thick = sums("ADD", 0.0032, sums("MULTIPLY", 0.007, sums("EXPONENT", sums("MULTIPLY", sums("ADD", high.outputs[2], 60.0), -0.022))))
        share = sums("SUBTRACT", 1.0, sums("EXPONENT", sums("MULTIPLY", depth.outputs["View Z Depth"], sums("MULTIPLY", thick, -1.0))))
        mist = node("ShaderNodeMix", data_type="RGBA")
        links.new(share, mist.inputs[0])
        links.new(skin.outputs[0], mist.inputs[6])
        glowing = node("ShaderNodeMix", data_type="RGBA")
        links.new(sums("EXPONENT", sums("MULTIPLY", sums("ADD", high.outputs[2], 62.0), -0.032)), glowing.inputs[0])
        glowing.inputs[6].default_value = (*fog, 1)
        glowing.inputs[7].default_value = (0.24, 0.085, 0.10, 1)
        links.new(glowing.outputs[2], mist.inputs[7])
        shine = node("ShaderNodeEmission")
        links.new(mist.outputs[2], shine.inputs[0])
        links.new(shine.outputs[0], node("ShaderNodeOutputMaterial").inputs[0])
        return made
    warm, cool, pink = (1.0, 0.55, 0.22), (0.4, 0.75, 1.0), (1.0, 0.25, 0.4)
    walls = [wall("a", 0.20, (warm, cool, pink), (0.42, 0.30)), wall("b", 0.12, (cool, warm, cool), (0.30, 0.30)), wall("c", 0.30, (warm, warm, cool), (0.55, 0.30)), wall("d", 0.07, (pink, cool, warm), (0.36, 0.30))]

    def tower(x, y, wide, deep, low, high, stuff, turn=0.0):
        shape = bmesh.new()
        bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Translation((x, y, (low + high) / 2)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Diagonal((wide, deep, high - low, 1)))
        layer = shape.loops.layers.uv.new("st")
        shift = dice.uniform(0, 900)
        for face in shape.faces:
            normal = face.normal
            along = Vector((-normal.y, normal.x, 0)) if abs(normal.z) < 0.5 else None
            for loop in face.loops:
                loop[layer].uv = (loop.vert.co.dot(along) + shift, loop.vert.co.z + 500) if along else (0.05, 0.05)
        mesh = bpy.data.meshes.new("tower")
        shape.to_mesh(mesh)
        shape.free()
        mesh.materials.append(stuff)
        thing = bpy.data.objects.new("tower", mesh)
        bpy.context.scene.collection.objects.link(thing)
    signs = []
    for ring, (count, near, far, low, high) in enumerate(((13, 62, 88, -48, 4), (22, 120, 175, -45, 38), (34, 215, 320, -30, 88), (46, 400, 640, 0, 190))):
        for index in range(count):
            angle = math.radians(-72 + 144 * (index + dice.uniform(0.15, 0.85)) / count)
            out = dice.uniform(near, far)
            x, y = out * math.sin(angle), out * math.cos(angle)
            wide, deep = dice.uniform(13, 25) * (1 + ring * 0.42), dice.uniform(12, 22) * (1 + ring * 0.42)
            top = low + (high - low) * dice.random() ** 1.35
            stuff, turn = dice.choice(walls), dice.uniform(-0.5, 0.5)
            tower(x, y, wide, deep, -160, top, stuff, turn)
            if dice.random() < 0.6:
                more = dice.uniform(4, 16) * (1 + ring * 0.5)
                tower(x, y, wide * 0.6, deep * 0.6, top, top + more, stuff, turn)
                top += more
            if dice.random() < 0.55:
                mast = dice.uniform(5, 16) * (1 + ring * 0.4)
                tower(x, y, 0.35 * (1 + ring), 0.35 * (1 + ring), top, top + mast, walls[3])
                shape = bmesh.new()
                bmesh.ops.create_icosphere(shape, subdivisions=2, radius=0.5 * (1 + ring), matrix=Matrix.Translation((x, y, top + mast)))
                mesh = bpy.data.meshes.new("tip")
                shape.to_mesh(mesh)
                shape.free()
                mesh.materials.append(glow("tip", (1.0, 0.08, 0.08), 5))
                bpy.context.scene.collection.objects.link(bpy.data.objects.new("tip", mesh))
            if ring < 2 and dice.random() < 0.72:
                signs.append((x, y, wide, deep, top, turn, ring))

    # Signs in a script that nobody here can read. That is not the script's fault.
    for index, (x, y, wide, deep, top, turn, ring) in enumerate(signs):
        tone = ((0.1, 0.95, 1.0), (1.0, 0.12, 0.3), (1.0, 0.45, 0.12), (0.75, 0.2, 1.0))[index % 4]
        stuff = glow("sign", tone, 3.4)
        size = dice.uniform(2.6, 4.0) * (1 + ring * 0.7)
        place = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Translation((dice.choice((-0.36, 0.36)) * wide, -deep / 2 - 0.4, top - size * 0.9))
        shape = bmesh.new()

        def stroke(a, b):
            a, b = Vector((a[0], 0, a[1])) * size, Vector((b[0], 0, b[1])) * size
            way = b - a
            bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Translation((a + b) / 2) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Diagonal((0.1 * size, 0.1 * size, way.length + 0.08 * size, 1)))
        letters = dice.randint(3, 6)
        for letter in range(letters):
            down = -letter * 1.25
            for _ in range(dice.randint(3, 5)):
                if dice.random() < 0.55:
                    z = down - dice.choice((0, 0.33, 0.66, 0.95))
                    stroke((dice.choice((-0.4, -0.1)), z), (dice.choice((0.1, 0.4)), z))
                else:
                    across = dice.choice((-0.4, 0, 0.4))
                    stroke((across, down), (across, down - dice.choice((0.5, 0.95))))
        for side in (-0.62, 0.62):
            stroke((side, 0.3), (side, -letters * 1.25))
        shape.transform(place)
        mesh = bpy.data.meshes.new("sign")
        shape.to_mesh(mesh)
        shape.free()
        mesh.materials.append(stuff)
        bpy.context.scene.collection.objects.link(bpy.data.objects.new("sign", mesh))
    world = bpy.context.scene.world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    way, split, ramp = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeSeparateXYZ"), nodes.new("ShaderNodeValToRGB")
    links.new(way.outputs["Generated"], split.inputs[0])
    links.new(split.outputs[2], ramp.inputs[0])
    links.new(ramp.outputs[0], nodes["Background"].inputs[0])
    ramp.color_ramp.elements[0].color = (0.045, 0.040, 0.095, 1)
    ramp.color_ramp.elements[1].color = (0.012, 0.012, 0.040, 1)
    ramp.color_ramp.elements[1].position = 0.45
    nodes["Background"].inputs[1].default_value = 1


# Pictures

def camera(eye):
    lens = bpy.data.cameras.new("camera")
    lens.sensor_fit, lens.sensor_width = "HORIZONTAL", 36
    lens.lens = 36 / (RIGHT - LEFT)
    lens.shift_x, lens.shift_y = (LEFT + RIGHT) / 2 / (RIGHT - LEFT), (BOTTOM + TOP) / 2 / (RIGHT - LEFT)
    lens.clip_start, lens.clip_end = 0.01, 5000
    thing = bpy.data.objects.new("camera", lens)
    thing.matrix_world = Matrix.Translation(eye) @ UPRIGHT @ Matrix.Rotation(math.pi / 2, 4, "X")
    bpy.context.scene.collection.objects.link(thing)
    bpy.context.scene.camera = thing


def render(name, width, samples, clear=True):
    """Returns the light as numbers, bottom row first, with how much is covered in the last one."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    settings = bpy.context.preferences.addons["cycles"].preferences
    settings.compute_device_type = "METAL"
    settings.get_devices()
    for device in settings.devices:
        device.use = True
    scene.cycles.device = "GPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 7
    scene.cycles.sample_clamp_indirect = 4
    scene.render.film_transparent = clear
    scene.render.resolution_x, scene.render.resolution_y = width, round(width * (TOP - BOTTOM) / (RIGHT - LEFT))
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Raw"
    picture = scene.render.image_settings
    picture.file_format, picture.color_mode, picture.color_depth = "OPEN_EXR", "RGBA", "16"
    path = WORK / f"{name}.exr"
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(str(path))
    wide, high = image.size
    pixels = np.empty(wide * high * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    print("RENDERED", name, wide, high, "brightest", round(float(np.percentile(pixels, 99.8)), 3))
    return pixels.reshape(high, wide, 4)


def write(name, colour, quality=93):
    """As sRGB. What is brighter than white is cut off."""
    high, wide, _ = colour.shape
    colour = np.clip(colour, 0, 1)
    colour = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.power(np.maximum(colour, 1e-6), 1 / 2.4) - 0.055)
    # Without a little grain, dark walls show steps.
    colour = colour + (np.random.default_rng(1).random((high, wide, 1)) - 0.5) / 255
    image = bpy.data.images.new(name, wide, high, float_buffer=False)
    image.colorspace_settings.name = "Non-Color"
    pixels = np.ones((high, wide, 4), dtype=np.float32)
    pixels[..., :3] = np.clip(colour, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Raw"
    scene.display_settings.display_device = "sRGB"
    path = Path(name) if "/" in name else TARGET / name
    path.parent.mkdir(parents=True, exist_ok=True)
    settings = scene.render.image_settings
    settings.file_format, settings.color_mode, settings.quality = ("PNG" if path.suffix == ".png" else "JPEG"), "RGB", quality
    if path.suffix == ".png":
        settings.color_depth = "8"
    image.save_render(str(path), scene=scene)
    bpy.data.images.remove(image)
    print("WROTE", path.name, path.stat().st_size // 1024, "KB")


def blur(picture, radius):
    """A soft one, by way of the frequencies."""
    high, wide, _ = picture.shape
    pad = int(radius * 3)
    big = np.pad(picture, ((pad, pad), (pad, pad), (0, 0)), mode="edge")
    fy, fx = np.fft.fftfreq(big.shape[0])[:, None], np.fft.rfftfreq(big.shape[1])[None, :]
    kernel = np.exp(-2 * (math.pi * radius) ** 2 * (fx**2 + fy**2))
    soft = np.stack([np.fft.irfft2(np.fft.rfft2(big[..., part]) * kernel, s=big.shape[:2]) for part in range(big.shape[2])], axis=-1)
    return soft[pad:pad + high, pad:pad + wide].astype(np.float32)


def spread(picture):
    """Goes on beyond the edges, so that no dark rim shows where a shape ends."""
    colour, cover = picture[..., :3], picture[..., 3:]
    full = np.where(cover > 0.6, colour / np.maximum(cover, 1e-3), 0)
    solid = (cover > 0.6).astype(np.float32)
    result, weight = full * solid, solid.copy()
    for radius in (1.5, 4, 12, 40):
        soft, share = blur(full * solid, radius), blur(solid, radius)
        fill = soft / np.maximum(share, 1e-4)
        free = (weight < 0.5) & (share > 0.02)
        result = np.where(free, fill, result)
        weight = np.where(free, 1, weight)
    return result


def outside(width, samples):
    bpy.context.scene.render.film_transparent = False
    city()
    camera(Vector((0, 0, 0)))
    raw = render("city", width, samples, clear=False)[..., :3]
    # Wet air around every lamp.
    soft = raw * 0.72 + blur(raw, width / 700) * 0.35 + blur(raw, width / 130) * 0.30 + blur(raw, width / 32) * 0.22
    return soft


def shine_through(room, picture):
    """The city as a light, so that desk and mug mirror it."""
    high, wide, _ = picture.shape
    image = bpy.data.images.new("outside", wide, high, float_buffer=True)
    pixels = np.ones((high, wide, 4), dtype=np.float32)
    pixels[..., :3] = picture
    image.pixels.foreach_set(pixels.ravel())
    made = bpy.data.materials.new("outside")
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0, 0, 0, 1)
    links.new(texture.outputs[0], shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = 1.6
    far = 3.4
    shape = bmesh.new()
    corners = [shape.verts.new((x * far, y * far, -far)) for x, y in ((LEFT, BOTTOM), (RIGHT, BOTTOM), (RIGHT, TOP), (LEFT, TOP))]
    face = shape.faces.new(corners)
    layer = shape.loops.layers.uv.new("st")
    for loop, at in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[layer].uv = at
    thing = room.mesh("outside", shape, made, "light", "city", Matrix.Translation(EYE) @ UPRIGHT @ Matrix.Rotation(math.pi / 2, 4, "X"), smooth=False)
    thing.visible_camera = False


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.world = bpy.data.worlds.new("world")
    if ONLY_SHAPE:
        return save(*build())
    small = 1400 if PREVIEW else 3072
    view = outside(small, 48 if PREVIEW else 128)
    if not PREVIEW:
        write("city.jpg", view)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    world = bpy.context.scene.world = bpy.data.worlds.new("world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0, 0, 0, 1)
    room, spots = build()
    shine_through(room, view)
    camera(EYE)

    shining = {thing: (light, [slot.material for slot in thing.material_slots]) for light, things in room.lights.items() for thing in things}
    off = matter("off", (0.02, 0.02, 0.022), 0.4)
    total = {}
    for layer in ("front", "back"):
        for name, things in room.layers.items():
            for thing in things:
                if name != "light":
                    thing.visible_camera = name == layer
        for light in room.lights:
            for thing, (own, stuff) in shining.items():
                if thing.type == "LIGHT":
                    thing.hide_render = own != light
                elif thing.name.startswith(("shine", "outside")):
                    thing.hide_render = own != light
                else:
                    for index, material in enumerate(stuff):
                        thing.material_slots[index].material = material if own == light else off
            # Neon is only a soft shimmer, and the wall is out of focus anyway.
            width = 1400 if PREVIEW else {"front": 4096, "back": 2560}[layer] // (2 if light == "neon" else 1)
            picture = render(f"{layer}_{light}", width, 48 if PREVIEW else 144)
            total[layer, light] = picture
            if not PREVIEW:
                write(f"{layer}_{light}.jpg", spread(picture))
                if layer == "back" and light == "city":
                    write("window.png", np.repeat(1 - picture[..., 3:], 3, axis=-1) ** 2.2)
    if PREVIEW:
        front, back = (sum(total[layer, light][..., :3] for light in room.lights) for layer in ("front", "back"))
        behind = back + view * (1 - total["back", "city"][..., 3:])
        write(sys.argv[-1] if sys.argv[-1].endswith(".png") else str(HERE / "preview.png"), front + behind * (1 - total["front", "city"][..., 3:]))
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    save(*build())


def save(room, spots):
    """What stands in front, turned the way the game looks at it, and the numbers that go with it."""
    facts = {"away": AWAY, "sink": SINK, "lean": LEAN, "screen": SCREEN, "picture": [LEFT, RIGHT, BOTTOM, TOP],
             "wall": [seen((0, WALL, 0)), [round(v, 5) for v in (0, math.cos(LEAN), math.sin(LEAN))]], "spots": spots}
    TARGET.mkdir(parents=True, exist_ok=True)
    (TARGET / "flat.json").write_text(json.dumps(facts) + "\n")
    empty = bpy.data.objects.new("model", None)
    bpy.context.scene.collection.objects.link(empty)
    shape = bmesh.new()
    turn = UPRIGHT.inverted() @ Matrix.Translation(-MIDDLE)
    for thing in room.layers["front"]:
        part = bmesh.new()
        part.from_mesh(thing.data)
        part.transform(turn @ thing.matrix_world)
        # What stands behind the large screen would be in the way of the network. The game knows by itself where the desk goes on.
        cut = {"desk": ((0, 0.03, 0), (0, 1, 0)), "neck": ((0, 0, -0.303), (0, 0, 1))}.get(thing.name)
        if cut:
            bmesh.ops.bisect_plane(part, geom=part.verts[:] + part.edges[:] + part.faces[:], plane_co=cut[0], plane_no=cut[1], clear_outer=True)
        rest = bpy.data.meshes.new("rest")
        part.to_mesh(rest)
        shape.from_mesh(rest)
        part.free()
        bpy.data.meshes.remove(rest)
    mesh = bpy.data.meshes.new("shape")
    bmesh.ops.triangulate(shape, faces=shape.faces[:])
    shape.to_mesh(mesh)
    shape.free()
    print("SHAPE", len(mesh.polygons), "triangles")
    thing = bpy.data.objects.new("shape", mesh)
    thing.parent = empty
    bpy.context.scene.collection.objects.link(thing)
    for other in list(bpy.data.objects):
        if other not in (empty, thing):
            bpy.data.objects.remove(other)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "flat.blend"), compress=True)


main()
