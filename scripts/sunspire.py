"""Bracken, courier of Sunspire. Blender metres, profiles specified in cm.
blender -b --factory-startup --python-exit-code 1 -P scripts/sunspire.py
"""

from itertools import pairwise
from math import acos, atan2, cos, hypot, pi, radians, sin, tau
from pathlib import Path
from struct import pack

import bpy
from mathutils import Matrix as M
from mathutils import Vector as V

if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Start a clean background Blender session")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "Sunspire • Dawn post"
scene.render.fps = 60
frames = 32
scene.frame_end = frames
src = Path.cwd() / "art-source" / "sunspire"
src.mkdir(parents=True, exist_ok=True)
groups = []
for name in ["Rig", "Face", "Mane", "Jacket", "Armour", "Leather", "Boots", "Tail", "Silk"]:
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    groups.append(c)
bones = ["Root", "Chest", "Head"]
for chain in (["Thigh", "Shin", "Boot"], ["Upper", "Fore", "Hand"]):
    for side in [".L", ".R"]:
        bones.extend(w + side for w in chain)
for part in ["Tail", "Silk.A", "Silk.B"]:
    bones.extend(f"{part}.{i}" for i in range(6))
bones += ["Coattails", "Pouch", "Knot"]
orange = "ef5a18"
sun = "ff912d"
rust = "ab311b"
ivory = "fff1c8"
milk = "fffbea"
ochre = "f9a02e"
gold = "ffd463"
light = "fff6a3"
brass = "b85c17"
ink = "190f24"
coal = "272038"
plum = "3e304e"
steel = "4c569a"
indigo = "293264"
azure = "50b5d1"
teal = "0b5669"
ocean = "0e7983"
deep = "132c43"
red = "e31832"
wine = "8e1030"
scarlet = "ff4437"
hide = "693427"
chestnut = "a04d23"
umber = "3b2029"
mats = {}


def material(hue):
    if hue not in mats:
        m = bpy.data.materials.new(hue)
        if bpy.app.version < (5, 0, 0):
            m.use_nodes = True
        rgb = [(c / 255) ** 2.2 for c in bytes.fromhex(hue)]
        m.diffuse_color = (*rgb, 1)
        next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[
            "Base Color"
        ].default_value = (*rgb, 1)
        mats[hue] = m
    return mats[hue]


objects = []


def make(name, part, skin, hue, points, faces, smooth=0.65):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([V(v) * 0.01 for v in points], [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    groups[part].objects.link(ob)
    mesh.materials.append(material(hue))
    if isinstance(skin, int):
        skin = [(skin, skin, 0)] * len(points)
    for k in sorted({i for a, b, w in skin for i in (a, b)}):
        group = ob.vertex_groups.new(name=bones[k])
        for i, (a, b, w) in enumerate(skin):
            weight = (1 - w if a == k else 0) + (w if b == k else 0)
            if weight > 0:
                group.add([i], weight, "REPLACE")
    for p in mesh.polygons:
        p.use_smooth = smooth > 0.55
    objects.append((ob, skin, smooth))
    return ob


def close(rows, n):
    faces = []
    for j in range(rows - 1):
        for k in range(n):
            a = j * n + k
            b = j * n + (k + 1) % n
            faces.append((a, b, b + n, a + n))
    return faces + [tuple(reversed(range(n))), tuple(range((rows - 1) * n, rows * n))]


def signed(x, p):
    return abs(x) ** p * (1 if x > 0 else -1)


def loft(name, part, joint, hue, sections, n=12, power=1, smooth=0.72):
    # Sections run upwards. Tilt, bank and second joint weight are optional.
    points = []
    skin = []
    a, b = (joint, joint) if isinstance(joint, int) else joint
    for z, x, y, rx, ry, *opt in sections:
        tilt, bank, w = (opt + [0, 0, 0])[:3]
        for k in range(n):
            u, v = [signed(f(tau * (k + 0.5) / n), power) for f in (cos, sin)]
            points.append((x + rx * u, y + ry * v, z + tilt * u + bank * v))
            skin.append((a, b, w))
    return make(name, part, skin, hue, points, close(len(sections), n), smooth)


def oval(name, part, joint, hue, center, size, n=10):
    x, y, z = center
    a, b, c = size
    return loft(
        name,
        part,
        joint,
        hue,
        [(z + c * sin(t), x, y, a * cos(t), b * cos(t)) for t in [-1.46, -0.85, -0.22, 0.39, 1.0, 1.47]],
        n,
        smooth=0.97,
    )


def sweep(name, part, joint, hue, sections, axis=(0, 1, 0), n=9, smooth=0.65):
    # Cross sections perpendicular to a curved spine. Radii are along
    # the projected reference axis and the perpendicular respectively.
    spine = [V(v[:3]) for v in sections]
    points = []
    for i, (_, _, _, rx, ry) in enumerate(sections):
        t = (spine[min(i + 1, len(spine) - 1)] - spine[max(i - 1, 0)]).normalized()
        b = t.cross(V(axis)).normalized()
        a = b.cross(t)
        for k in range(n):
            q = tau * k / n
            points.append(spine[i] + a * (rx * cos(q)) + b * (ry * sin(q)))
    return make(name, part, joint, hue, points, close(len(spine), n), smooth)


def plate(name, part, joint, hue, points, back, bevel=0.075):
    # Raised appliqué with a narrow turned bevel.
    d = V(back)
    ring = [V(v) for v in points]
    if (ring[1] - ring[0]).cross(ring[2] - ring[0]).dot(d) < 0:
        ring.reverse()
    center = sum(ring, V()) / len(ring)
    verts = [p.lerp(center, bevel) for p in ring] + [p + d * 0.27 for p in ring] + [p + d for p in ring]
    return make(name, part, joint, hue, verts, close(3, len(ring)), 0.12)


def disc(name, part, joint, hue, center, r, normal, thick=1, n=14):
    c = V(center)
    d = V(normal).normalized()
    sweep(
        name,
        part,
        joint,
        hue,
        [
            (*c, r * 0.91, r * 0.91),
            (*(c + d * thick * 0.3), r, r),
            (*(c + d * thick * 0.83), r, r),
            (*(c + d * thick), r * 0.85, r * 0.85),
        ],
        (0, 0, 1),
        n,
        0.22,
    )


# The face is built in planes. The muzzle breaks the silhouette,
# and the eyes and tapered brows wrap round the cheeks.
loft(
    "Fox • cranium",
    1,
    2,
    orange,
    [
        (134, 3, 0, 7, 8),
        (138, 3, 0, 12, 12),
        (143, 2, 0, 14.4, 15.2),
        (149, 2, 0, 14.8, 15.8),
        (156, 1, 0, 14.1, 15),
        (162, -1, 0, 11.3, 12.5),
        (165, -2, 0, 6, 6),
    ],
    20,
    0.93,
    0.95,
)
loft("White blaze", 1, 2, ivory, [(130, 1, 0, 7, 7), (137, 1, 0, 9, 9), (142, 2, 0, 10, 9)], 12)
loft(
    "Muzzle",
    1,
    2,
    ivory,
    [
        (135, 10, 0, 6, 6),
        (137, 12, 0, 9, 9),
        (140, 13, 0, 11.6, 10, 1),
        (143, 13, 0, 11.6, 9, 1.3),
        (145.5, 12, 0, 8, 7.4, 0.4),
    ],
    16,
    0.94,
    0.9,
)
loft(
    "Nose bridge", 1, 2, orange, [(143, 16, 0, 8, 4, 1), (145, 14, 0, 8, 4.6, -0.2), (149, 12, 0, 5, 4.8)], 12
)
loft(
    "Nose",
    1,
    2,
    ink,
    [(141, 24.4, 0, 1.2, 0.7), (143.4, 24, 0, 2.4, 3.8), (145, 23.5, 0, 2.4, 3.6), (145.6, 23, 0, 1.8, 2.8)],
    10,
    0.8,
)
oval("Nose glint", 1, 2, "88636a", (25.1, -0.8, 145.1), (0.62, 1.05, 0.33), 7)
for s in [-1, 1]:

    def face(name, col, pts, depth=0.68, s=s):
        plate(name, 1, 2, col, [(x, y * s, z) for x, y, z in pts], (-depth, -0.6 * s * depth, 0))

    # Eye patches slope backwards toward the temples.
    def eye(name, col, pts, offset):
        face(name, col, [(18.45 - 0.52 * y + offset - 0.09 * abs(z - 150), y, z) for y, z in pts])

    eye("Eye • ink", ink, [(3, 146.6), (4.1, 152.6), (14.6, 155.9), (12.3, 149.5), (10, 147.2)], 0)
    eye("Sclera", milk, [(4, 147.2), (4.7, 151.8), (12.75, 154.1), (11, 149.4), (9.2, 147.4)], 0.28)
    eye(
        "Iris • sea glass",
        "007782",
        [(4.3, 147.1), (4.7, 151.7), (8.7, 152.7), (8.3, 149), (7.2, 147.2)],
        0.55,
    )
    eye("Iris light", "37f8e4", [(4.4, 147.2), (4.6, 149.1), (8.3, 149.8), (7.3, 147.3)], 0.78)
    eye("Pupil", ink, [(5.1, 148.5), (5.1, 151.8), (7.6, 152.4), (7, 149)], 0.99)
    eye("Catchlight", "ffffff", [(6.3, 150.5), (6.3, 151.9), (7.65, 152.1), (7.6, 150.8)], 1.26)
    eye("Brow", ink, [(2.4, 151.3), (3.8, 154.5), (10, 157.1), (15.5, 156), (10, 155.6), (4, 151.4)], 1.0)
    sweep(
        "Grin",
        1,
        2,
        umber,
        [
            (24, 1 * s, 140, 0.13, 0.11),
            (22, 5.9 * s, 139.5, 0.23, 0.22),
            (18, 9 * s, 140, 0.23, 0.22),
            (14.8, 10 * s, 141.5, 0.08, 0.08),
        ],
        (0, 0, 1),
        6,
    )
    for i in range(3):
        z = 142 - 2.6 * i
        sweep(
            "Cheek • cream",
            2,
            2,
            ivory,
            [
                (14, s * 7, 143 - i, 3.3, 2.2),
                (7, s * 11, z, 5.4, 4.2),
                (-2, s * 13, z + 0.8, 6, 4.3 - i * 0.5),
                (-10, s * (18 - i), z + 2, 3.1, 2.5),
                (-19 + i * 3, s * (21 - 2 * i), z + 5, 0.12, 0.12),
            ],
            n=10,
        )
    loft(
        "Ear • dark tip",
        2,
        2,
        ink,
        [
            (153, -3, 10 * s, 5, 6),
            (161, -5, 13 * s, 6.6, 8.2),
            (170, -7, 16 * s, 4.5, 5.3),
            (181, -11, 21 * s, 0.24, 0.25),
        ],
        11,
        0.84,
    )
    loft(
        "Ear • pelt",
        2,
        2,
        orange,
        [
            (153, -3, 10 * s, 5.3, 6.4),
            (161, -5, 13 * s, 7.4, 8.7),
            (167, -6.2, 15 * s, 5.7, 6.6, 1.7, -2.4 * s),
        ],
        11,
        0.84,
    )
    face("Ear • interior", "84362a", [(3, 9, 157), (3.5, 19, 159), (-7, 21, 178), (-1, 13, 169)], 1.3)
    face("Ear • tuft", "ffbd7c", [(3.5, 9, 157), (4.1, 18.3, 160), (-3.9, 20, 173), (1.7, 13.2, 165)], 0.85)
    for j in range(3):
        sweep(
            "Mane",
            2,
            2,
            [rust, orange, orange][j],
            [
                (1, 11 * s, 149 + j * 3, 3, 3),
                (-7, 13 * s, 147 + j * 4, 5, 5),
                (-15, 14 * s, 146 + j * 5, 4.5, 4),
                (-24 - j, 17 * s, 148 + j * 6, 0.1, 0.1),
            ],
        )
    sweep(
        "Temple",
        2,
        2,
        orange,
        [
            (10, s * 6, 158, 3, 3),
            (7, s * 11, 160, 4, 4),
            (-1, s * 16, 157, 3, 2.6),
            (-7, 20 * s, 156, 0.1, 0.15),
        ],
    )
for j in range(3):
    y = (j - 1) * 6
    sweep(
        "Forelock",
        2,
        2,
        [orange, sun, orange][j],
        [
            (12, y, 156, 3, 1),
            (9, y, 161, 5, 4),
            (2, y - 2, 164, 5, 4),
            (-5, y - 3, 165, 3, 3),
            (-13, y - 4, 171 - j * 2, 0.1, 0.1),
        ],
    )

# Hips are at 84 cm, chest pivot at 94, shoulders at 121.
loft(
    "Jacket",
    3,
    (0, 1),
    teal,
    [
        (78, 0, 0, 11, 15),
        (87, 0, 0, 11, 14, 0, 0, 0.2),
        (95, -0.5, 0, 10, 12, 0, 0, 0.6),
        (103, 0, 0, 11, 13, 0, 0, 1),
        (116, 0.5, 0, 14, 17, 0, 0, 1),
        (122, 0, 0, 12, 20, 0, 0, 1),
        (127, 0, 0, 8, 11, 0, 0, 1),
    ],
    16,
    0.91,
)
loft("Waist", 5, 0, umber, [(83, 0, 0, 12, 15), (90, 0, 0, 11.8, 14.6)], 14, 0.84)
trim = lambda name, bone, hue, x, y, z, a, b, c: loft(
    name, 5, bone, hue, [(z - c, x, y, a, b), (z + c, x, y, a, b)], 8, 0.71, 0.18
)
trim("Belt clasp", 0, gold, 12, 0, 86, 1.3, 4, 3.8)
trim("Belt inset", 0, hide, 13, 0, 86, 0.7, 2.7, 2.4)
for s in [-1, 1]:
    sweep(
        "Piping",
        3,
        1,
        gold,
        [
            (10, 5 * s, 91, 0.76, 0.7),
            (12, 5 * s, 106, 0.8, 0.72),
            (14.4, 6 * s, 115, 0.8, 0.7),
            (12, 8 * s, 122, 0.8, 0.75),
        ],
        n=6,
    )

    def skirt(size, hue, shift, s=s):
        plate(
            "Frock",
            3,
            33,
            hue,
            [
                (10, s * 13, 88),
                (-7, s * 16, 90),
                (-44 + size, s * 24, 69 + size),
                (-18, s * 22, 73 + size),
                (6, s * 18, 64 + size),
            ],
            (0, -s * 2, shift),
        )

    skirt(0, gold, 1)
    skirt(1.7, teal, 3)
    sweep(
        "Hem",
        3,
        33,
        deep,
        [
            (-5, 10 * s, 83, 4, 5),
            (-18, 10 * s, 77, 8, 5),
            (-31, 12 * s, 73, 6, 3),
            (-48, 16 * s, 68, 0.3, 0.2),
        ],
    )
# Diagonal strap across the jacket and around the far shoulder.
for side in [-1, 1]:
    sweep(
        "Dispatch strap",
        5,
        1,
        hide,
        [
            (side * 6, -15, 87, 1.7, 3.6),
            (side * 11, -10, 96, 1.3, 3.6),
            (side * 13, -1, 105, 1.2, 3.7),
            (side * 14, 8, 116, 1.3, 3.7),
            (side * 8, 13, 125, 1.8, 3.7),
        ],
        (1, 0, 0),
        8,
        0.35,
    )
plate("Buckle", 5, 1, gold, [(16, -8, 104), (16, -1, 99), (16, 4, 105), (16, -3, 111)], (-1.6, 0, 0))
plate(
    "Buckle inlay",
    5,
    1,
    hide,
    [(16.5, -6, 104), (16.5, -1, 101), (16.5, 2, 105), (16.5, -3, 109)],
    (-1, 0, 0),
)

loft(
    "Dispatch bag",
    5,
    34,
    chestnut,
    [(72, -7, -17, 9, 4), (74, -7, -17, 11, 5.4), (87, -7, -17, 11, 5), (90, -7, -17, 9, 4)],
    10,
    0.43,
)
trim("Bag flap", 34, "c67a38", -7, -19, 86, 11.6, 4.5, 4.7)
trim("Latch", 34, umber, -7, -23, 80, 2.5, 1, 5.3)
trim("Brass", 34, gold, -7, -24, 81, 2, 1.3, 1.8)
for x in [-14, 0]:
    disc("Rivet", 5, 34, gold, (x, -23, 84), 1.25, (0, -1, 0), 0.7, 7)

for s in [1, -1]:
    thigh = 3 if s > 0 else 6
    shin = thigh + 1
    foot = thigh + 2
    arm = 9 if s > 0 else 12
    y = 8 * s
    loft(
        "Breeches",
        3,
        (thigh, shin),
        plum,
        [
            (31, -1, y, 5.7, 5.7, 0, 0, 1),
            (40, 0, y, 6, 6, 0, 0, 1),
            (43, 0.4, y, 6.6, 6, 0, 0, 0.88),
            (47, 0.5, y, 6.9, 6.35, 0, 0, 0.50),
            (50, 0.6, y, 6.8, 6.5, 0, 0, 0.08),
            (54, 0.3, y, 7.7, 6.5, 2, -1),
            (57, 0.4, y, 7.2, 6.8, 1, 1),
            (71, 0, y, 9.3, 8.5),
            (81, 0, y, 10.2, 8.9),
            (87, 0, y, 7.5, 7.2),
        ],
        12,
        0.89,
    )
    loft(
        "Greave",
        6,
        (foot, shin),
        hide,
        [
            (6, 0, y, 5, 5),
            (9, 0, y, 6, 5, 0, 0, 0.25),
            (14, 0, y, 5.3, 5.4, 0, 0, 0.8),
            (20, -0.3, y, 5, 5, 0, 0, 1),
            (32, -0.7, y, 7.5, 6.3, 1, 0, 1),
            (38, 0, y, 7.3, 6.8, 3, 0, 1),
        ],
        11,
        0.87,
    )
    loft(
        "Boot • vamp",
        6,
        foot,
        hide,
        [
            (2.8, 5, y, 12.4, 5.6, 1),
            (5, 5, y, 12.4, 5.9, 1.2),
            (8, 6, y, 11.3, 5.6, 0.5),
            (10, 4, y, 8.2, 5, -1.2),
            (14, -0.3, y, 6.1, 5.3),
        ],
        12,
        0.66,
    )
    loft(
        "Sole", 6, foot, ink, [(0.25, 4.8, y, 12.4, 5.9, 0.26), (3.1, 4.8, y, 12.9, 6.1, 0.8)], 12, 0.65, 0.25
    )
    loft(
        "Toe cap",
        6,
        foot,
        chestnut,
        [(4, 13, y, 5, 5.8), (7.7, 13, y, 5, 5.7), (9, 13, y, 3.9, 5.1)],
        10,
        0.76,
    )
    loft("Ankle welt", 6, foot, umber, [(10, 0, y, 6.3, 5.9, -1), (14, 0, y, 6.3, 5.7, -1)], 9)
    loft("Cuff", 6, shin, brass, [(28, 0, y, 7.5, 6.9, -1), (35, 0, y, 8.3, 7.4, -1)], 12)
    loft("Gold rim", 6, shin, gold, [(32, 0, y, 8.5, 7.6, -2), (36, 0, y, 8.6, 7.8, -1)], 12)
    for k in range(2):
        for direction in [-1, 1]:
            q = y + direction * 7.6
            plate(
                "Wing",
                6,
                shin,
                [ochre, gold][k],
                [(7, q, 27 + k * 3), (-8, q, 27 + k * 4), (-15 - k * 4, q, 34 + k * 6), (-3, q, 33 + k * 4)],
                (0, -direction * 2.0, 0),
            )
    y = s * 22.5
    loft(
        "Sleeve",
        3,
        (arm, arm + 1),
        orange,
        [
            (89, 0, y, 4.9, 4.7, 0, 0, 1),
            (93, 0, y, 5.4, 5.4, 0, 0, 0.46),
            (97, 0.5, y, 6, 5.4),
            (109, -1, y, 6.6, 6.3),
            (117, 0, y, 7.6, 7),
        ],
        10,
    )
    loft(
        "Jacket sleeve",
        3,
        arm,
        teal,
        [
            (101, 0, y, 7.5, 6.9, -1),
            (106, 0, y, 7.9, 7.6, 2, s),
            (110, 0, y, 6.6, 7, 0, 1),
            (118, 0, y, 8.7, 8),
            (123, 0, s * 20, 7.5, 7),
        ],
        11,
        0.86,
    )
    loft("Rolled edge", 3, arm, ocean, [(101, 0, y, 7.7, 7.2, -1), (105, 0, y, 8.1, 7.9, -1)], 10)
    # Overlapping enamel shoulder lames with gold lips.
    for j in [0, 1]:
        z = 114 + 6 * j
        for hue, k in [(gold, 0), ([indigo, steel][j], 2)]:
            loft(
                "Pauldron",
                4,
                arm,
                hue,
                [
                    (z + k, 0, y, 12.7 - k * 0.1, 12 - k * 0.3, 1, -2 * s),
                    (z + 3 + k, 0, y, 11.7, 10.5, 1, -2 * s),
                    (z + 8 + k, 0, y, 7.9, 7, 0, -1 * s),
                    (z + 9 + k, 0, y, 4.6, 3),
                ],
                10,
                0.84,
                0.34,
            )
    disc("Shield pin", 4, arm, gold, (6, y + s * 8, 122), 2.1, (0.5, s, 0.2), 1.2, 8)
    loft(
        "Bracer",
        4,
        arm + 1,
        umber,
        [(69, 0, y, 5, 5), (81, 0, y, 6, 5.8), (90, 0, y, 6.2, 6.5), (94, 0, y, 5, 5)],
        10,
    )
    for z, r in [(70, 6), (87, 7)]:
        loft(
            "Gilt cuff",
            4,
            arm + 1,
            ochre,
            [(z, 0, y, r, r), (z + 2.9, 0, y, r + 0.23, r + 0.25)],
            10,
            0.88,
            0.36,
        )
    q = y + s * 6
    plate(
        "Brass guard",
        4,
        arm + 1,
        gold,
        [(0, q, 70), (-4, q, 75), (-4.3, q, 87), (0, q, 93), (4.5, q, 87), (4, q, 76)],
        (0, -s * 2, 0),
    )
    disc("Bracer stud", 4, arm + 1, brass, (0, q, 86), 1.45, (0, s, 0), 1, 8)
    loft(
        "Glove",
        5,
        arm + 2,
        umber,
        [(57, 1, y, 4.2, 3.8), (61, 1, y, 6.3, 5.8), (67, 0, y, 6.2, 5), (71, 0, y, 4.3, 4.5)],
        10,
        0.66,
    )
    for k in range(3):
        trim("Finger", arm + 2, "4e2c32", 5, y, 60 + k * 3.1, 2.3, 4.5, 1.4)
    oval("Thumb", 5, arm + 2, hide, (5, y - s * 4, 66), (2.8, 2.3, 4), 7)

# Wrapped silk and sunburst clasp
loft(
    "Neckerchief",
    8,
    1,
    wine,
    [(113, 5, 0, 10, 12, -2, 3), (121, 2, 0, 16, 19, -4, 1), (130, -2, 0, 15, 16)],
    15,
)
for j in range(2):
    loft(
        "Silk folds",
        8,
        1,
        [red, "cf1231"][j],
        [
            (117 + 6 * j, 2, 0, 16, 17, -4, 2 - j * 4),
            (121 + j * 6, 2, 0, 18, 18, -5, 2 - j * 4),
            (125 + 6 * j, 1, 0, 16, 17, -4, 2 - j * 4),
        ],
        16,
    )
oval("Knot", 8, 35, red, (-14, 0, 130), (8, 9, 8))
for i in range(10):
    a = tau * i / 10
    q = V((11, -16, 124))
    t = V((cos(a), cos(a) * 0.58, sin(a)))
    b = V((sin(a), sin(a) * 0.58, -cos(a)))
    plate("Sun ray", 4, 1, gold, [q + t * 4 - b * 1.6, q + t * 8.8, q + t * 4 + b * 1.6], (-1, 1, 0))
for i, (c, r) in enumerate([(brass, 6.6), (gold, 5.8), (ochre, 4.7), (gold, 3.9)]):
    disc("Seal", 4, 1, c, (11 + i * 0.5, -16 - i * 0.8, 124), r, (0.55, -1, 0), 1.3)


def chain(start, u):
    p = max(0, min(5, u * 6 - 0.5))
    k = int(p)
    return (start + k, start + min(k + 1, 5), p - k)


# Tail and streamers have six joints each. Use the same weights across
# colour seams, including the two gold stripes on each scarf end.
def plume(start, profile, hue, name):
    n = 16
    vs = []
    weights = []
    for u, r, z in profile:
        for i in range(n):
            a = tau * i / n
            x = -9 - 89 * u
            if u == 0.68:
                x += 6 * cos(6 * a)
            vs.append((x, cos(a) * r * 0.87, z - sin(a) * r))
            weights.append(chain(start, u))
    make(name, 7, weights, hue, vs, close(len(profile), n), 0.92)


plume(
    15,
    [(0, 4, 86), (0.14, 7, 85), (0.3, 11, 86), (0.46, 16.3, 90), (0.56, 18, 93), (0.68, 18, 97)],
    orange,
    "Brush",
)
plume(
    15,
    [(0.68, 18, 97), (0.77, 16.8, 101), (0.86, 13, 106), (0.94, 7.3, 109), (1, 0.4, 107)],
    ivory,
    "Brush • tip",
)
for i in range(7):
    a = tau * i / 7
    vs = []
    weights = []
    for u, base, r in [(0.4, 10, 2), (0.53, 15, 4.7), (0.64, 17, 3.8), (0.74, 21, 0.14)]:
        for j in range(7):
            q = tau * j / 7
            vs.append(
                (
                    -9 - 89 * u,
                    base * 0.85 * cos(a) + r * cos(q),
                    90 + (u - 0.4) * 26 + base * sin(a) - r * sin(q),
                )
            )
            weights.append(chain(15, u))
    make("Tuft", 7, weights, orange if i % 2 else "fa691b", vs, close(4, 7), 0.68)
for j in range(2):
    marks = [0, 0.15, 0.29, 0.43, 0.57, 0.72, 0.81, 0.838, 0.88, 0.907, 1.0]
    for k in range(len(marks) - 1):
        vs = []
        weights = []
        for u in marks[k : k + 2]:
            for dy, dz in [(-0.6, -1), (-1, 0.03), (-0.6, 1), (0.6, 1), (1, 0), (0.6, -1)]:
                vs.append(
                    (
                        -13 - u * (89 - 16 * j) + u * dz * 3,
                        -2 + 4 * j + (j - 0.5) * 18 * u + dy * 1.35 + dz * 3 * sin(7 * u),
                        131 + (3 + j * 21) * u + sin(7 * u + j) * 5 + dz * (7 - j),
                    )
                )
                weights.append(chain(21 + j * 6, u))
        make("Ribbon", 8, weights, gold if k in (6, 8) else [red, "de1131"][j], vs, close(2, 6), 0.42)

# Each joint has a rest pivot in cm. Poses are evaluated as world-space
# transforms so Blender and the web player use the same leg solution.
T = M.Translation


def turn(x=0, y=0, z=0):
    return M.Rotation(radians(z), 4, "Z") @ M.Rotation(radians(y), 4, "Y") @ M.Rotation(radians(x), 4, "X")


def pivot(p, r):
    return T(p) @ r @ T(-V(p))


rest = [(0, 0, 84), (0, 0, 94), (1, 0, 134)]
for s in [1, -1]:
    rest.extend([(0, 8 * s, z) for z in [84, 47, 10]])
for s in [1, -1]:
    rest.extend([(0, 22.5 * s, z) for z in [121, 93, 70]])
for j in range(3):
    for i in range(6):
        u = i / 6
        rest.append(
            (-9 - 89 * u, 0, 86 + 15 * u)
            if j == 0
            else (-13 - u * (89 - 16 * (j - 1)), 0, 131 + u * (3 + (j - 1) * 21))
        )
rest.extend([(0, 0, 86), (-7, -16, 88), (-12, 0, 129)])
assert len(rest) == len(bones) == 36

# Phase, horizontal foot target, sole clearance and toe-down angle.
contact = [
    (0, 32, 0, -12),
    (0.08, 12, 0, 0),
    (0.16, -8, 0, 0),
    (0.23, -25, 0, 17),
    (0.31, -44, 4, 47),
    (0.43, -60, 19, 76),
    (0.54, -49, 29, 76),
    (0.65, -21, 28, 58),
    (0.75, 18, 24, 26),
    (0.86, 44, 15, -5),
    (0.93, 45, 5, -16),
    (1, 32, 0, -12),
]


def foot_path(t):
    for l, r in pairwise(contact):
        if t <= r[0]:
            u = (t - l[0]) / (r[0] - l[0])
            return [x + (y - x) * u for x, y in zip(l[1:], r[1:])]


def pose(t):
    a = t * tau
    wave = sin(a + 0.72)
    bounce = -6 - 4.9 * cos(2 * a - 1.42)
    root = T((0, 0, bounce))
    chest = root @ pivot(rest[1], turn(2 * wave, 19 + 2 * sin(2 * a), -13 * wave))
    head = chest @ pivot(rest[2], turn(-2 * wave, -17 + 2 * cos(2 * a - 0.9), 11 * wave))
    out = [root, chest, head]
    for j in [3, 6]:
        x, h, pitch = foot_path((t + (j - 3) / 6) % 1)
        ankle = h + 10 * cos(radians(pitch)) + max(17 * sin(radians(pitch)), -7 * sin(radians(pitch)))
        dz = 84 + bounce - ankle
        d = hypot(x, dz)
        mid = -atan2(x, dz) * 180 / pi
        bend = acos(min(1, d / 74)) * 180 / pi
        leg = root @ pivot(rest[j], turn(y=mid - bend))
        shin = leg @ pivot(rest[j + 1], turn(y=2 * bend))
        out.extend([leg, shin, shin @ pivot(rest[j + 2], turn(y=pitch - mid - bend))])
    for j, s in [(9, 1), (12, -1)]:
        swing = cos(a - 0.19) * s
        arm = chest @ pivot(rest[j], turn(s * 10, 4 + 56 * swing, 0))
        fore = arm @ pivot(rest[j + 1], turn(-s * 5, -75 + 22 * swing, 4 * s))
        out.extend([arm, fore, fore @ pivot(rest[j + 2], turn(y=-5))])
    for j in [15, 21, 27]:
        parent = root if j == 15 else chest
        for k in range(6):
            if j == 15:
                pitch = 4 * sin(2 * a - k * 0.67 - 1.0) + 1.6
                yaw = 4 * cos(a - k * 0.52)
            else:
                pitch = 8 * sin(2 * a - k * 1.15 + j) - (17 if k == 0 else 0)
                yaw = 4 * sin(a - k * 0.74 + j) + (12 * wave if k == 0 else 0)
            parent = parent @ pivot(rest[j + k], turn(0, pitch, yaw))
            out.append(parent)
    out.extend(
        [
            root @ pivot(rest[33], turn(0, 7 * sin(2 * a) + 9, 3 * wave)),
            root @ pivot(rest[34], turn(0, 9 * sin(2 * a - 0.62), 4)),
            chest,
        ]
    )
    return out


# A flat armature stores the solved transforms for editable playback.
arm = bpy.data.armatures.new("Bracken • stride")
rig = bpy.data.objects.new("Courier", arm)
groups[0].objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, center in zip(bones, rest):
    bone = arm.edit_bones.new(name)
    bone.head = V(center) * 0.01
    bone.tail = bone.head + V((0, 0, 0.085))
bpy.ops.object.mode_set(mode="OBJECT")
for ob, _, _ in objects:
    ob.modifiers.new("Run", "ARMATURE").object = rig
track = bytearray()
for f in range(frames + 1):
    for name, m in zip(bones, pose(f / frames)):
        m = m.copy()
        m.translation *= 0.01
        pb = rig.pose.bones[name]
        pb.matrix = m @ arm.bones[name].matrix_local
        pb.keyframe_insert(data_path="location", frame=f + 1)
        pb.keyframe_insert(data_path="rotation_quaternion", frame=f + 1)
        if f < frames:
            for i in range(3):
                track += pack("<4f", *m[i])

# Sixteen bytes per vertex. Split hard surfaces while retaining shared
# indices on continuous ones, then append 32 frames of 3x4 joint transforms.
vb, ib = bytearray(), bytearray()
table = {}
for ob, skin, smooth in objects:
    mesh = ob.data
    mesh.calc_loop_triangles()
    col = bytes.fromhex(mesh.materials[0].name)
    for tri in mesh.loop_triangles:
        for i in tri.vertices:
            v = mesh.vertices[i]
            q = [round((k + 2) * 16384) for k in v.co]
            assert min(q) >= 0 and max(q) < 65536
            n = (v.normal if smooth > 0.55 else tri.normal).normalized()
            a, b, w = skin[i]
            data = bytes(
                [k >> 8 for k in q]
                + [a]
                + [k & 255 for k in q]
                + [b]
                + [round(127 * k + 128) for k in n]
                + [round(255 * w)]
                + list(col)
                + [int(mesh.materials[0].name in (gold, ochre, steel, brass, light))]
            )
            if data not in table:
                table[data] = len(table)
                vb += data
            ib += pack("<H", table[data])
payload = pack("<2I", len(vb), len(ib)) + vb + ib + track
Path("src/engine/art/meshes/bracken.bin").write_bytes(payload)
print(
    "Bracken", len(ib) // 6, "triangles", len(table), "vertices", len(mats), "colours", len(payload), "bytes"
)
scene.frame_set(9)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(src / "Bracken.blend"), compress=True)
