"""Morrow Station. Build the editable courier and pack the WebGL mesh.
Run blender -b --factory-startup --python-exit-code 1 -P scripts/morrow.py
"""

import struct
from math import copysign, cos, radians, sin, sqrt, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix as M
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Start a fresh background session")
bpy.ops.wm.read_factory_settings(use_empty=True)
root = Path.cwd()
scene = bpy.context.scene
scene.name = "Morrow • last transmission"
scene.render.fps = 30
scene.frame_end = 180
# Work in cm, right / up / forward. Blender is Z up, in metres.
C = M(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
X, Y, Z = [V(v) for v in M.Identity(3)]


def rot(x=0, y=0, z=0):
    return M.Rotation(radians(y), 3, "Y") @ M.Rotation(radians(z), 3, "Z") @ M.Rotation(radians(x), 3, "X")


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


rig = collection("00 • Pose controls")
groups = [
    collection(name)
    for name in (
        "01 • Field jacket",
        "02 • Helmet",
        "03 • Life support",
        "04 • Sleeves and gloves",
        "05 • Leg assembly",
    )
]
parts = []
joints = []


def joint(name, p):
    ob = bpy.data.objects.new(name, None)
    rig.objects.link(ob)
    ob.empty_display_size = 0.052
    ob.rotation_mode = "QUATERNION"
    joints.append((ob, V(p)))
    return len(joints) - 1


mats = {}


def paint(name, hexcode, kind=0):
    c = bytes.fromhex(hexcode)
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    bs = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    color = tuple((a / 255) ** 2.2 for a in c) + (1,)
    mat.diffuse_color = color
    bs.inputs["Base Color"].default_value = color
    bs.inputs["Roughness"].default_value = [0.39, 0.82, 0.22, 0.11, 0.34][kind]
    if kind in (2, 3):
        bs.inputs["Metallic"].default_value = 0.82
    if kind == 4:
        bs.inputs["Emission Color"].default_value = color
        bs.inputs["Emission Strength"].default_value = 4
    mats[mat] = (c, kind)
    return mat


cream = paint("Ceramic • chalk", "eee4cf")
white = paint("Rescue white", "fff9ea")
silver = paint("Satin titanium", "aebeca", 2)
rust = paint("Emergency orange", "fe521a")
red = paint("Oxide trim", "962713")
rubber = paint("Gaskets", "16212e")
steel = paint("Blackened steel", "3f5264", 2)
cloth = paint("Pressure weave", "374559", 1)
fold = paint("Shadow twill", "1d2735", 1)
khaki = paint("Webbing", "93897c", 1)
suit = paint("Lunar canvas", "b6b5aa", 1)
gold = paint("Copper locks", "e28137", 2)
visor = paint("Solar glass", "c68028", 3)
ice = paint("Running lights", "7cfaff", 4)
led = paint("Signal", "ff6535", 4)


def mesh(name, pts, faces, mat, bevel=0, smooth=True):
    geo = bpy.data.meshes.new(name)
    geo.from_pydata([C @ (V(p) - joints[bone][1]) * 0.01 for p in pts], [], faces)
    geo.materials.append(mat)
    if bevel:
        bm = bmesh.new()
        bm.from_mesh(geo)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel * 0.01, segments=2, profile=0.5, affect="EDGES")
        bm.to_mesh(geo)
        bm.free()
    geo.update()
    for f in geo.polygons:
        f.use_smooth = smooth
    ob = bpy.data.objects.new(name, geo)
    groups[group].objects.link(ob)
    ob.parent = joints[bone][0]
    parts.append((ob, bone))


def box(name, p, size, mat, b=0.25, r=None):
    if r is None:
        r = M.Identity(3)
    pts = [
        V(p) + r @ V((x * size[0] / 2, y * size[1] / 2, z * size[2] / 2))
        for y in (-1, 1)
        for x, z in [(1, 1), (1, -1), (-1, -1), (-1, 1)]
    ]
    mesh(name, pts, bridge(4, 2), mat, min(b, min(size) * 0.4), False)


def bridge(n, h, caps=True):
    faces = []
    for i in range(h - 1):
        for j in range(n):
            a = i * n + j
            b = i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    if caps:
        faces.extend([tuple(reversed(range(n))), tuple(range((h - 1) * n, h * n))])
    return faces


def power(x, q):
    return copysign(abs(x) ** q, x)


def loft(name, sections, mat, n=20, q=0.83, wrinkle=0):
    # height, centre, half-width and front-to-back radius
    pts = []
    for i, (y, x, z, w, d) in enumerate(sections):
        for j in range(n):
            a = tau * j / n
            k = wrinkle * (0.62 * sin(3 * a + 1.6 * i) + 0.38 * cos(5 * a - i))
            pts.append((x + (w + k) * power(sin(a), q), y + 1.3 * k, z + (d + k) * power(cos(a), q)))
    mesh(name, pts, bridge(n, len(sections)), mat)


def shell(name, rows, mat, n=24, q=0.82):
    loft(name, [(h, 0, z, w, d) for h, w, d, z in rows], mat, n, q)


def tube(name, path, radius, mat, n=10):
    pts = []
    last = None
    for i, p in enumerate(path):
        axis = (V(path[min(i + 1, len(path) - 1)]) - V(path[max(i - 1, 0)])).normalized()
        if last is None:
            last = X if abs(axis.x) < 0.8 else Z
        side = axis.cross(last).normalized()
        last = side.cross(axis)
        radius_i = radius[i] if isinstance(radius, list) else radius
        pts.extend(V(p) + radius_i * (last * cos(tau * j / n) + side * sin(tau * j / n)) for j in range(n))
    mesh(name, pts, bridge(n, len(path)), mat)


def disk(p, axis, r, h, mat, n=12):
    a = V(axis).normalized() * h * 0.5
    tube("Lock", [V(p) - a, V(p) + a], r, mat, n)


group = 0
bone = joint("Hips", (0, 94, 0))
shell("Pelvic harness", [(84, 14, 9, 0), (88, 19, 12, 0), (98, 19, 13, 0), (107, 15, 12, 1)], fold)
bone = joint("Spine", (0, 101, 0))
shell(
    "Pressure garment",
    [
        (96, 16, 11, 0),
        (102, 17, 11, 0),
        (109, 16, 12, 0),
        (116, 17, 12, 1),
        (133, 21, 14, 1),
        (142, 22, 12, 0),
        (147, 12, 9, 0),
    ],
    cloth,
)
for i in range(4):
    y = 103 + i * 3.35
    shell(
        "Articulated abdomen",
        [(y, 16, 11, 1), (y + 1, 17, 12.6, 1), (y + 3, 17.4, 12, 1), (y + 4, 16, 11, 1)],
        steel if i == 3 else fold,
    )
shell("Safety belt", [(95, 18, 13, 0), (96, 20, 14, 0), (101, 20, 14, 0), (102, 18, 13, 0)], rubber, 24, 0.7)
for s in (-1, 1):
    for i in range(2):
        x = s * (9 + i * 8.9)
        z = 14 - 5 * i
        r = rot(y=s * (19 + 39 * i))
        box("Stowage", (x, 98, z), (8, 11, 5), khaki, 1, r)
        box("Flap", (x, 101, z + 0.4), (8.2, 5.6, 5.4), fold, 0.55, r)
        box("Pull tab", (x, 100, z + 1), (2, 5, 5.2), rust, 0.14, r)
box("Clasp", (0, 99, 15), (9, 6.6, 2.4), silver, 0.5)
box("Clasp inset", (0, 99, 16.3), (6, 3, 0.4), steel, 0.1)
shell(
    "Vest lining",
    [(113, 15, 11, 1), (116, 18, 13, 1), (136, 22, 14, 1), (145, 21, 13, 1), (150, 14, 10, 1)],
    rubber,
)
shell(
    "Rescue cuirass",
    [
        (115, 15, 12, 1),
        (118, 18, 13, 1),
        (129, 21, 15, 1),
        (136, 22, 15, 1),
        (142, 21, 13, 1),
        (149, 13, 11, 1),
    ],
    cream,
    28,
    0.74,
)
shell("Rescue stripe", [(120, 18.9, 13.8, 1), (124, 20, 14.55, 1)], rust, 28, 0.74)
for s in (-1, 1):
    x = s * 15
    tube(
        "Pack strap",
        [(s * 14, 123, 12), (x, 135, 13), (x, 144, 10), (x, 148, 5), (x, 148, -9), (s * 13, 139, -16)],
        2.65,
        fold,
        8,
    )
    box("Adjuster", (x, 134, 14), (6.1, 8.2, 2), steel, 0.5, rot(y=s * 19))
    box("Adjuster bar", (x, 134, 15.2), (5, 1.3, 1), silver, 0.18, rot(y=s * 19))
    for y in (143, 139):
        disk((s * 9, y, 14.7), Z, 0.53, 0.9, steel)
    tube("Chest guard seam", [(s * 1, 116, 14), (s * 10, 120, 14.1), (s * 17, 129, 12.2)], 0.32, steel, 6)
box("Telemetry gasket", (0, 131, 16.5), (19, 13, 3.8), rubber, 1)
box("Telemetry housing", (0, 131.4, 18.2), (17.6, 11.4, 2), rust, 0.7)
box("Display", (0, 133, 19.2), (14, 5.5, 0.9), steel, 0.35)
for i in range(6):
    box("Battery", (-5 + i * 1.16, 133, 19.7), (0.72, 2.4, 0.24), ice if i < 4 else silver, 0)
for i in range(3):
    box("Speaker", (4, 132 + i, 19.71), (3.8, 0.45, 0.21), rubber, 0)
for i in range(4):
    box("Selector", (-5.3 + 3.45 * i, 128.2, 19.33), (2.6, 1.9, 0.75), white if i < 3 else red, 0.15)
for y, r, h, m in [
    (148, 15, 4, steel),
    (150, 15.4, 1.6, silver),
    (152, 14.5, 2.9, rubber),
    (153.5, 15, 1.3, rust),
]:
    disk((0, y, 1), Y, r, h, m, 32)

group = 2
box("Life support chassis", (0, 130, -17), (38, 48, 17), steel, 3)
box("Enamel cover", (0, 133, -24), (33, 40, 9), cream, 2)
box("Radiator", (0, 138, -28), (26, 16, 2), rubber, 0.7)
for i in range(6):
    box("Radiator fin", (0, 132 + i * 2.35, -29), (24, 1, 1), silver, 0.15)
box("Emergency panel", (0, 121, -28), (29, 10, 3), rust, 1)
for s in (-1, 1):
    x = s * 19
    disk((x, 130, -20), Y, 5, 38, rust)
    for y in (113, 145, 150):
        disk((x, y, -20), Y, 5.35, 3.8, steel)
    disk((x, 153, -20), Y, 3.5, 3, silver)
    box("Beacon", (x, 155, -20), (5, 1.6, 4), ice, 0.4)
    path = [
        (s * 9, 117, 13),
        (s * 10, 113, 17),
        (s * 13, 109, 18),
        (s * 19, 107, 14),
        (s * 22, 108, 5),
        (s * 22, 109, -10),
        (x, 113, -17),
    ]
    tube("Air return", path, 1.63, rubber)
    for i in (0, 1, 3, 5):
        disk(path[i], V(path[min(6, i + 1)]) - V(path[max(i - 1, 0)]), 1.95, 1.7, gold)
tube("Aerial", [(16, 152, -18), (16, 163, -18), (16, 181, -18)], [0.7, 0.48, 0.22], steel, 8)
disk((16, 181, -18), Y, 0.45, 1.4, led)

group = 1
bone = joint("Helmet", (0, 151, 1))
shell(
    "Helmet • ceramic shell",
    [
        (152, 11, 11, 1),
        (154, 14, 14, 2),
        (161, 16, 16, 2),
        (170, 16.5, 17, 2),
        (177, 15.5, 15.8, 2),
        (182, 12.7, 13, 2),
        (185, 8.8, 9, 2),
        (187, 3, 3, 2),
        (187.3, 0.15, 0.15, 2),
    ],
    cream,
    36,
    0.94,
)


# Concentric superellipse rings for the seal, metal lip and convex gold visor.
def glass(name, rings, mat, cap=False):
    pts = []
    n = 48
    for scale, depth in rings:
        for i in range(n):
            a = i * tau / n
            x = power(sin(a), 0.73) * scale
            y = power(cos(a), 0.74) * scale
            pts.append(
                (
                    15.7 * x,
                    168.4 + 11.9 * y + 0.85 * x * x,
                    2 + depth * sqrt(max(0.02, 1 - 0.67 * x * x - 0.38 * y * y)),
                )
            )
    faces = bridge(n, len(rings), False)
    if cap:
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    mesh(name, pts, [tuple(reversed(f)) for f in faces], mat)


glass("Recess", [(1.09, 15), (1.08, 19.45), (1.01, 20.25), (0.965, 20.45)], rubber)
glass("Foil rim", [(1.035, 20.2), (1, 20.9), (0.964, 20.94)], silver)
glass("Visor gasket", [(0.98, 20.88), (0.94, 21.21), (0.90, 21)], fold)
glass("Sun shield", [(0.935 - i * 0.0715, 21.18 + 0.25 * i / 13) for i in range(14)], visor, True)
for s in (-1, 1):
    for x, r, h, m in [
        (15.5, 7.9, 3.1, rubber),
        (17, 6.7, 2.5, cream),
        (18.3, 5.7, 0.88, rust),
        (18.9, 4.35, 0.8, steel),
        (19.4, 2.5, 0.8, silver),
    ]:
        disk((s * x, 167.5, 1), X, r, h, m, 24)
    box("Temple", (s * 16, 175, 5), (4.5, 5.8, 9), steel, 0.8)
    box("Lamp", (s * 16, 175, 9.6), (3.4, 3.6, 0.5), ice, 0.2)
    tube(
        "Jaw hinge", [(s * 15.3, 165, 5), (s * 14.9, 159, 9), (s * 10, 155, 13), (s * 6, 154, 15)], 1.9, cream
    )
box("Chin seal", (0, 155.7, 16.7), (11, 4.4, 3.5), steel, 0.9)
for i in range(6):
    box("Intake", (-3.75 + i * 1.5, 155.7, 18.5), (0.74, 2, 0.4), rubber, 0)

group = 3
for s in (-1, 1):
    side = "L" if s < 0 else "R"
    bone = joint("Shoulder " + side, (s * 23, 140, 0))

    def sleeve(name, rows, mat, rough=0, s=s):
        loft(name, [(y, s * x, z, r, d) for y, x, z, r, d in rows], mat, 16, 0.91, rough)

    sleeve(
        "Bicep",
        [
            (105, 28, 2, 5, 5),
            (108, 28, 2, 7, 7),
            (111, 28, 2, 7.4, 8),
            (114, 28, 1, 6.6, 6.9),
            (118, 28, 1, 8, 7.9),
            (122, 27, 1, 7.4, 7),
            (132, 26, 0, 8.5, 9),
            (139, 24, 0, 9, 10),
            (145, 23, 0, 7, 8),
        ],
        cloth,
        0.43,
    )
    sleeve(
        "Shoulder cup",
        [
            (127, 26, 0, 8.8, 9.5),
            (130, 26, 0, 9.8, 10.6),
            (140, 24, 0, 10.8, 11),
            (145, 23, 0, 9.6, 9.7),
            (148, 22, 0, 6, 6),
            (149, 22, 0, 2, 2),
        ],
        rust,
    )
    sleeve("Cup edge", [(126, 26, 0, 8, 9), (127, 26, 0, 9.25, 10), (129, 26, 0, 9.8, 10.6)], steel)
    sleeve("Reflective tape", [(132, 25.6, 0, 10.3, 11), (134, 25.4, 0, 10.55, 11.3)], white)
    r = rot(y=s * 46, z=-s * 9)
    box("Unit patch", (s * 31.7, 139, 7.7), (7, 6, 1), rubber, 0.4, r)
    for i in (-1, 1):
        box(
            "Chevrons",
            V((s * 31.7, 139, 7.7)) + r @ V((i * 1.35, 0, 0.54)),
            (1.7, 4, 0.2),
            white,
            0,
            r @ rot(z=-18),
        )
    bone = joint("Elbow " + side, (s * 28, 108, 2))
    sleeve(
        "Flex",
        [
            (94, 30, 4, 6.3, 6.2),
            (100, 29, 3, 7.2, 7.7),
            (105, 28, 2, 7.6, 7.4),
            (108, 28, 2, 7.1, 7.2),
            (111, 28, 2, 6.2, 6.6),
            (114, 28, 2, 3.8, 4.2),
        ],
        fold,
        0.4,
    )
    sleeve(
        "Bracer",
        [(81, 31, 7, 5.6, 5), (85, 31, 6, 6.1, 6), (98, 29, 3, 8.1, 8.7), (102, 29, 3, 7.7, 8.4)],
        cream,
    )
    sleeve("Bracer band", [(94, 29.7, 4, 8, 8.3), (97, 29.3, 3.3, 8.3, 8.8)], rust)
    box("Cuff display", (s * 33, 89, 11.6), (7, 8, 2), steel, 0.6, rot(-12, s * 26))
    for i in range(3):
        box("Pulse", (s * 33, 87 + i * 1.6, 13 - i * 0.3), (4.5, 0.75, 0.3), ice, 0.07, rot(-12, s * 26))
    for y, m in [(79, steel), (81, gold), (83, rubber)]:
        disk((s * 31, y, 7), Y, 6.2, 2, m, 16)
    bone = joint("Glove " + side, (s * 31, 79, 7))
    sleeve(
        "Palm",
        [(67, 31, 8, 3.8, 4.9), (70, 31, 8, 4.2, 6), (75, 31, 8, 4.4, 5.9), (80, 31, 7, 4.2, 4.6)],
        fold,
    )
    box("Metacarpal shield", (s * 34.7, 73, 8), (1.6, 7, 8.4), cream, 0.65)
    for k in range(4):
        z = 12.3 - k * 2.7
        end = [61, 60, 61, 62.6][k]
        tube(
            "Digit",
            [
                (s * 32, 69, z),
                (s * 32, 66, z),
                (s * 30, end + 1, z),
                (s * 27, end, z),
                (s * 26, end + 0.5, z),
            ],
            [1.5, 1.53, 1.42, 1.32, 0.81],
            rubber,
            8,
        )
        box("Knuckle", (s * 33.3, 67, z), (1.3, 3.3, 2.1), khaki, 0.33)
    tube(
        "Thumb",
        [(s * 30, 74, 11), (s * 28, 71, 13), (s * 26, 68, 13), (s * 25, 67, 12)],
        [2.5, 2.1, 1.8, 1.19],
        rubber,
        9,
    )
group = 4
for s in (-1, 1):
    side = "L" if s < 0 else "R"
    bone = joint("Hip " + side, (s * 11, 93, 0))

    # A gentle bend through the knee keeps the leg off the IK singularity.
    def leg(name, rows, mat, wr=0, n=16, s=s):
        loft(name, [(h, s * (11 + 0.079 * (93 - h)), z, w, d) for h, w, d, z in rows], mat, n, 0.81, wr)

    leg(
        "Trouser",
        [
            (47, 7, 8, 5),
            (52, 8.6, 9, 5),
            (56, 9, 8, 4),
            (60, 8.6, 9, 4),
            (63, 10, 10, 3),
            (72, 10, 10.8, 2),
            (82, 11.3, 11.7, 1),
            (90, 11.1, 12, 0),
            (95, 10, 10, 0),
            (98, 8, 8, 0),
        ],
        suit,
        0.58,
    )
    for y in (61, 79):
        leg("Cargo strap", [(y, 10.9, 11.7, 2.6), (y + 3, 11, 11.8, 2.3)], fold)
    box("Cargo pocket", (s * 23.4, 71, 5), (6, 18, 14), cloth, 1.35, rot(y=s * 12))
    box("Pocket flap", (s * 24.1, 77, 5), (6.3, 6, 14.4), steel, 0.77, rot(y=s * 12))
    box("Leg plate", (s * 14, 71, 12), (12.3, 14, 3.4), cream, 0.95, rot(-5, s * 7))
    box("Leg stripe", (s * 14, 68, 13.8), (11.3, 2.3, 0.3), rust, 0, rot(-5, s * 7))
    bone = joint("Knee " + side, (s * 14.5, 52, 5))
    leg(
        "Gaiter",
        [
            (10, 7, 7, 0),
            (16, 7.6, 8.9, 0),
            (20, 7.8, 9.1, 1),
            (26, 8.55, 9.3, 1),
            (34, 9.5, 10, 3),
            (42, 8, 9, 4),
            (47, 8.6, 9, 5),
            (52, 9, 9, 5),
            (57, 7, 8, 5),
        ],
        cloth,
        0.55,
    )
    for h in (16, 20, 36, 43):
        leg("Boot bindings", [(h, 9.1, 10.3, h * 0.10), (h + 2, 9.5, 10.8, h * 0.10)], rubber)
    leg("Boot armour", [(21, 7.8, 9, 2), (24, 9, 10, 2), (35, 10, 11, 3), (39, 9, 10.4, 4)], cream)
    box("Knee cup", (s * 15, 51, 13), (16, 15, 7), steel, 2.7)
    box("Knee armour", (s * 15, 52, 16), (13, 11, 4), rust, 1.45)
    bone = joint("Foot " + side, (s * 18, 10, 0))
    for name, rows, m in [
        ("Outsole", [(0, 10, 16, 5), (2, 10.6, 17, 5), (4, 10.3, 17, 5)], rubber),
        (
            "Boot",
            [(4, 10, 16, 5), (8, 9.9, 16.3, 5), (11, 9, 13, 3), (16, 8, 9.8, 0), (20, 7.6, 8, 0)],
            steel,
        ),
        ("Toe cap", [(4, 10, 7, 16), (7, 10, 7, 16), (10, 8.5, 6, 15)], cream),
    ]:
        loft(name, [(y, s * 18, z, w, d) for y, w, d, z in rows], m, 16, 0.58)
    for i in range(3):
        box("Instep", (s * 18, 11 + i * 2.3, 14 - i * 2.1), (14, 2.2, 3), rubber, 0.43, rot(38))
    for i in range(6):
        box("Tread", (s * 18, 1.6, 18 - i * 5), (21, 2.6, 3), fold, 0.32)


def smooth(t, a, b):
    v = max(0, min(1, (t - a) / (b - a)))
    return v * v * (3 - 2 * v)


def pose(t):
    # The chest leads, then helmet, then hands. Hold the reaction as
    # the material separates. Restore the rest pose while fully hidden.
    hit = t - 1.1
    hold = 1 - smooth(hit, 2.86, 3.27)

    def cue(a, b):
        return smooth(hit, a, b) * hold

    shock = cue(0.015, 0.22) - 0.54 * cue(0.23, 0.82)
    lag = cue(0.07, 0.32) - 0.78 * cue(0.4, 1.06)
    sag = cue(0.27, 1.48)
    reach = cue(0.08, 0.38) - 0.57 * cue(0.55, 1.72)
    sway = sin(t * tau / 6)
    turn = cue(-0.76, -0.07) - cue(0.17, 0.8)
    hip = V((1.3 * sway + 7 * shock + 5 * sag, 93 - 21 * sag - 0.8 * sway, -17 * cue(0.06, 0.68) + 3 * sag))
    matrices = []

    def put(r, p):
        matrices.append((r, p - r @ joints[len(matrices)][1]))

    pelvis = rot(0, -14 + 6 * sway + 15 * shock)
    put(pelvis, hip + Y)
    spine = rot(5 + 2 * sway - 36 * shock + 36 * sag, -12 - 9 * turn + 27 * shock, -2 - 17 * shock + 5 * sag)
    waist = hip + Y * 8
    put(spine, waist)

    def chest(p):
        return waist + spine @ (V(p) - joints[1][1])

    put(spine @ rot(-2 - 15 * lag + 15 * sag, -2 - 16 * turn + 15 * lag, 7 * lag), chest(joints[2][1]))
    for s in (-1, 1):
        up = rot(
            -5 - 7 * s + (28 - 20 * s) * reach - 25 * sag, -12 * s, s * (15 + 19 * reach) - 5 + 7 * reach
        )
        low = up @ rot(
            -18 + s * 6 - 56 * turn * (s == 1) - (36 + 32 * s) * reach - 19 * sag,
            -s * 12,
            -s * (10 + 15 * sag + 8 * reach),
        )
        shoulder = chest((s * 23, 140, 0))
        elbow = shoulder + up @ V((s * 5, -32, 2))
        put(up, shoulder)
        put(low, elbow)
        put(low @ rot(-21 * reach, s * 11, 9 * s * reach), elbow + low @ V((s * 3, -29, 5)))
    for s in (-1, 1):
        a = hip + pelvis @ V((s * 11, 0, 0))
        b = V((s * 20, 10, -s * 12))
        d = b - a
        mid = a + d * 0.5
        bend = (Z - d.normalized() * Z.dot(d.normalized())).normalized()
        knee = mid + bend * sqrt(max(1, 43.6**2 - d.length_squared / 4))
        for start, end in ((a, knee), (knee, b)):
            k = len(matrices)
            v = joints[k + 1][1] - joints[k][1]
            put(v.rotation_difference(end - start).to_matrix(), start)
        put(rot(y=s * 14 - 9), b)
    return matrices


for frame in range(181):
    scene.frame_set(frame + 1)
    for (ob, pivot), (r, p) in zip(joints, pose(frame / 30)):
        ob.location = C @ (p + r @ pivot) * 0.01
        ob.rotation_quaternion = (C @ r @ C.transposed()).to_quaternion()
        ob.keyframe_insert(data_path="location")
        ob.keyframe_insert(data_path="rotation_quaternion")
scene.frame_set(1)
bpy.context.view_layer.update()
for name, frame in [("Intercept", 34), ("Recoil", 41), ("Burn", 67), ("Reassembly", 137)]:
    scene.timeline_markers.new(name, frame=frame)


def studio():
    for name, pos, energy, col, size in [
        ("Sun", (-3, -4, 5), 550, (1, 0.82, 0.61), 3),
        ("Rim", (1, 3, 4), 980, (0.57, 0.82, 1), 2),
        ("Sky", (4, -1, 3), 300, (0.44, 0.63, 1), 3),
    ]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.color = col
        data.shape = "DISK"
        data.size = size
        ob = bpy.data.objects.new(name, data)
        scene.collection.objects.link(ob)
        ob.location = pos
        ob.rotation_euler = (V((0, 0, 1)) - ob.location).to_track_quat("-Z", "Y").to_euler()
    data = bpy.data.cameras.new("Portrait")
    cam = bpy.data.objects.new("Portrait", data)
    scene.collection.objects.link(cam)
    cam.location = (1.75, -4.5, 1.34)
    cam.rotation_euler = (V((0, 0, 1)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    data.lens = 50
    scene.camera = cam
    scene.world = bpy.data.worlds.new("Polar twilight")
    scene.world.color = (0.14, 0.2, 0.29)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 10
    scene.render.resolution_x = 960
    scene.render.resolution_y = 600
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False


studio()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(root / "art-source/morrow/Courier.blend"), compress=True)


# Quantize the rest surface once. Both the burn and the suit shader
# sample this space, so neither swims when the pose changes.
def export():
    from random import Random

    rng = Random(139)
    coords = []
    faces = []
    surfaces = []
    for ob, j in parts:
        geo = ob.data
        start = len(coords)
        pivot = joints[j][1]
        coords.extend(C.transposed() @ v.co * 100 + pivot for v in geo.vertices)
        geo.calc_loop_triangles()
        faces.extend(tuple(start + i for i in tri.vertices) for tri in geo.loop_triangles)
        surfaces.append((geo, j, start))
    tree = BVHTree.FromPolygons(coords, faces, all_triangles=True)
    rays = []
    for i in range(24):
        r = sqrt((i + 0.5) / 24)
        rays.append(V((r * cos(2.4 * i), r * sin(2.4 * i), sqrt(1 - r * r))))

    def ambient(p, n):
        basis = Z.rotation_difference(n)
        pos = p + 0.18 * n
        blocked = 0
        for v in rays:
            distance = tree.ray_cast(pos, basis @ v, 16)[3]
            if distance is not None:
                blocked += 1 - distance / 16
        return round(255 * (1 - blocked / len(rays)))

    def point(p, j, extra):
        fixed = [round((u + 256) * 128) for u in p]
        return bytes([*(a >> 8 for a in fixed), j, *(a & 255 for a in fixed), extra])

    occlusion = {}
    indices = []
    vertices = {}
    weights = []
    sources = []
    for geo, j, start in surfaces:
        c, kind = mats[geo.materials[0]]
        for tri in geo.loop_triangles:
            if tri.area < 1e-11:
                continue
            sources.append((j, [coords[start + i] for i in tri.vertices]))
            weights.append(tri.area)
            for loop in tri.loops:
                p = coords[start + geo.loops[loop].vertex_index]
                normal = C.transposed() @ geo.corner_normals[loop].vector
                data = point(p, j, kind) + bytes(round(127.5 * (1 + x)) for x in normal) + bytes([255]) + c
                if data not in vertices:
                    vertices[data] = len(vertices)
                    occlusion[data] = ambient(p, normal)
                indices.append(vertices[data])
    if len(vertices) > 65535:
        raise ValueError("Too many vertices")
    vb = b"".join(d + bytes([occlusion[d]]) for d in vertices)
    ib = struct.pack(f"<{len(indices)}H", *indices)
    # Area-weighted seeds for sparks detached from the actual surface.
    embers = bytearray()
    for j, (a, b, c) in rng.choices(sources, weights, k=1200):
        u, v = rng.random(), rng.random()
        if u + v > 1:
            u, v = 1 - u, 1 - v
        p = a + (b - a) * u + (c - a) * v
        for corner in [0, 1, 2, 2, 1, 3]:
            embers.extend(point(p, j, corner))
    track = bytearray()
    for i in range(181):
        for r, p in pose(i / 30):
            for k in range(3):
                track.extend(struct.pack("<4f", *r[k], p[k] * 0.01))
    dest = root / "src/engine/art/meshes/morrow.bin"
    assert len(joints) == 15
    header = struct.pack("<3I", len(vb), len(ib), len(embers))
    dest.write_bytes(header + vb + ib + embers + track)
    print(
        "MORROW",
        len(vertices),
        len(indices) // 3,
        len(vb),
        len(ib),
        len(embers),
        len(track),
        dest.stat().st_size,
    )


export()
