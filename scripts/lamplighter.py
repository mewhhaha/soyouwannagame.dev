"""Editable source and web pose texture for the quay.
blender -b --factory-startup --python-exit-code 1 -P scripts/lamplighter.py
"""

from math import cos, sin, tau
from pathlib import Path
from random import Random
from struct import pack
from zlib import compress, crc32

import bpy

if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Run in a fresh background session")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
group = bpy.data.collections.new("Quay • Night porter")
scene.collection.children.link(group)
bones = [
    "hips",
    "coat",
    "head",
    "thigh.L",
    "shin.L",
    "thigh.R",
    "shin.R",
    "sleeve.L",
    "glove.L",
    "sleeve.R",
    "glove.R",
    "scarf",
]
colors = {}
ink = "1c1920"
wool = "243749"
edge = "415565"
boot = "36262a"
blue = "182833"
red = "c0361c"
rust = "772218"
gold = "ecad56"
skin = "ba6946"
beard = "473533"
rng = Random(81)


def material(color):
    if color not in colors:
        mat = bpy.data.materials.new(color)
        if bpy.app.version < (5, 0, 0):
            mat.use_nodes = True
        rgb = [(n / 255) ** 2.2 for n in bytes.fromhex(color)]
        mat.diffuse_color = (*rgb, 1)
        next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[
            "Base Color"
        ].default_value = (*rgb, 1)
        colors[color] = mat
    return colors[color]


def loft(name, bone, hue, rings, n=10, power=1.0, fold=0.0):
    """Horizontal tailoring sections in cm, running from sole to cap.
    z, fore/aft centre, lateral centre, half-depth, half-width, optional tilt and crossfade.
    """
    vertices, faces, weights = [], [], []
    for j, row in enumerate(rings):
        z, x, y, a, b, *extra = row
        slope, tilt, blend = (extra + [0, 0, 0])[:3]
        for k in range(n):
            angle = tau * (k + 0.5) / n
            u, v = cos(angle), sin(angle)
            crease = 1.0 + fold * (0.4 * sin(5 * angle + 0.7 * j) + rng.uniform(-0.6, 0.6))
            dx = u * abs(u) ** (power - 1)
            dy = v * abs(v) ** (power - 1)
            vertices.append(
                (
                    (x + a * dx * crease) * 0.01,
                    (y + b * dy * crease) * 0.01,
                    (z + slope * dx + tilt * dy) * 0.01,
                )
            )
            weights.append(blend)
            if j:
                i = (j - 1) * n + k
                h = (j - 1) * n + (k + 1) % n
                faces.append((i, h, h + n, i + n))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(vertices) - n, len(vertices)))])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    group.objects.link(ob)
    ob.data.materials.append(material(hue))
    first, second = bone if isinstance(bone, tuple) else (bone, bone)
    g = ob.vertex_groups.new(name=bones[first])
    if second != first:
        h = ob.vertex_groups.new(name=bones[second])
    for i, w in enumerate(weights):
        if w < 1:
            g.add([i], 1 - w, "REPLACE")
        if w > 0:
            h.add([i], w, "REPLACE")


def trim(name, bone, hue, x, y, z, a, b, c):
    loft(name, bone, hue, [(z - c, x, y, a, b), (z + c, x, y, a, b)], 6, 0.8)


for sign in [1, -1]:
    thigh = 3 if sign > 0 else 5
    shin = thigh + 1
    arm = 7 if sign > 0 else 9
    y = sign * 10
    loft(
        "Twill",
        (thigh, shin),
        "4c4140",
        [
            (17, 0, y, 5.5, 5, 0, 0, 1),
            (24, -1, y, 7, 6, 1, 1, 1),
            (27, -1, y, 7, 6, -2, 0, 1),
            (36, -1, y, 8, 7.3, 1, 1, 1),
            (44, 0, y, 7.2, 6.6, 0, 0, 0.92),
            (48, 0.8, y, 7.9, 7, 1, 0, 0.52),
            (53, -0.2, y, 7, 7, -1, 0, 0.07),
            (60, 0, y, 8.5, 7.8),
            (81, 0, y, 11.3, 9),
            (96, 0, y, 10, 9),
        ],
        10,
        0.85,
        0.084,
    )
    loft("Rubber sole", shin, ink, [(0.4, 5, y, 13.8, 5.5, 0), (3.1, 5, y, 14, 6)], 10, 0.59)
    loft(
        "Boot",
        shin,
        boot,
        [
            (3, 5, y, 14, 6),
            (6, 5, y, 13.5, 6.1, -0.8),
            (8, 3, y, 10, 5.8, -1),
            (13, -0.6, y, 6.6, 5.7),
            (16, 0, y, 7, 6, 0.9),
            (19, 0, y, 6, 6, -1),
            (24, 0, y, 7.1, 6.4, -1),
        ],
        10,
        0.72,
        0.05,
    )
    loft("Turnover", shin, "5c3728", [(21, 0, y, 7.4, 6.8, -0.4), (24, 0, y, 7.6, 7, -0.6)], 8)
    for i in range(3):
        trim("Lace", shin, "a27c54", 10 - 1.6 * i, y, 9 + 1.5 * i, 1.0, 3.0, 0.34)
    y = sign * 26
    loft(
        "Sleeve",
        (arm, arm + 1),
        wool,
        [
            (86, 0, y, 5, 5, 0, 0, 1),
            (89, 0, y, 6.5, 6, 0, 0, 1),
            (96, -0.3, y, 6.6, 6, 1, 0, 1),
            (106, -0.6, y, 7.7, 7, 1, 2, 1),
            (110, -1, y, 7.8, 7, -2, -1, 0.87),
            (114, -0.7, y, 7.9, 7.3, 1, 0, 0.52),
            (119, 0, y, 7.8, 7, 0, 0, 0.08),
            (135, 0, sign * 24, 9.3, 8.8),
            (145, -1, sign * 22, 9, 8, 0, -1 * sign),
            (151, 0, sign * 20, 6, 5, 0, -1 * sign),
        ],
        10,
        1,
        0.092,
    )
    trim("Leather cuff", arm + 1, blue, 0, y, 89, 6.6, 6.3, 2.0)
    loft(
        "Glove",
        arm + 1,
        boot,
        [(74, 3, y, 2, 2), (77, 2, y, 5.2, 3.8), (83, 0.5, y, 5, 4), (89, 0, y, 4.4, 3.6)],
        8,
        0.71,
    )
    trim("Thumb", arm + 1, "604133", 5, y - sign * 2, 81, 1.8, 2.1, 3.7)
    trim("Ear", 2, skin, 1, sign * 8.6, 167, 1.8, 1.4, 2.5)
    trim("Temple", 2, beard, 3, sign * 8, 169, 2.1, 1.6, 3)
    trim("Eye socket", 2, "4b2c26", 9, sign * 4, 170, 1.1, 2.8, 0.85)

loft(
    "Greatcoat",
    (1, 0),
    wool,
    [
        (72, 0, 0, 20, 25, 4, -3, 0.99),
        (75, 0, 0, 20, 25, 4, -3, 0.98),
        (88, 0, 0, 17, 22, 1, 0, 0.95),
        (96, -1, 0, 16.3, 21, 0, 0, 0.82),
        (110, 0, 0, 14, 20, -1, 1, 0.25),
        (113, 0, 0, 15, 20, 0, -1, 0.1),
        (126, 1, 0, 16, 22),
        (138, 0.5, 0, 17, 24),
        (145, -0.5, 0, 15, 26),
        (151, -1, 0, 12, 22),
        (155, -1, 0, 10, 10),
    ],
    16,
    0.86,
    0.066,
)
for sign in [-1, 1]:
    loft(
        "Revers",
        1,
        edge,
        [
            (125, 16, 0, 1.5, 1.5),
            (143, 15, sign * 10, 3.5, 6.6),
            (147, 12, sign * 12, 2, 3.4),
            (153, 6, sign * 12, 3, 5),
        ],
        6,
        0.74,
    )
    for z, x in [(105, 14), (115, 15), (126, 17.1), (136, 17.3)]:
        trim("Brass stud", 1, gold, x, sign * 6, z, 1.2, 1.0, 0.95)
loft("Storm collar", 1, blue, [(147, -2, 0, 16, 18), (157, -3, 0, 14, 16, -3), (161, -5, 0, 12, 14, -4)], 12)
loft(
    "Wool scarf",
    1,
    red,
    [
        (146, 4, 0, 10, 10, -3, 3),
        (151, 2, 0, 15, 15, -3, -1),
        (154, 2, 0, 15, 14, 1, 1),
        (159, 1, 0, 13, 13, 0, -1),
    ],
    14,
    0.94,
    0.06,
)
loft(
    "Scarf end",
    11,
    red,
    [(109, 18, -8, 2, 4, 0, 2), (117, 18, -7, 2, 4.5), (132, 20, -5, 1.2, 4.5), (149, 15, 0, 3, 5)],
    8,
    0.7,
)
trim("Stripe", 11, "ffa547", 18, -7, 116, 2.25, 4.8, 1.0)
loft(
    "Jaw",
    2,
    skin,
    [
        (154, 4, 0, 5, 5),
        (159, 3, 0, 7.8, 7),
        (165, 1, 0, 9.8, 8.2),
        (168, 1, 0, 10, 8.6),
        (171, 0, 0, 9.5, 8.5),
        (175, 0, 0, 10, 9),
        (177, 0, 0, 6, 6),
    ],
    12,
    0.86,
)
loft(
    "Beard",
    2,
    beard,
    [(154, 8, 0, 3, 4), (157, 7, 0, 6, 6), (162, 5, 0, 7, 8), (165, 3, 0, 8.3, 8, 0, 1)],
    12,
    0.77,
    0.1,
)
loft("Nose", 2, "df8852", [(165, 11, 0, 2, 2), (166, 11.5, 0, 2.8, 2.2), (172, 9, 0, 1.8, 1.4)], 6)
loft("Hair", 2, "594439", [(158, -5, 0, 5, 6), (166, -4, 0, 7, 9), (175, -2, 0, 9.7, 9.5)], 10, 0.89, 0.06)
trim("Cap band", 2, ink, 0, 0, 174.4, 11.8, 10.6, 2.2)
loft("Peak", 2, blue, [(172, 10, 0, 7, 9.8, -1.7), (173, 10, 0, 7.1, 10, -1.6)], 12)
loft(
    "Captain's cap",
    2,
    wool,
    [
        (175, 0, 0, 11, 11),
        (178, 1, 0, 13, 12.7, 1),
        (181, 2, 0, 13, 12.7, 2, 1),
        (182, 2, 0, 11, 11, 2, 1),
        (182.7, 2, 0, 5, 5, 2, 1),
    ],
    16,
    1,
    0.04,
)
trim("Cap pin", 2, gold, 11.6, 0, 174.8, 0.6, 1.4, 1.1)
loft(
    "Shoulder strap",
    1,
    "773f26",
    [
        (98, -15, 14, 1.4, 2.5),
        (115, -15, 6, 1.6, 2.6),
        (135, -17, -5, 1.3, 3),
        (148, -14, -13, 1.7, 3),
        (152, -8, -16, 3, 3),
    ],
    6,
    0.5,
)
trim("Satchel", 0, "8d4a27", -16, 8, 96, 7, 14, 12)
trim("Flap", 0, "a75e31", -19, 8, 102, 5.6, 14.4, 5)
trim("Clasp", 0, gold, -25, 8, 96, 1, 2, 2)

# Vertex groups map directly to the joint matrices in the player.
# The scene keeps the original panels editable. The browser only needs
# five RGB triples per triangle corner, indexed by gl_VertexIndex.
width, band = 512, 32
count = 0
data = bytearray(width * band * 5 * 3)
for ob in group.objects:
    me = ob.data
    me.calc_loop_triangles()
    col = bytes.fromhex(me.materials[0].name)
    for tri in me.loop_triangles:
        value = rng.uniform(0.88, 1.1)
        for index in tri.vertices:
            v = me.vertices[index]
            assert all(-2 < k < 2 for k in v.co)
            q = [round((k + 2) * 65535 / 4) for k in v.co]
            normal = (tri.normal * 0.82 + v.normal * 0.18).normalized()
            ids = [bones.index(ob.vertex_groups[g.group].name) for g in v.groups]
            row = [
                [k >> 8 for k in q],
                [k & 255 for k in q],
                [round((k + 1) * 127.5) for k in normal],
                [min(255, round(value * c)) for c in col],
                [ids[0], ids[-1], round(v.groups[0].weight * 255)],
            ]
            for j, triple in enumerate(row):
                i = 3 * (j * width * band + count)
                data[i : i + 3] = bytes(triple)
            count += 1
assert count <= width * band
print("Quay vertices", count, "triangles", count // 3, "materials", len(colors))


def chunk(tag, body):
    return pack(">I", len(body)) + tag + body + pack(">I", crc32(tag + body))


header = pack(">IIBBBBB", width, band * 5, 8, 2, 0, 0, 0)
pixels = compress(b"".join(b"\0" + data[i : i + 3 * width] for i in range(0, len(data), 3 * width)), 9)
Path("src/engine/art/meshes/porter.png").write_bytes(
    b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", pixels) + chunk(b"IEND", b"")
)
source = Path.cwd() / "art-source" / "quay" / "Porter.blend"
source.parent.mkdir(parents=True, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
