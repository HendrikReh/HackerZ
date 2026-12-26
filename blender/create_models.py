"""Creates the first version of every model as a .blend file.

    Blender -b --factory-startup -P blender/create_models.py [-- name ...]

Never touches a .blend that already exists, so your own edits are safe.
Delete a file to have it made again.

Conventions the game relies on:
  * one .blend per model, everything parented to an empty called `model`
  * the beginning of an object's name says what the game makes of it:
      `core`    dark metal that reflects the sky
      `edge`    glows in the colour of the node's state
      `pane`    windows and lamps in the same colour, but softer
      `veil`    see-through light in the same colour, brightest at the bottom
      `spin`    like `edge`, and turns slowly around its vertical axis
      `light`   glows white
      `warm`    windows and lamps that are always amber
      `beacon`  small red lights, only far away: near you, red means ICE
  * a node stands on a platform whose upper side is at -0.98, and is at most 1.3 high, masts aside
Colours and materials in Blender are only a preview. The game sets its own.
"""
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
COLOURS = {"edge": (0.05, 0.85, 1.0), "spin": (0.05, 0.85, 1.0), "pane": (0.02, 0.4, 0.5), "veil": (0.02, 0.2, 0.25),
           "core": (0.02, 0.035, 0.06), "light": (0.9, 0.97, 1.0), "warm": (0.9, 0.5, 0.15), "beacon": (0.9, 0.1, 0.08)}
DECK = -0.98


class Model:
    """Collects shapes. Everything with the same name becomes one object, so that there is little to draw."""

    def __init__(self):
        self.parts = {}

    def add(self, name, shape, at=(0, 0, 0), turn=(0, 0, 0)):
        if isinstance(turn, (int, float)):
            turn = (0, 0, turn)
        place = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[0], 4, "X")
        shape.transform(place)
        rest = bpy.data.meshes.new("rest")
        shape.to_mesh(rest)
        shape.free()
        self.parts.setdefault(name, bmesh.new()).from_mesh(rest)
        bpy.data.meshes.remove(rest)

    # Shapes

    def box(self, name, size, at=(0, 0, 0), turn=0.0, bevel=0.0):
        shape = bmesh.new()
        bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Diagonal((*size, 1)))
        if bevel:
            bmesh.ops.bevel(shape, geom=shape.edges[:], offset=min(bevel, min(size) * 0.4), segments=2, profile=0.6, affect="EDGES")
        self.add(name, shape, at, turn)

    def drum(self, name, sides, bottom, top, height, at=(0, 0, 0), turn=0.0, bevel=0.0):
        """Stands on `at`."""
        shape = bmesh.new()
        # Blender puts the first corner on y. Here it is on x, as in `ring` and `outline`.
        bmesh.ops.create_cone(shape, cap_ends=True, segments=sides, radius1=bottom, radius2=max(top, 0.001), depth=height,
                              matrix=Matrix.Translation((0, 0, height / 2)) @ Matrix.Rotation(-math.pi / 2, 4, "Z"))
        if bevel:
            bmesh.ops.bevel(shape, geom=[e for e in shape.edges if sides < 13 or abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4],
                            offset=bevel, segments=2, profile=0.6, affect="EDGES")
        self.add(name, shape, at, turn)

    def ball(self, name, detail, radius, at=(0, 0, 0), size=(1, 1, 1), turn=0.0):
        shape = bmesh.new()
        bmesh.ops.create_icosphere(shape, subdivisions=detail, radius=radius, matrix=Matrix.Diagonal((*size, 1)))
        self.add(name, shape, at, turn)

    def ring(self, name, radius, thick=0.02, at=(0, 0, 0), turn=0.0, sides=48, high=None, part=1.0):
        """A closed band, or a part of one."""
        thick *= stronger(name)
        shape, high = bmesh.new(), high or thick
        steps = max(1, round(sides * part))
        rows = []
        for step in range(steps + (part < 1)):
            angle = step / sides * math.tau
            way = Vector((math.cos(angle), math.sin(angle), 0))
            rows.append([shape.verts.new(way * (radius + a * thick / 2) + Vector((0, 0, b * high / 2))) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        for step in range(steps):
            here, there = rows[step], rows[(step + 1) % len(rows)]
            for corner in range(4):
                shape.faces.new((here[corner], there[corner], there[(corner + 1) % 4], here[(corner + 1) % 4]))
        self.add(name, shape, at, turn)

    def bar(self, name, a, b, thick=0.02):
        """A straight strip between two points."""
        a, b = Vector(a), Vector(b)
        thick *= stronger(name)
        shape = bmesh.new()
        bmesh.ops.create_cube(shape, size=1, matrix=Matrix.Diagonal((thick, thick, (b - a).length + thick * 0.5, 1)))
        shape.transform((b - a).to_track_quat("Z", "Y").to_matrix().to_4x4())
        self.add(name, shape, (a + b) / 2)

    def outline(self, name, sides, radius, z, thick=0.02, turn=0.0, at=(0, 0)):
        """The rim of something with corners."""
        spots = [(at[0] + radius * math.cos(turn + s / sides * math.tau), at[1] + radius * math.sin(turn + s / sides * math.tau), z) for s in range(sides)]
        for index in range(sides):
            self.bar(name, spots[index], spots[(index + 1) % sides], thick)

    def quad(self, name, corners, out=None):
        """One face that looks towards `out`."""
        shape = bmesh.new()
        face = shape.faces.new([shape.verts.new(c) for c in corners])
        face.normal_update()
        if out and face.normal.dot(out) < 0:
            face.normal_flip()
        self.add(name, shape)

    # Finishing

    def rotate(self, angle):
        """Turns everything that is there so far."""
        for shape in self.parts.values():
            shape.transform(Matrix.Rotation(angle, 4, "Z"))

    def finish(self):
        empty = bpy.data.objects.new("model", None)
        bpy.context.scene.collection.objects.link(empty)
        for name, shape in self.parts.items():
            kind = name.split("_")[0]
            if kind not in ("veil", "pane", "warm"):
                bmesh.ops.recalc_face_normals(shape, faces=shape.faces[:])
            unwrap(shape, kind == "veil")
            mesh = bpy.data.meshes.new(name)
            for face in shape.faces:
                face.smooth = kind == "core"
            shape.to_mesh(mesh)
            shape.free()
            if kind == "core":
                mesh.set_sharp_from_angle(angle=math.radians(24))
            mesh.materials.append(material(kind))
            thing = bpy.data.objects.new(name, mesh)
            thing.parent = empty
            bpy.context.scene.collection.objects.link(thing)


def stronger(name):
    """Edges have to be seen from far away."""
    return 1.4 if name.startswith("edge") else 1


def unwrap(shape, whole):
    """The texture runs over everything at the same size. A veil gets it once, from top to bottom."""
    layer = shape.loops.layers.uv.new("st")
    for face in shape.faces:
        normal = face.normal if face.normal.length > 0 else Vector((0, 0, 1))
        if whole:
            heights = [loop.vert.co.z for loop in face.loops]
            low, high = min(heights), max(heights)
            for index, loop in enumerate(face.loops):
                loop[layer].uv = (0.5, (loop.vert.co.z - low) / max(1e-5, high - low))
            continue
        side = Vector((1, 0, 0)) if abs(normal.z) > 0.8 else Vector((-normal.y, normal.x, 0)).normalized()
        up = normal.cross(side)
        for loop in face.loops:
            loop[layer].uv = (loop.vert.co.dot(side), loop.vert.co.dot(up))


def material(kind):
    name = "preview_" + kind
    found = bpy.data.materials.get(name)
    if found:
        return found
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    shader = made.node_tree.nodes["Principled BSDF"]
    dark = kind == "core"
    shader.inputs["Base Color"].default_value = (*COLOURS[kind], 1) if dark else (0, 0, 0, 1)
    shader.inputs["Metallic"].default_value = 0.8 if dark else 0
    shader.inputs["Roughness"].default_value = 0.4 if dark else 1
    shader.inputs["Emission Color"].default_value = (*COLOURS[kind], 1)
    shader.inputs["Emission Strength"].default_value = 0 if dark else 2
    return made


# Things that several models have

def platform(m):
    """Every node stands on the same slab, so that they read as one family."""
    m.drum("core", 6, 1.16, 1.3, 0.14, (0, 0, DECK - 0.14), bevel=0.02)
    m.drum("core", 6, 0.86, 1.02, 0.12, (0, 0, DECK - 0.26))
    m.outline("edge_rim", 6, 1.3, DECK + 0.005, 0.03)
    m.outline("pane_deck", 6, 1.14, DECK + 0.003, 0.014)
    for side in range(6):
        angle = (side + 0.5) / 6 * math.tau
        for place in range(-3, 4):
            if place == 0:
                continue
            out, along = 1.075, place * 0.155
            m.box("pane_rim", (0.012, 0.09, 0.028), (out * math.cos(angle) - along * math.sin(angle), out * math.sin(angle) + along * math.cos(angle), DECK - 0.07), (0, math.radians(-49), angle))


def tower(m, size, at, dice, rows=0.15, fill=0.75, corner=True):
    """A block with lit slats, a lit roof line and things on the roof."""
    (x, y, height), (px, py) = size, at
    m.box("core", (x, y, height), (px, py, DECK + height / 2), bevel=0.022)
    top = DECK + height
    spots = [(px + a * x / 2, py + b * y / 2) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for index in range(4):
        m.bar("edge_roof", (*spots[index], top), (*spots[(index + 1) % 4], top), 0.024)
    if corner:
        m.bar("edge_corner", (*spots[0], DECK), (*spots[0], top), 0.022)
    for face in range(4):
        wide = (x if face % 2 == 0 else y) - 0.12
        level = DECK + 0.14
        while level < top - 0.1:
            start = -wide / 2
            while start < wide / 2 - 0.05:
                long = min(dice.choice((0.08, 0.14, 0.22, 0.34)), wide / 2 - start)
                if dice.random() < fill:
                    way = start + long / 2
                    spot, slab = {0: ((px + way, py - y / 2 - 0.004), (long - 0.03, 0.012, 0.03)), 1: ((px + x / 2 + 0.004, py + way), (0.012, long - 0.03, 0.03)),
                                  2: ((px + way, py + y / 2 + 0.004), (long - 0.03, 0.012, 0.03)), 3: ((px - x / 2 - 0.004, py + way), (0.012, long - 0.03, 0.03))}[face]
                    m.box("pane_slats", slab, (*spot, level))
                start += long
            level += rows
    m.box("core", (x * 0.42, y * 0.36, 0.09), (px - x * 0.12, py + y * 0.14, top + 0.045), bevel=0.012)


def antenna(m, at, height):
    m.drum("core", 5, 0.016, 0.008, height, at)
    m.ball("light_tips", 1, 0.028, (at[0], at[1], at[2] + height))


def crate(m, size, at, turn=0.0, ribs=9, lit=False):
    """A container with ribs, and light along its upper edges if somebody still cares about it."""
    x, y, z = size
    m.box("core", (x - 0.03, y - 0.03, z), at, turn, bevel=0.01)
    turned = Matrix.Rotation(turn, 3, "Z")
    for rib in range(ribs):
        way = (rib / (ribs - 1) - 0.5) * (y - 0.05)
        for side in (-1, 1):
            m.box("core", (0.02, 0.028, z - 0.04), Vector(at) + turned @ Vector((side * (x / 2 - 0.008), way, 0)), turn)
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for index in range(4):
        a, b = (Vector(at) + turned @ Vector((c[0] * x / 2, c[1] * y / 2, z / 2)) for c in (corners[index], corners[(index + 1) % 4]))
        if lit:
            m.bar("edge_crates", a, b, 0.018)
    m.box("pane_plates", (0.13, 0.012, 0.05), Vector(at) + turned @ Vector((-x * 0.2, -y / 2 - 0.004, z * 0.2)), turn)


# One function per model. Z is up here, the exporter turns it for the game.

def hub(m):
    """A round tower of decks. Everything comes past here."""
    platform(m)
    m.drum("core", 24, 0.42, 0.34, 2.05, (0, 0, DECK))
    for step in range(8):
        angle = step / 8 * math.tau
        m.bar("pane_shaft", (0.41 * math.cos(angle), 0.41 * math.sin(angle), DECK + 0.05), (0.35 * math.cos(angle), 0.35 * math.sin(angle), 1.02), 0.022)
    for level, radius in enumerate((1.02, 0.94, 0.85, 0.72)):
        high = -0.72 + level * 0.46
        m.drum("core", 48, radius * 0.6, radius, 0.13, (0, 0, high - 0.13))
        m.drum("core", 48, radius, radius * 0.86, 0.05, (0, 0, high))
        m.ring("edge_decks", radius + 0.004, 0.022, (0, 0, high), sides=64)
        windows = round(radius * 30)
        for step in range(windows):
            angle = step / windows * math.tau
            spot = radius * 0.925
            m.box("pane_decks", (0.045, 0.05, 0.012), (spot * math.cos(angle), spot * math.sin(angle), high + 0.03), (0, math.radians(20), angle))
    m.ball("core", 3, 0.3, (0, 0, 1.05), (1, 1, 0.6))
    antenna(m, (0, 0, 1.2), 0.5)
    antenna(m, (0.17, 0.1, 1.12), 0.28)
    antenna(m, (-0.15, 0.12, 1.12), 0.2)
    m.ring("spin_orbit", 1.12, 0.016, (0, 0, 0.92), sides=64, part=0.8)


def data(m):
    """An archive: slabs of floors that somebody keeps lit."""
    platform(m)
    dice = random.Random(7)
    tower(m, (0.62, 0.6, 2.2), (-0.4, 0.34), dice)
    tower(m, (0.56, 0.72, 1.6), (0.36, 0.26), dice)
    tower(m, (0.94, 0.42, 0.95), (0.02, -0.46), dice)
    tower(m, (0.3, 0.3, 0.6), (-0.72, -0.36), dice, corner=False)
    antenna(m, (-0.55, 0.45, 1.22), 0.42)
    antenna(m, (0.5, 0.45, 0.62), 0.26)
    for step in range(3):
        m.box("light_lamps", (0.05, 0.014, 0.05), (-0.3 + step * 0.14, -0.68, -0.72))


def gate(m):
    """A way in, or out. Turned a little, so that you see through it."""
    platform(m)
    turn = math.radians(52)
    across = Vector((-math.sin(turn), math.cos(turn), 0))
    through = Vector((math.cos(turn), math.sin(turn), 0))
    for side in (-1, 1):
        foot = across * side * 0.86
        m.drum("core", 4, 0.36, 0.2, 2.35, (foot.x, foot.y, DECK), turn + math.pi / 4, bevel=0.02)
        for face in (-1, 1):
            low, high = foot + through * face * 0.26, foot + through * face * 0.145
            m.bar("edge_pylons", (low.x, low.y, DECK + 0.06), (high.x, high.y, 1.34), 0.03)
        inner = foot - across * side * 0.2
        m.bar("pane_inner", (inner.x, inner.y, DECK + 0.1), (inner.x + across.x * side * 0.06, inner.y + across.y * side * 0.06, 1.1), 0.03)
        for step in range(5):
            spot = foot + across * side * (0.255 - step * 0.024)
            m.box("pane_marks", (0.2, 0.014, 0.03), (spot.x, spot.y, -0.6 + step * 0.4), turn)
    m.box("core", (0.4, 2.1, 0.2), (0, 0, 1.22), turn, bevel=0.03)
    m.box("core", (0.26, 1.5, 0.12), (0, 0, 1.38), turn, bevel=0.02)
    for face in (-1, 1):
        a, b = through * face * 0.205 - across * 1.05, through * face * 0.205 + across * 1.05
        m.bar("edge_lintel", (a.x, a.y, 1.13), (b.x, b.y, 1.13), 0.026)
    corners = [across * s * 0.66 for s in (-1, 1)]
    m.quad("veil_gate", [(corners[0].x, corners[0].y, DECK), (corners[1].x, corners[1].y, DECK), (corners[1].x, corners[1].y, 1.12), (corners[0].x, corners[0].y, 1.12)])
    for step in range(3):
        way = through * (0.5 + step * 0.22)
        for face in (-1, 1):
            a, b = way * face - across * 0.42, way * face + across * 0.42
            m.bar("pane_steps", (a.x, a.y, DECK + 0.012), (b.x, b.y, DECK + 0.012), 0.022)
    for side in (-1, 1):
        spot = across * side * 0.92
        m.ball("light_lamps", 1, 0.04, (spot.x, spot.y, 1.42))


def cold(m):
    """Six tubes that nobody should warm up."""
    platform(m)
    for row in range(2):
        for place in range(3):
            x, y = -0.6 + place * 0.6, -0.36 + row * 0.72
            m.drum("core", 20, 0.25, 0.25, 0.16, (x, y, DECK), bevel=0.015)
            m.drum("core", 20, 0.19, 0.19, 1.5, (x, y, DECK + 0.1))
            m.ball("core", 3, 0.19, (x, y, DECK + 1.6), (1, 1, 0.8))
            for level in (0.2, 0.62, 1.04, 1.46):
                m.ring("edge_bands", 0.2, 0.02, (x, y, DECK + level), sides=24)
            for step in range(4):
                angle = (step + 0.5) / 4 * math.tau
                for piece in range(3):
                    m.box("pane_tubes", (0.012, 0.05, 0.26), (x + 0.19 * math.cos(angle), y + 0.19 * math.sin(angle), DECK + 0.41 + piece * 0.42), angle)
            m.ball("light_tips", 1, 0.034, (x, y, DECK + 1.79))
    for row in (-0.36, 0.36):
        m.bar("core", (-0.6, row, DECK + 1.3), (0.6, row, DECK + 1.3), 0.06)
    for place in (-0.6, 0.0, 0.6):
        m.bar("core", (place, -0.36, DECK + 1.3), (place, 0.36, DECK + 1.3), 0.06)
    m.box("core", (1.5, 0.12, 0.7), (0, 0, DECK + 0.35), bevel=0.02)


def vault(m):
    """What everybody is here for. Built to outlast the building around it."""
    platform(m)
    turn = math.radians(22.5)
    m.drum("core", 8, 1.12, 1.0, 1.35, (0, 0, DECK), turn, bevel=0.03)
    m.drum("core", 8, 0.78, 0.66, 0.34, (0, 0, DECK + 1.33), turn, bevel=0.02)
    m.drum("core", 24, 0.4, 0.34, 0.16, (0, 0, DECK + 1.66))
    m.outline("edge_top", 8, 1.0, DECK + 1.35, 0.034, turn)
    m.outline("edge_tier", 8, 0.67, DECK + 1.67, 0.022, turn)
    for step in range(8):
        angle = turn + step / 8 * math.tau
        spot = Vector((math.cos(angle), math.sin(angle), 0))
        m.box("core", (0.2, 0.16, 1.2), spot * 1.07 + Vector((0, 0, DECK + 0.6)), angle, bevel=0.02)
        a, b = spot * 1.19, spot * 1.16
        m.bar("pane_corners", (a.x, a.y, DECK + 0.12), (b.x, b.y, DECK + 1.1), 0.024)
        middle = angle + math.pi / 8
        out = Vector((math.cos(middle), math.sin(middle), 0))
        for level in range(3):
            m.box("pane_vents", (0.012, 0.34, 0.026), out * (1.005 - level * 0.026) + Vector((0, 0, DECK + 0.95 + level * 0.09)), (0, math.radians(-5), middle))
    # The door looks at whoever comes.
    way = math.radians(-112.5)
    out = Vector((math.cos(way), math.sin(way), 0))
    side = Vector((-out.y, out.x, 0))
    lying = (0, math.radians(90), way)
    middle = out * 1.03 + Vector((0, 0, -0.38))
    m.drum("core", 40, 0.52, 0.46, 0.16, middle - out * 0.08, lying)
    m.ring("edge_door", 0.5, 0.034, middle + out * 0.06, lying, high=0.05)
    m.ring("edge_dial", 0.25, 0.024, middle + out * 0.09, lying)
    m.ring("pane_bolts", 0.38, 0.05, middle + out * 0.075, lying, sides=48, high=0.02)
    for step in range(6):
        angle = step / 6 * math.tau
        ray = side * math.cos(angle) + Vector((0, 0, math.sin(angle)))
        m.bar("edge_spokes", middle + out * 0.1 + ray * 0.05, middle + out * 0.1 + ray * 0.36, 0.024)
    m.ring("spin_halo", 1.3, 0.02, (0, 0, DECK + 2.02), sides=64, part=0.86)
    m.ring("spin_halo2", 1.18, 0.012, (0, 0, DECK + 2.02), sides=12, part=0.6)


def dead(m):
    """A house that something has bitten into."""
    platform(m)
    dice = random.Random(26)
    for shard in range(13):
        angle = shard / 13 * math.tau + dice.uniform(-0.15, 0.15)
        out = dice.uniform(0.45, 0.85)
        height, wide = dice.uniform(0.4, 1.0) + (1.0 if shard % 4 == 0 else 0), dice.uniform(0.13, 0.24)
        lean = (dice.uniform(-0.3, 0.3), dice.uniform(-0.3, 0.3), angle)
        at = (out * math.cos(angle), out * math.sin(angle), DECK - 0.05)
        m.drum("core", 4, wide, wide * 0.12, height, at, lean)
        turned = Matrix.Rotation(lean[2], 3, "Z") @ Matrix.Rotation(lean[1], 3, "Y") @ Matrix.Rotation(lean[0], 3, "X")
        for corner in range(4 if shard % 2 else 2):
            bend = corner / 4 * math.tau
            foot = Vector(at) + turned @ Vector((wide * math.cos(bend), wide * math.sin(bend), 0.05))
            m.bar("edge_cracks", foot, Vector(at) + turned @ Vector((0, 0, height)), 0.014)
    # What is left of the floors, hanging in the air.
    for piece in range(7):
        m.box("core", (dice.uniform(0.2, 0.5), dice.uniform(0.15, 0.4), 0.05), (dice.uniform(-0.4, 0.4), dice.uniform(-0.4, 0.4), -0.5 + piece * 0.24),
              (dice.uniform(-0.5, 0.5), dice.uniform(-0.5, 0.5), dice.uniform(0, 3)), bevel=0.01)
    for piece in range(16):
        way = Vector((dice.gauss(0, 0.4), dice.gauss(0, 0.4), dice.uniform(-0.6, 1.3)))
        m.box("pane_dust", (0.03, 0.03, 0.03), way, dice.uniform(0, 3))
    m.ball("light_heart", 1, 0.07, (0, 0, -0.35))


def wharf(m):
    """A crane at the edge of the network, with something hanging in it."""
    for side in (-1, 1):
        for end in (-1, 1):
            m.box("core", (0.13, 0.13, 2.1), (end * 0.42, side * 0.8, DECK + 1.05), bevel=0.015)
            m.bar("pane_legs", (end * 0.42, side * 0.875, DECK + 0.1), (end * 0.42, side * 0.875, 1.02), 0.02)
        for level in (0.55, 1.45):
            m.box("core", (0.84, 0.08, 0.08), (0, side * 0.8, DECK + level))
        m.bar("core", (-0.4, side * 0.8, DECK + 0.6), (0.4, side * 0.8, DECK + 1.4), 0.05)
    m.box("core", (0.16, 3.1, 0.2), (-0.2, -0.25, 1.2), bevel=0.02)
    m.box("core", (0.16, 3.1, 0.2), (0.2, -0.25, 1.2), bevel=0.02)
    for side in (-1, 1):
        m.bar("edge_boom", (side * 0.29, -1.8, 1.11), (side * 0.29, 1.3, 1.11), 0.026)
    m.box("core", (0.5, 0.36, 0.3), (0, 0.72, 1.44), bevel=0.03)
    m.box("pane_cab", (0.4, 0.012, 0.09), (0, 0.535, 1.46))
    m.drum("core", 4, 0.05, 0.03, 0.62, (0, 0.72, 1.55))
    m.bar("core", (0, 0.72, 2.14), (0, -1.72, 1.3), 0.018)
    m.bar("core", (0, 0.72, 2.14), (0, -0.6, 1.3), 0.018)
    for x in (-0.18, 0.18):
        for y in (-1.05, -0.62):
            m.bar("pane_cables", (x, y, 0.42), (x, y, 1.1), 0.012)
    crate(m, (0.56, 1.05, 0.4), (0, -0.83, 0.2), lit=True)
    crate(m, (0.5, 0.95, 0.36), (0.0, 0.18, DECK + 0.2))
    crate(m, (0.5, 0.95, 0.36), (0.02, 0.16, DECK + 0.57), 0.05, lit=True)
    m.ball("light_lamps", 1, 0.04, (0, 0.72, 2.2))
    for side in (-1, 1):
        m.ball("light_lamps", 1, 0.034, (side * 0.2, -1.82, 1.24))
    m.rotate(math.radians(62))
    platform(m)


def belts(m):
    """Belts through one another. Something is always on its way."""
    platform(m)
    dice = random.Random(3)
    m.drum("core", 6, 0.34, 0.26, 1.9, (0, 0, DECK), bevel=0.02)
    for level, turn in enumerate((math.radians(12), math.radians(74), math.radians(132))):
        high = -0.52 + level * 0.52
        way = Vector((math.cos(turn), math.sin(turn), 0))
        across = Vector((-way.y, way.x, 0))
        m.box("core", (2.5, 0.5, 0.1), (0, 0, high), turn, bevel=0.02)
        for side in (-1, 1):
            a, b = across * side * 0.25 - way * 1.25, across * side * 0.25 + way * 1.25
            m.bar("edge_belts", (a.x, a.y, high + 0.07), (b.x, b.y, high + 0.07), 0.024)
        for step in range(15):
            spot = way * (-1.12 + step * 0.16)
            m.box("pane_rollers", (0.03, 0.4, 0.012), (spot.x, spot.y, high + 0.056), turn)
        for place in (-0.95, -0.5, 0.55, 0.98):
            spot = way * (place + dice.uniform(-0.08, 0.08))
            size = dice.uniform(0.2, 0.3)
            m.box("core", (size, size * 1.1, size * 0.9), (spot.x, spot.y, high + 0.07 + size * 0.45), turn + dice.uniform(-0.2, 0.2), bevel=0.012)
            m.box("light_labels", (0.06, 0.06, 0.008), (spot.x, spot.y, high + 0.075 + size * 0.9), turn)
    m.outline("edge_head", 6, 0.27, DECK + 1.9, 0.024)
    m.ring("spin_scanner", 0.62, 0.022, (0, 0, 1.02), sides=48, part=0.75)
    m.ring("spin_scanner2", 0.48, 0.012, (0, 0, 1.02), sides=48, part=0.45)


def stacks(m):
    """Crates on crates, and nobody remembers the ones at the bottom."""
    platform(m)
    dice = random.Random(17)
    for level in range(5):
        for place in range(3 if level < 2 else 2 if level < 4 else 1):
            for row in range(2):
                if (level, place, row) in ((3, 1, 1), (4, 0, 1), (2, 1, 0)):
                    continue
                at = (-0.58 + place * 0.58 + dice.uniform(-0.03, 0.03), -0.42 + row * 0.84, DECK + 0.19 + level * 0.385)
                crate(m, (0.54, 0.8, 0.37), at, dice.uniform(-0.05, 0.05), ribs=8, lit=level >= 2 or dice.random() < 0.35)
    for x in (-0.95, 0.95):
        m.drum("core", 6, 0.05, 0.03, 2.1, (x, 0, DECK))
        m.ball("light_lamps", 1, 0.045, (x, 0, DECK + 2.13))


def mast(m):
    """Tall, thin, and it sees everything that moves."""
    platform(m)
    m.drum("core", 6, 0.6, 0.45, 0.4, (0, 0, DECK), bevel=0.02)
    m.outline("edge_foot", 6, 0.46, DECK + 0.4, 0.022)
    for leg in range(3):
        angle = leg / 3 * math.tau + 0.4
        way = Vector((math.cos(angle), math.sin(angle), 0))
        m.bar("core", way * 0.4 + Vector((0, 0, DECK + 0.35)), way * 0.13 + Vector((0, 0, 0.95)), 0.06)
        m.bar("pane_legs", way * 0.44 + Vector((0, 0, DECK + 0.4)), way * 0.17 + Vector((0, 0, 0.92)), 0.018)
        after = Vector((math.cos(angle + math.tau / 3), math.sin(angle + math.tau / 3), 0))
        for level in range(5):
            low, high = 0.37 - level * 0.05, 0.32 - level * 0.05
            m.bar("core", way * low + Vector((0, 0, DECK + 0.5 + level * 0.28)), after * high + Vector((0, 0, DECK + 0.78 + level * 0.28)), 0.022)
    m.drum("core", 16, 0.24, 0.5, 0.16, (0, 0, 0.9))
    m.drum("core", 16, 0.5, 0.46, 0.2, (0, 0, 1.06))
    m.drum("core", 16, 0.52, 0.2, 0.12, (0, 0, 1.26))
    m.ring("pane_cabin", 0.49, 0.03, (0, 0, 1.16), sides=16, high=0.09)
    m.ring("edge_cabin", 0.53, 0.02, (0, 0, 1.27), sides=48)
    m.ring("edge_cabin", 0.51, 0.016, (0, 0, 1.06), sides=48)
    antenna(m, (0, 0, 1.38), 0.55)
    # The arm that goes round.
    m.box("spin_arm", (1.7, 0.04, 0.05), (0, 0, 1.52))
    m.ring("spin_sweep", 0.86, 0.014, (0, 0, 1.52), sides=64, part=0.3)
    m.ring("spin_sweep2", 0.86, 0.014, (0, 0, 1.52), (0, 0, math.pi), sides=64, part=0.3)


def pile(m):
    """Carries a platform. One unit high: the game pulls it down to the water."""
    m.drum("core", 12, 0.24, 0.42, 1.0, (0, 0, -1.0))
    for step in range(6):
        angle, after = step / 6 * math.tau, (step + 1) / 6 * math.tau
        spot, other = (Vector((math.cos(a), math.sin(a), 0)) * 0.72 for a in (angle, after))
        m.drum("core", 8, 0.075, 0.075, 1.0, (spot.x, spot.y, -1.0))
        for level in (0.33, 0.66):
            m.bar("core", (spot.x, spot.y, -level), (other.x, other.y, -level), 0.05)
        if step % 2:
            m.bar("pane_strips", (spot.x * 1.12, spot.y * 1.12, -0.01), (spot.x * 1.12, spot.y * 1.12, -1.0), 0.026)


def glimpse(m):
    """Something is there. That is all you know, so there is no body in it."""
    for step in range(12):
        angle = step / 12 * math.tau
        m.box("edge_dashes", (0.026, 0.34, 0.026), (1.2 * math.cos(angle), 1.2 * math.sin(angle), DECK), angle)
    dice = random.Random(9)
    for step in range(26):
        way = Vector((dice.gauss(0, 1), dice.gauss(0, 1), dice.gauss(0, 1))).normalized() * dice.uniform(0.35, 0.95)
        m.box("spin_shards", (dice.uniform(0.1, 0.42), 0.018, 0.018), way + Vector((0, 0, 0.05)), (0, dice.choice((0, 0, math.pi / 2)), dice.uniform(0, math.tau)))


def sentry(m):
    """An eye in armour."""
    m.ball("core", 3, 0.32)
    for step in range(6):
        angle = step / 6 * math.tau
        m.box("core", (0.12, 0.2, 0.36), (0.33 * math.cos(angle), 0.33 * math.sin(angle), 0), angle, bevel=0.02)
        m.bar("edge_plates", (0.4 * math.cos(angle), 0.4 * math.sin(angle), -0.17), (0.4 * math.cos(angle), 0.4 * math.sin(angle), 0.17), 0.022)
    m.ring("edge_brow", 0.335, 0.05, (0, 0, 0.2), sides=32)
    m.ring("edge_chin", 0.335, 0.05, (0, 0, -0.2), sides=32)
    m.drum("light_pupil", 16, 0.13, 0.05, 0.05, (0, 0, 0.29))
    m.ring("spin_orbit", 0.56, 0.026, turn=(math.radians(68), 0, 0), sides=48)
    m.ring("spin_orbit2", 0.64, 0.016, turn=(math.radians(-62), math.radians(24), 0), sides=48, part=0.7)


def black(m):
    """Tall, narrow and without a face."""
    m.drum("core", 4, 0.1, 0.44, 1.0, (0, 0, -0.75), bevel=0.01)
    m.drum("core", 4, 0.44, 0.06, 1.35, (0, 0, 0.25), bevel=0.01)
    for corner in range(4):
        angle = corner / 4 * math.tau
        way = Vector((math.cos(angle), math.sin(angle), 0))
        m.bar("edge_body", way * 0.1 + Vector((0, 0, -0.75)), way * 0.45 + Vector((0, 0, 0.25)), 0.026)
        m.bar("edge_body", way * 0.45 + Vector((0, 0, 0.25)), way * 0.05 + Vector((0, 0, 1.6)), 0.03)
        m.bar("edge_body", way * 0.45 + Vector((0, 0, 0.25)), Vector((-way.y, way.x, 0)) * 0.45 + Vector((0, 0, 0.25)), 0.024)
        blade = Vector((math.cos(angle + 0.785), math.sin(angle + 0.785), 0)) * 0.62
        m.drum("spin_blades", 3, 0.055, 0.004, 0.75, (blade.x, blade.y, 0.2), angle)
        m.drum("spin_blades", 3, 0.055, 0.004, 0.75, (blade.x, blade.y, 0.2), (math.pi, 0, angle))
    m.ring("spin_crown", 0.4, 0.02, (0, 0, 1.35), sides=3)
    m.ball("light_heart", 1, 0.07, (0, 0, 1.68))


def rumour(m):
    """Something that moves, as heard through a wall."""
    for step, radius in enumerate((0.18, 0.36, 0.56)):
        for side in (0, math.pi):
            m.ring("spin_waves", radius, 0.024, turn=(0, 0, side - 0.62), sides=40, part=0.2)
    m.box("light_heart", (0.07, 0.07, 0.07))


def echo(m):
    """What is left of you: a figure, kneeling."""
    m.ball("core", 2, 0.16, (0.1, 0, 0.55))
    m.drum("core", 6, 0.28, 0.19, 0.6, (0, 0, -0.22))
    m.box("core", (0.75, 0.46, 0.16), (0.12, 0, -0.34), bevel=0.03)
    for corner in range(6):
        angle = corner / 6 * math.tau
        m.bar("edge_figure", (0.285 * math.cos(angle), 0.285 * math.sin(angle), -0.22), (0.195 * math.cos(angle), 0.195 * math.sin(angle), 0.38), 0.016)
    m.outline("edge_figure", 6, 0.195, 0.38, 0.016)
    m.ring("edge_figure", 0.165, 0.014, (0.1, 0, 0.55), sides=24)
    m.ring("edge_figure", 0.165, 0.014, (0.1, 0, 0.55), (math.radians(90), 0, 0), sides=24)
    m.ring("spin_halo", 0.72, 0.014, (0, 0, -0.45), sides=48, part=0.85)


def record(m):
    """What sells. A crystal in a ring."""
    for half in (0, math.pi):
        m.drum("core", 6, 0.17, 0.01, 0.28, turn=(half, 0, 0))
        for corner in range(6):
            angle = corner / 6 * math.tau
            m.bar("edge_crystal", (0.172 * math.cos(angle), 0.172 * math.sin(angle), 0), (0, 0, 0.285 if half else -0.285), 0.014)
    m.outline("light_belt", 6, 0.174, 0, 0.018)
    m.ring("spin_belt", 0.36, 0.016, sides=48, part=0.8)


def you(m):
    """Where you are."""
    m.ring("spin_inner", 1.42, 0.035, sides=64)
    m.ring("spin_outer", 1.6, 0.014, sides=64, part=0.25)
    m.ring("spin_outer", 1.6, 0.014, turn=math.pi, sides=64, part=0.25)
    for step in range(3):
        angle = step * math.tau / 3
        shape = bmesh.new()
        bmesh.ops.create_cone(shape, cap_ends=True, segments=3, radius1=0.17, radius2=0, depth=0.34)
        m.add("spin_arrow", shape, (1.68 * math.cos(angle), 1.68 * math.sin(angle), 0), (0, -math.pi / 2, angle))


def windows(m, dice, size, at, turn, name, fill):
    """Rows of lit windows on the sides that look at the network."""
    wide, deep, height = size
    turned = Matrix.Rotation(turn, 3, "Z")
    step = 0.62
    for face, across in ((Vector((-deep / 2 - 0.03, 0, 0)), Vector((0, 1, 0))), (Vector((0, -wide / 2 - 0.03, 0)), Vector((1, 0, 0))), (Vector((0, wide / 2 + 0.03, 0)), Vector((1, 0, 0)))):
        room = (wide if face.x else deep) - 0.4
        level = 0.8
        while level < height - 0.4:
            if dice.random() < fill:
                long = room * dice.choice((0.15, 0.25, 0.4, 0.7, 1.0))
                middle = dice.uniform(-(room - long) / 2, (room - long) / 2)
                a, b = (face + across * (middle + s * long / 2) for s in (-1, 1))
                m.quad(name, [Vector(at) + turned @ (p + Vector((0, 0, level + z))) for p, z in ((a, 0), (b, 0), (b, 0.16), (a, 0.16))], turned @ face)
            level += step


def skyline(m):
    """Kessel, standing around the harbour. In here, nobody has drained it.
    The mouth of the harbour is open: from the desk, you look in from there."""
    dice, city, nowhere = random.Random(1986), m, Model()
    for ring, (count, near, far, low, high) in enumerate(((54, 47, 54, 2.5, 7), (74, 58, 70, 5, 15), (90, 76, 104, 9, 34))):
        for index in range(count):
            angle = (index + dice.uniform(-0.3, 0.3)) / count * math.tau
            out = dice.uniform(near, far)
            height = low + (high - low) * dice.random() ** 1.7
            wide, deep = dice.uniform(2.2, 4.6) * (1 + ring * 0.35), dice.uniform(2.0, 4.0) * (1 + ring * 0.35)
            at = Vector((out * math.cos(angle), out * math.sin(angle), 0))
            m = nowhere if abs(angle - math.radians(263)) < math.radians(37 - ring * 2) else city
            m.box(f"core_ring{ring}", (deep, wide, height + 6), at + Vector((0, 0, height / 2 - 3)), angle)
            name = "warm_windows" if dice.random() < 0.3 else "pane_windows"
            windows(m, dice, (wide, deep, height), at, angle, name, 0.72 - ring * 0.12)
            top = height
            if dice.random() < 0.6:
                more = height * dice.uniform(0.15, 0.4)
                m.box(f"core_ring{ring}", (deep * 0.6, wide * 0.6, more), at + Vector((0, 0, height + more / 2)), angle)
                windows(m, dice, (wide * 0.6, deep * 0.6, more), at + Vector((0, 0, height)), angle, name, 0.6)
                top += more
            if height > high * 0.45 and dice.random() < 0.7:
                spire = dice.uniform(1.5, 5)
                m.drum(f"core_ring{ring}", 4, 0.12, 0.05, spire, at + Vector((0, 0, top)))
                m.ball("beacon_tips", 1, 0.2 + ring * 0.08, at + Vector((0, 0, top + spire)))
    # Lamps along the water.
    for index in range(150):
        angle = index / 150 * math.tau
        m = nowhere if abs(angle - math.radians(263)) < math.radians(37) else city
        m.box("pane_shore", (0.1, 0.5, 0.1), (45.5 * math.cos(angle), 45.5 * math.sin(angle), 0.6), angle)


def harbour(m):
    """What is left of the port of Vesper Nine, behind its network. Scenery: dark, and well away from every place."""
    dice = random.Random(9)
    for x, y, size in ((-31, 21, 1.0), (-20, 29, 1.15), (-8, 34, 1.0), (9, 33, 1.1), (21, 28, 1.0), (31, 20, 1.15)):
        turn = math.atan2(-y, -x)
        turned = Matrix.Rotation(turn, 3, "Z")

        def spot(a, b, c):
            return Vector((x, y, 0)) + turned @ Vector((a * size, b * size, c * size))
        for along in (-1.4, 1.4):
            for across in (-1.7, 1.7):
                m.box("core", (0.45 * size, 0.45 * size, 9 * size), spot(along, across, 3.5), turn)
                m.bar("pane_legs", spot(along + 0.26, across, 0.6), spot(along + 0.26, across, 7.6), 0.05)
            m.box("core", (0.4 * size, 3.8 * size, 0.4 * size), spot(along, 0, 4.4), turn)
        for across in (-0.8, 0.8):
            m.box("core", (12 * size, 0.4 * size, 0.6 * size), spot(1.6, across, 8), turn)
        m.bar("pane_boom", spot(-4.4, -1.02, 7.7), spot(7.6, -1.02, 7.7), 0.07)
        m.bar("pane_boom", spot(-4.4, 1.02, 7.7), spot(7.6, 1.02, 7.7), 0.07)
        m.box("core", (1.6 * size, 2.0 * size, 1.1 * size), spot(-1.6, 0, 8.8), turn)
        m.box("core", (0.3 * size, 0.3 * size, 3 * size), spot(-1.2, 0, 10.4), turn)
        for reach in (7.2, 3.6):
            m.bar("core", spot(-1.2, 0, 11.8), spot(reach, 0, 8.3), 0.07)
        m.ball("beacon_tips", 1, 0.17, spot(-1.2, 0, 12.1))
        m.ball("warm_lamps", 1, 0.12, spot(7.6, 0, 7.6))
        m.ball("warm_lamps", 1, 0.12, spot(3.0, 0, 7.6))
        height = dice.uniform(2.6, 5.4)
        for side in (-0.4, 0.4):
            m.bar("core", spot(5.0, side, height + 0.9), spot(5.0, side, 7.8), 0.04)
        m.box("core", (1.5 * size, 3.0 * size, 1.2 * size), spot(5.0, 0, height + 0.3), turn)
        m.box("warm_plates", (0.06, 1.2, 0.12), spot(5.78, 0, height + 0.5), turn)
    # Quays with crates, and the ninth ship.
    for index in range(34):
        angle = math.radians(18 + index / 33 * 144)
        out = dice.uniform(38, 42)
        for level in range(dice.randint(1, 4)):
            size = (dice.uniform(1.3, 1.5), dice.uniform(3.0, 3.4), 1.3)
            at = (out * math.cos(angle), out * math.sin(angle), 0.6 + level * 1.35)
            m.box("core", size, at, angle + dice.uniform(-0.05, 0.05), bevel=0.05)
            if dice.random() < 0.4:
                m.box(dice.choice(("pane_plates", "warm_plates")), (0.05, dice.uniform(0.6, 2.4), 0.1), (at[0] - 0.8 * math.cos(angle), at[1] - 0.8 * math.sin(angle), at[2] + 0.3), angle)
    m.box("core", (17, 3.4, 2.6), (0.5, 26.5, 0.6), 0.06, bevel=0.5)
    m.box("core", (3.0, 2.8, 3.0), (7.0, 26.9, 3.0), 0.06, bevel=0.1)
    m.box("core", (1.0, 1.0, 1.6), (7.0, 26.9, 5.0), 0.06, bevel=0.1)
    for level in range(3):
        m.box("warm_bridge", (2.4 - level * 0.3, 0.06, 0.14), (6.9, 25.44, 2.3 + level * 0.75), 0.06)
    m.bar("pane_rail", (-7.8, 24.3, 1.9), (8.8, 25.3, 1.9), 0.05)
    for index in range(5):
        for level in range(1 + (index % 2)):
            m.box("core", (1.9, 2.6, 1.1), (-6.2 + index * 2.1, 26.1 + index * 0.13, 2.4 + level * 1.15), 0.06, bevel=0.04)


MODELS = [hub, data, gate, cold, vault, dead, wharf, belts, stacks, mast, pile, glimpse, sentry, black, rumour, echo, record, you, skyline, harbour]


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
        model = Model()
        make(model)
        model.finish()
        bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
        print(f"MADE {target.name}")


main()
