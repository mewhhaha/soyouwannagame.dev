"""Third shift at the spillway. All dimensions in metres.
blender -b --factory-startup --python-exit-code 1 -P scripts/sluice.py
"""

from itertools import pairwise
from math import acos, atan2, cos, hypot, radians, sin, tau
from pathlib import Path
from random import Random
from struct import pack

import bpy
from mathutils import Matrix as M
from mathutils import Vector as V

if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Start a clean background Blender session")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "Third shift"
scene.render.fps = 32
scene.frame_end = 32
rng = Random(31)
src = Path("art-source/sluice")
src.mkdir(parents=True, exist_ok=True)
groups = []
for title in ["Nell", "Spillway", "Galleries", "Overhead trolley", "Near bank"]:
    c = bpy.data.collections.new(title)
    scene.collection.children.link(c)
    groups.append(c)
bones = ["Hips", "Coat", "Head"]
for chain in (["Thigh", "Shin", "Boot"], ["Sleeve", "Forearm", "Hand"]):
    for side in [".L", ".R"]:
        bones.extend(w + side for w in chain)
mats = {}


def material(hue):
    if hue not in mats:
        m = bpy.data.materials.new(hue)
        rgb = [(c / 255) ** 2.2 for c in bytes.fromhex(hue)]
        m.diffuse_color = (*rgb, 1)
        if bpy.app.version < (5, 0, 0):
            m.use_nodes = True
        next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[
            "Base Color"
        ].default_value = (*rgb, 1)
        mats[hue] = m
    return mats[hue]


objects = []


def shell(name, rows, hue, kind=0, joint=15, smooth=False):
    """Connect ordered rings. Skinned rings can interpolate between joints."""
    n = len(rows[0])
    faces = []
    for i in range(len(rows) - 1):
        for j in range(n):
            a = i * n + j
            b = i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    faces.extend((tuple(reversed(range(n))), tuple(range((len(rows) - 1) * n, len(rows) * n))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([p for r in rows for p in r], [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    groups[section].objects.link(ob)
    mesh.materials.append(material(hue))
    if smooth:
        for i in range(len(faces) - 2):
            mesh.polygons[i].use_smooth = True
    if isinstance(joint, int):
        joint = [(joint, joint, 0)] * len(rows)
    if section == 0:
        for k in {j for a, b, w in joint for j in (a, b)}:
            group = ob.vertex_groups.new(name=bones[k])
            for i, (a, b, w) in enumerate(joint):
                weight = (1 - w if a == k else 0) + (w if b == k else 0)
                if weight > 0:
                    group.add(list(range(i * n, i * n + n)), weight, "REPLACE")
    objects.append((ob, kind, joint, n))
    return ob


section = 0


# Cross sections from sole to crown in centimetres, facing +X.
def garment(name, joint, hue, levels, n=10):
    rows = []
    for z, x, y, rx, ry, *tilt in levels:
        ring = []
        for i in range(n):
            a = i * tau / n
            ring.append(
                ((x + rx * cos(a)) * 0.01, (y + ry * sin(a)) * 0.01, (z + (tilt or [0])[0] * cos(a)) * 0.01)
            )
        rows.append(ring)
    shell(name, rows, hue, 7, joint, True)


coat = "bf3c1b"
hem = "892b19"
boots = "242327"
trousers = "34383d"
skin = "d3b39b"
hair = "251d1c"
garment(
    "Weatherproof smock",
    [(0, 1, w) for w in (0, 0, 0.24, 0.66, 1, 1, 1, 1, 1)],
    coat,
    [
        (77, 0, 0, 17, 21, 2),
        (80, 0, 0, 17, 21, 2),
        (93, -1, 0, 13, 17),
        (98, 0, 0, 12, 16),
        (111, -1, 0, 13, 16),
        (124, 0, 0, 13, 16.5),
        (130, -1, 0, 10, 17),
        (134, -1, 0, 8, 12),
        (137, -1, 0, 7, 8),
    ],
    14,
)
garment("Turned hem", 0, hem, [(76, 0, 0, 16, 21, 2), (78, 0, 0, 17, 21.5, 2)])
garment("Collar", 1, hem, [(130, -1, 0, 9, 9), (135, 1, 0, 9, 9.5), (139, 1, 0, 8, 8.5, -1)])
garment(
    "Folded hood",
    1,
    coat,
    [
        (117, -13, 0, 2, 4),
        (121, -13, 0, 3.5, 8),
        (130, -10, 0, 5, 12),
        (135, -8, 0, 6, 12, 2),
        (138, -7, 0, 5, 9, 1),
    ],
)
garment("Neck", 2, skin, [(132, 0, 0, 5, 6), (148, 2, 0, 6, 6)])
garment(
    "Jaw and cheek",
    2,
    skin,
    [(142, 9, 0, 3, 4), (145, 5, 0, 8, 7, -1), (152, 3, 0, 10, 9), (158, 2, 0, 10, 9), (163, 1, 0, 7, 7)],
    12,
)
garment("Nose", 2, skin, [(149, 12, 0, 1, 1.8), (150, 13, 0, 2.1, 1.4), (155, 12, 0, 1, 1)], 6)
garment(
    "Fringe",
    2,
    hair,
    [
        (150, 0, 0, 11, 8, 7),
        (153, 1, 0, 13, 10, 5),
        (160, 1, 0, 13, 10, 2),
        (165, 1, 0, 10, 9),
        (168, 0, 0, 4, 4),
    ],
    14,
)
garment("Knot", 2, hair, [(152, -10, 0, 4, 3), (157, -13, 0, 6, 6), (163, -12, 0, 5, 5), (165, -11, 0, 2, 3)])
for side, i, j in [(1, 3, 9), (-1, 6, 12)]:
    y = side * 8
    garment(
        "Work trousers",
        [(i, i + 1, w) for w in (1, 1, 1, 1, 0.65, 0.25, 0)] + [(i, 0, 0.4), (i, 0, 1)],
        trousers,
        [
            (11, 0, y, 5, 5),
            (21, 0, y, 6, 6),
            (30, -1, y, 7, 6),
            (41, 0, y, 6, 5),
            (46, 1, y, 7, 6),
            (50, 0, y, 7, 7),
            (59, 0, y, 8, 7),
            (74, 0, y, 8, 7.8),
            (87, 0, y, 7, 6),
        ],
    )
    garment("Boot sole", i + 2, "141518", [(0, 5, y, 12, 5), (2, 5, y, 13, 5.5)], 12)
    garment(
        "Laced boot",
        i + 2,
        boots,
        [(1.5, 5, y, 13, 5.5), (5, 5, y, 13, 6), (8, 2, y, 9, 6, -2), (14, 0, y, 6, 6), (17, 0, y, 6.6, 6.7)],
        12,
    )
    y = side * 18
    # Keep the seam on the coat as the upper arm swings beneath it.
    garment(
        "Raglan sleeve",
        [(j, j + 1, w) for w in (1, 1, 1, 0.7, 0.14, 0)] + [(j, 1, w) for w in (0.12, 0.42, 0.8, 1)],
        coat,
        [
            (80, 0, y, 4.5, 4.6),
            (85, 0, y, 5, 4.7),
            (96, 0, y, 5.5, 5.2),
            (101, 0, y, 5.4, 5),
            (106, 0, y, 5.7, 5),
            (110, 0, y, 5.5, 5),
            (121, 0, side * 17, 6.1, 5.1),
            (127, 0, side * 16, 6.3, 5.3),
            (131, -1, side * 14, 6, 5.5),
            (135, -1, side * 9, 4, 3.5),
        ],
    )
    garment("Cuff", j + 1, hem, [(77, 0, y, 4, 4), (81, 0, y, 5, 5)])
    garment(
        "Fingers",
        j + 2,
        skin,
        [(64, 1, y, 2, 1.6), (69, 0, y, 4, 2), (74, 0, y, 4, 2.6), (79, 0, y, 3, 2.5)],
        8,
    )
    garment("Thumb", j + 2, skin, [(68, 5, y - side, 1, 1), (73, 4, y, 1.5, 1.5), (75, 2, y, 1, 1)], 6)
    garment(
        "Ear",
        2,
        skin,
        [(149, 2, 8.5 * side, 1, 0.7), (152, 2, 9 * side, 2, 1.3), (154, 2, 9 * side, 1, 1)],
        6,
    )

# A quiet, slightly crouched stride. Solve the knee from each ankle
# target. The supporting boot travels at 1.4 metres per cycle.
rest = [(0, 0, 0.88), (0, 0, 0.96), (0, 0, 1.39)]
for side in (1, -1):
    rest.extend([(0, 0.08 * side, z) for z in (0.88, 0.48, 0.08)])
for side in (1, -1):
    rest.extend([(0, side * y, z) for y, z in [(0.16, 1.27), (0.18, 1.03), (0.18, 0.78)]])
contact = [
    (0, 0.35, 0, -12),
    (0.08, 0.238, 0, 0),
    (0.38, -0.182, 0, 0),
    (0.50, -0.35, 0, 15),
    (0.59, -0.426, 0.034, 38),
    (0.70, -0.26, 0.105, 36),
    (0.81, 0.028, 0.09, 14),
    (0.91, 0.289, 0.056, -6),
    (0.96, 0.357, 0.026, -13),
    (1, 0.35, 0, -12),
]
T = M.Translation


def hinge(k, y, x=0, z=0):
    center = V(rest[k])
    return (
        T(center)
        @ M.Rotation(radians(z), 4, "Z")
        @ M.Rotation(radians(y), 4, "Y")
        @ M.Rotation(radians(x), 4, "X")
        @ T(-center)
    )


def pose(t):
    a = t * tau
    wave = cos(a - 0.28)
    root = T((0, 0, -0.07 - 0.022 * cos(2 * a - 0.52)))
    torso = root @ hinge(1, 13 + 1.6 * sin(2 * a), 1.6 * wave, -12 * wave)
    out = [root, torso, torso @ hinge(2, -11 + 2 * sin(2 * a - 0.7), 0, 11 * wave)]
    for j in (3, 6):
        u = (t + (j - 3) / 6) % 1
        for l, r in pairwise(contact):
            if l[0] <= u <= r[0]:
                x, h, p = [m + (n - m) * (u - l[0]) / (r[0] - l[0]) for m, n in zip(l[1:], r[1:])]
                break
        ankle = h + 0.08 * cos(radians(p)) + max(0.17 * sin(radians(p)), -0.07 * sin(radians(p)))
        rise = 0.88 + root.translation.z - ankle
        mid = -atan2(x, rise) * 360 / tau
        bend = acos(min(1, hypot(x, rise) / 0.8)) * 360 / tau
        thigh = root @ hinge(j, mid - bend)
        shin = thigh @ hinge(j + 1, 2 * bend)
        out.extend([thigh, shin, shin @ hinge(j + 2, p - mid - bend)])
    for j, s in [(9, 1), (12, -1)]:
        arm = torso @ hinge(j, 2 + 28 * s * wave, 7 * s)
        fore = arm @ hinge(j + 1, -28 + 12 * s * wave, -6 * s)
        out.extend([arm, fore, fore @ hinge(j + 2, 6)])
    return out


arm = bpy.data.armatures.new("Nell • walk")
rig = bpy.data.objects.new("Walker", arm)
groups[0].objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, center in zip(bones, rest):
    bone = arm.edit_bones.new(name)
    bone.head = center
    bone.tail = bone.head + V((0, 0, 0.07))
bpy.ops.object.mode_set(mode="OBJECT")
for ob, *_ in objects:
    ob.modifiers.new("Walk", "ARMATURE").object = rig
track = bytearray()
for f in range(33):
    for name, m in zip(bones, pose(f / 32)):
        pb = rig.pose.bones[name]
        pb.matrix = m @ arm.bones[name].matrix_local
        pb.keyframe_insert(data_path="location", frame=f + 1)
        pb.keyframe_insert(data_path="rotation_quaternion", frame=f + 1)
        if f < 32:
            for i in range(3):
                track += pack("<4f", *m[i])
scene.frame_set(2)

# The service gallery is open behind the apron. The small space between
# slabs and the lip of the drain catch the light even at a grazing angle.
section = 1
iron = "34383b"
black = "17191b"
stone = "858580"
wall = "50565b"


def box(name, center, size, hue=iron, kind=0, axis=0):
    x, y, z = center
    w, d, h = [s * 0.5 for s in size]
    rows = [
        [
            (x + a * cos(axis) - b * sin(axis), y + b * cos(axis) + a * sin(axis), z + c)
            for a, b in [(-w, -d), (w, -d), (w, d), (-w, d)]
        ]
        for c in (-h, h)
    ]
    shell(name, rows, hue, kind)


def pipe(name, path, r, hue=iron, kind=2, n=8, joint=15):
    path = list(map(V, path))
    rows = []
    for i, p in enumerate(path):
        direction = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if not i:
            axis = V((0, 0, 1) if abs(direction.z) < 0.95 else (1, 0, 0))
        v = direction.cross(axis).normalized()
        axis = v.cross(direction)
        rows.append([p + r * (axis * cos(tau * j / n) + v * sin(tau * j / n)) for j in range(n)])
    shell(name, rows, hue, kind, joint, True)


def cable(a, b, slack, r=0.022):
    path = []
    for i in range(25):
        u = i / 24
        path.append(V(a).lerp(V(b), u) - V((0, 0, slack * 4 * u * (1 - u))))
    pipe("Drop cable", path, r, black, n=5)


def rail(x0, x1, y, z):
    count = 1 + int(abs(x1 - x0) / 1.8)
    for i in range(count + 1):
        x = x0 + (x1 - x0) * i / count
        box("Stanchion", (x, y, z + 0.52), (0.047, 0.06, 1.04), black)
    for h in (0.48, 1.03):
        pipe("Rail", [(x0, y, z + h), (x1, y, z + h)], 0.032, black, n=6)


box("Apron", (0, 0, -0.45), (26, 8, 0.78), black)
for i in range(-5, 5):
    for j in range(-2, 2):
        box(
            "Slab",
            (2.6 * i + 0.48, 2 * j + 1, -0.101),
            (2.592, 1.992, 0.2),
            rng.choice([stone, "82837f", "868682"]),
            1,
        )
for y in (-2.32, 1.98):
    box("Expansion strip", (0, y, 0.001), (24, 0.058, 0.004), iron, 2)
for i in range(46):
    x, y = rng.choice([(-4.3, 0.24), (3.8, 1.72), (-1.3, -2.5), (1, 3.2)])
    x += rng.gauss(0, 0.63)
    y += rng.gauss(0, 0.31)
    r = rng.uniform(0.012, 0.08)
    box("Spall", (x, y, r * 0.2), (2 * r, r, r * 0.44), wall, 0, rng.random() * tau)
# A single open bay framed by concrete and pairs of downpipes.
for x, y in [(-6.06, 1.45), (6.1, 1.35), (-10, 6), (9, 7)]:
    box("Pier", (x, y, 5), (0.92, 1.45, 12), wall)
    box("Plinth", (x, y, 0.33), (1.06, 1.6, 0.66), iron)
    for b in (-0.13, 0.1):
        pipe("Conduit", [(x + b, y - 0.83, 0), (x + b, y - 0.83, 10)], 0.067)
    for z in (0.9, 2.4, 4.8, 6.6):
        box("Clamp", (x, y - 0.85, z), (0.46, 0.13, 0.076), black)
rail(-11, -3.7, 3.92, 0)
rail(2.9, 10, 3.92, 0)
box("Kerb", (0, 3.95, 0.067), (23, 0.12, 0.134), iron)
for x in (-4.65, 5.25):
    box("Relay", (x, 2.74, 0.61), (0.69, 1.08, 1.22), iron)
    box("Lid", (x, 2.74, 1.24), (0.77, 1.16, 0.06), black)
    box("Pilot light", (x, 2.19, 1.06), (0.075, 0.03, 0.057), "fb4131", 5)

section = 2
box("Tail race", (0, 14, -3), (40, 22, 1), iron)
box("Far wall", (0, 20, 6), (52, 1, 22), wall)
for i in range(-3, 4):
    x = 6 * i
    box("Buttress", (x, 18, 6), (1.05, 3, 22), iron)
    # Partly boarded clerestory. Leave most of the elevation in shadow.
    if i in (-2, -1, 0, 2):
        for j in range(5):
            for k in range(5):
                if rng.random() < 0.19 or (i == 0 and k < 2):
                    continue
                value = rng.choice(["b4c2c6", "829196", "9fadb1", "788488", "69787d"])
                box("Wired glass", (x + j * 0.84 + 1.3, 19.37, 4.55 + k * 0.97), (0.79, 0.12, 0.91), value, 3)
for y, z in [(16, 2.66), (10, -0.5)]:
    box("Gantry", (0, y, z - 0.18), (39, 2, 0.36), iron)
    rail(-19, 19, y - 0.95, z)
    for x in range(-17, 18, 5):
        box("Strut", (x, y, z - 2.6), (0.35, 0.8, 5.15), iron)
for x in (-11, -5.7, 7.8, 10.5):
    pipe("Penstock", [(x, 10, -3), (x, 10, 12)], 0.82, iron, n=14)
    for z in (0.38, 4, 7.5):
        pipe("Flange", [(x, 10, z), (x, 10, z + 0.17)], 0.96, iron, n=14)
for i in range(2):
    cable((-6.8, 10 + i * 0.21, 8.5), (7.7, 10 + i * 0.26, 6.4), 0.77 + i * 0.21, 0.025 + i * 0.009)

section = 3
lamp = V((4.6, 4.8, 5.6))
box("Travelling beam", (0, 4.8, 7.56), (25, 0.54, 0.66), black)
for h in (7.21, 7.89):
    box("Flange", (0, 4.8, h), (25, 0.9, 0.085), iron)
box("Winch", (4.6, 4.8, 6.99), (1.6, 1.18, 0.54), iron)
for x in (4.02, 5.18):
    box("Yoke", (x, 4.8, 6.12), (0.134, 0.2, 1.32), black)
pipe("Axle", [(3.93, 4.8, 5.6), (5.27, 4.8, 5.6)], 0.139, iron)
for i in range(3):
    cable((6.3, 2, 7 + i * 0.22), (4.68, 4.85, 6.8), 0.9 + 0.32 * i, 0.032)
# The barrel points along local -Y and pivots around its axle in the shader.
for offset, d, r, kind, hue in [
    (-0.59, 1.03, 0.453, 2, black),
    (-0.7, 0.19, 0.33, 2, iron),
    (0.38, 0.13, 0.511, 2, iron),
    (0.478, 0.04, 0.447, 2, black),
    (0.515, 0.018, 0.392, 4, "fffceb"),
]:
    pipe("Lamp", [lamp - V((0, j, 0)) for j in (offset, offset + d)], r, hue, kind, 24, 16)
for i in range(3):
    end = 4.01 + i * 0.04
    cable((-7, 1.7, 10.1 + i * 0.07), (end, 4.8, 6.99), 1.04 + 0.14 * i, 0.022 + i * 0.005)

# Slack leads hanging from the other end of the crane.
for i in range(3):
    cable((-7, 2.1, 6.83 + i * 0.52), (-4.3, 4.7, 7.36), 1.78 + i * 0.43, 0.026)
pipe("Hoist line", [(-3.1, 4.75, 7.4), (-3.1, 4.75, 4.6)], 0.017, black, n=6)
box("Stop", (-3.1, 4.75, 4.64), (0.11, 0.14, 0.27), black)
pipe(
    "Hoist hook",
    [
        (-3.1, 4.75, 4.6),
        (-3.1, 4.75, 4.42),
        (-3.16, 4.75, 4.34),
        (-3.14, 4.75, 4.25),
        (-3.06, 4.75, 4.24),
        (-3.01, 4.75, 4.34),
    ],
    0.026,
    black,
)
section = 4
rail(-9, -3.48, -3.52, -0.04)
rail(4.36, 9, -3.52, -0.04)
for x in (-5.1, 5.9):
    pipe("Riser", [(x, -3.59, -2), (x, -3.59, 10)], 0.354, black, n=12)
    pipe("Band", [(x, -3.59, 1.24), (x, -3.59, 1.41)], 0.418, iron, n=12)
    box("Base", (x, -3.59, 0.43), (1.04, 1.04, 0.86), black)

# Positions are fixed-point millimetres. Joint indices 15 and 16 select
# static and gimballed geometry, so one draw can include the whole hall.
vb, ib = bytearray(), bytearray()
table = {}
for ob, kind, joint, n in objects:
    mesh = ob.data
    mesh.calc_loop_triangles()
    col = bytes.fromhex(mesh.materials[0].name)
    for tri in mesh.loop_triangles:
        for i in tri.vertices:
            v = mesh.vertices[i]
            q = [round((k + 32) * 1024) for k in v.co]
            assert min(q) >= 0 and max(q) < 65536
            normal = v.normal if mesh.polygons[tri.polygon_index].use_smooth else tri.normal
            a, b, w = joint[i // n]
            data = bytes(
                [k >> 8 for k in q]
                + [a]
                + [k & 255 for k in q]
                + [b]
                + [round(k * 127 + 128) for k in normal]
                + [round(w * 255)]
                + list(col)
                + [kind]
            )
            if data not in table:
                table[data] = len(table)
                vb += data
            ib += pack("<H", table[data])
payload = pack("<2I", len(vb), len(ib)) + vb + ib + track
Path("src/engine/art/meshes/sluice.bin").write_bytes(payload)
print(
    "Sluice", len(ib) // 6, "triangles", len(table), "vertices", len(mats), "colours", len(payload), "bytes"
)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(src / "ThirdShift.blend"), compress=True)
