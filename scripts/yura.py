"""Build Yura in an isolated Blender session. Run from the repository root.
blender -b --factory-startup -t 6 --python-exit-code 1 -P scripts/yura.py
"""

import math
import os
import re
import struct
import zlib
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

root = Path.cwd()
if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Run with --background --factory-startup in a fresh session")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "Yura • Sundown dispatch"
scene.render.fps = 27
scene.frame_start = 1
scene.frame_end = 162
# Model with Y up, Z forward. The Blender scene uses metres and Z up.
scale = 0.0024
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
V = Vector
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def group(name):
    col = bpy.data.collections.new(name)
    scene.collection.children.link(col)
    return col


controls = group("00 • Pose controls")
groups = [
    group(s)
    for s in ("01 • Portrait", "02 • Hair", "03 • Flight suit", "04 • Jacket", "05 • Hands", "06 • Crane")
]
mats = []
names = [
    "Porcelain",
    "Apricot",
    "Rose",
    "Indigo",
    "Violet",
    "Peacock",
    "Jade",
    "Signal",
    "Scarlet",
    "Oxblood",
    "Graphite",
    "Carbon",
    "Ivory",
    "Brass",
    "Gold",
    "Sunlight",
    "Ink",
    "Amber",
    "Plum",
    "Sole",
    "Blush",
    "Feather",
    "Silk",
]
colors = [
    "ffdbca",
    "ffd8bd",
    "de796c",
    "27213e",
    "55487c",
    "13889d",
    "61fff7",
    "f42c39",
    "ad142e",
    "650f29",
    "37354e",
    "1b172d",
    "fff1e3",
    "f69d33",
    "ffdb64",
    "fffac6",
    "110c20",
    "ff731e",
    "765477",
    "514861",
    "974151",
    "ffc634",
    "d3beeb",
]
face_img = bpy.data.images.load(str(root / "public/art/blender/yura-face.webp"))
face_img.pack()
for i, c in enumerate(colors):
    m = bpy.data.materials.new(names[i])
    if m.node_tree is None:
        m.use_nodes = True
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    col = tuple((u / 255) ** 2.2 for u in bytes.fromhex(c)) + (1,)
    m.diffuse_color = col
    bs.inputs["Base Color"].default_value = col
    bs.inputs["Roughness"].default_value = 0.73
    if i == 0:
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = face_img
        tex.location = (-530, 150)
        m.node_tree.links.new(tex.outputs["Color"], bs.inputs["Base Color"])
    mats.append(m)

joints = []


def pivot(name, pos, parent=None):
    ob = bpy.data.objects.new(name, None)
    controls.objects.link(ob)
    ob.empty_display_size = 0.023
    ob.rotation_mode = "QUATERNION"
    if parent is not None:
        ob.parent = joints[parent][0]
    v = V(pos)
    ob.location = C @ (v - (joints[parent][1] if parent is not None else V())) * scale
    joints.append((ob, v, parent))
    return len(joints) - 1


base = pivot("Pelvis", (0, 400, 0))
rib = pivot("Spine", (0, 450, 0), base)
head = pivot("Head", (0, 635, 0), rib)
fringe = pivot("Side locks", (0, 712, 15), head)
tail = pivot("Ponytail", (-19, 713, -37), head)
stream = pivot("Silk streamers", (-19, 713, -37), head)
ears = [pivot("Pendant", (s * 46, 650, 21), head) for s in (-1, 1)]
arm = pivot("Sleeve", (77, 566, 0), rib)
wrist = pivot("Forearm", (126, 466, 5), arm)
palm = pivot("Palm", (178, 542, 73), wrist)
bird = pivot("Sunbird", (206, 604, 80))
wings = [pivot("Fold", (206, 606, 80), bird) for _ in range(2)]
parts = []
layer = 0


def surface(label, pts, faces, paint, joint, uv=None):
    me = bpy.data.meshes.new(label)
    ob = bpy.data.objects.new(label, me)
    groups[layer].objects.link(ob)
    par, center, _ = joints[joint]
    ob.parent = par
    me.from_pydata([C @ (V(p) - center) * scale for p in pts], [], faces)
    me.update()
    palette = list(dict.fromkeys(paint))
    for k in palette:
        me.materials.append(mats[k])
    for f, k in zip(me.polygons, paint):
        f.material_index = palette.index(k)
        f.use_smooth = True
    if uv:
        uvs = me.uv_layers.new(name="Portrait")
        for l in me.loops:
            a, b = uv[l.vertex_index]
            uvs.data[l.index].uv = (a, 1 - b)
    parts.append((ob, joint))
    return me


def grid(n, count, cap=True):
    fs = []
    for i in range(count - 1):
        for j in range(n):
            a = i * n + j
            b = i * n + (j + 1) % n
            fs.append((a, b, b + n, a + n))
    if cap:
        fs.extend((tuple(reversed(range(n))), tuple(range((count - 1) * n, count * n))))
    return fs


# Loft asymmetrical sections. For flowing parts, transport the section along the curve.
def loft(name, rows, mat, joint, n=12, direction=None, shade=None, shape=None):
    pts = []
    pa = []
    for i, (x, y, z, w, d) in enumerate(rows):
        c = V((x, y, z))
        u, v = X, Z
        if direction is not None:
            t = (V(rows[min(i + 1, len(rows) - 1)][:3]) - V(rows[max(0, i - 1)][:3])).normalized()
            v = V(direction).cross(t).normalized()
            u = t.cross(v).normalized()
        for j in range(n):
            a = j * tau / n
            p = c + w * sin(a) * u + d * cos(a) * v
            if shape:
                p = shape(p, i, a)
            pts.append(p)
            if i:
                m = mat if isinstance(mat, int) else mat[i - 1]
                pa.append(shade(i, j, m) if shade else m)
    return surface(name, pts, grid(n, len(rows)), pa + [pa[0], pa[-1]], joint)


def pipe(name, path, r, mat, joint, n=7):
    t = (V(path[1]) - V(path[0])).normalized()
    axis = min((X, Y, Z), key=lambda a: abs(t.dot(a)))
    loft(name, [(*v, r, r) for v in path], mat, joint, n, axis)


def panel(name, points, mat, joint, normal=Z, thick=0.65):
    # Closed, two-sided pattern piece with a narrow edge.
    p = list(map(V, points))
    if (p[1] - p[0]).cross(p[2] - p[0]).dot(normal) < 0:
        p.reverse()
    n = len(p)
    surface(name, [q - normal * thick for q in p] + p, grid(n, 2), [mat] * (n + 2), joint)


def orb(name, pos, r, mat, joint, n=12):
    x, y, z = pos
    a, b, c = r
    loft(
        name,
        [(x, y + b * sin(t), z, a * cos(t), c * cos(t)) for t in (-1.49, -1, -0.54, 0, 0.54, 1, 1.49)],
        mat,
        joint,
        n,
    )


def sweep(name, knots, widths, mat, joint, steps=10, aspect=0.46, axis=X, n=8, shade=None):
    rows = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        weights = [u * u * u, 3 * t * u * u, 3 * t * t * u, t * t * t]
        c = sum((V(p) * w for p, w in zip(knots, weights)), V())
        w = max(0.13, sum(w * r for w, r in zip(weights, widths)))
        rows.append((*c, w, w * aspect))
    loft(name, rows, mat, joint, n, axis, shade)


# Jaw, cheeks, recessed temples, and a narrow nose ridge. Keep the two
# outside columns of the portrait off the ears, including at a three-quarter angle.
def portrait():
    contours = [
        (626, 3, 33, 26, 0),
        (629, 10, 37, 11, 0),
        (634, 19, 39, -6, 0),
        (640, 26, 40, -20, 0),
        (645, 30, 40, -29, 0.5),
        (649, 33, 39.7, -34, 1),
        (655, 36, 40, -39, 6),
        (658, 37, 40, -41, 7),
        (664, 39, 39.4, -43, 3.8),
        (671, 40, 39, -45, 2),
        (678, 40, 39.7, -46, 1.3),
        (685, 40, 41, -46, 0),
        (696, 39, 40, -45, 0),
        (707, 36, 36, -42, 0),
        (719, 30, 29, -35, 0),
        (729, 18, 18, -22, 0),
        (733, 3, 3, -7, 0),
    ]
    n = 40
    uv = []
    pts = []
    for y, w, front, back, bump in contours:
        for j in range(n):
            a = tau * j / n
            x = w * sin(a)
            z = (front + back + (front - back) * cos(a)) / 2
            if cos(a) > 0:
                z += bump * math.exp(-((x / 4.7) ** 2)) + 2.5 * sin(a) ** 2 * cos(a)
            pts.append((x, y, z))
            # The face artwork has the eye line at 44% and lips at 79%.
            u = 0.5 + math.asin(sin(a)) * 40 / 69 if cos(a) > 0 else (1 if x > 0 else 0)
            uv.append((max(0, min(1, u)), max(0, min(1, 0.44 + (674 - y) / 84))))
    surface(
        "Portrait • painted features",
        pts,
        grid(n, len(contours)),
        [0] * ((len(contours) - 1) * n + 2),
        head,
        uv,
    )


portrait()
loft(
    "Neck",
    [(0, 575, -4, 25, 24), (0, 605, -4, 18, 20), (0, 641, -4, 17, 19), (0, 654, -2, 21, 21)],
    1,
    rib,
    18,
)
for s in (-1, 1):
    orb("Ear", (s * 39, 659, 5), (6, 11, 7), 1, head)
    orb("Ear fold", (s * 40, 659, 9), (3.8, 7.3, 4), 2, head)
    j = ears[int(s > 0)]
    x = 46 * s
    orb("Stud", (x, 652, 20), (3.4, 4.4, 3.4), 14, head, 8)
    pipe("Drop", [(x, 652, 20), (x, 644, 23)], 1.2, 13, j)
    for k in [-1, 1]:
        pipe("Kite frame", [(x, 645, 23), (x + k * 7, 629, 25), (x, 611, 27)], 0.96, 14, j)
    loft(
        "Light shard", [(x, 616, 26, 0.15, 0.1), (x, 629, 25, 4, 3), (x, 640, 24, 0.15, 0.1)], [14, 15], j, 4
    )
layer = 1
# A swept cap follows the part line. Never let the rear hair mass cover the eyes.
cap = []
for t in (0, 0.16, 0.32, 0.5, 0.68, 0.82, 0.94, 0.995):
    for j in range(24):
        a = j * tau / 24
        low = 651 + 50 * max(0, cos(a)) ** 2 - 15 * max(0, -cos(a))
        b = math.asin((low - 686) / 57)
        phi = b + (pi / 2 - b) * t
        cap.append((46 * sin(a) * cos(phi), 686 + 57 * sin(phi), -4 + 49 * cos(a) * cos(phi)))
surface("Crown", cap, grid(24, 8), [3] * 170, head)


def tuft(name, points, w, joint=head, mat=3, axis=X, aspect=0.43):
    def colour(i, j, m):
        if j in (3, 4, 5):
            return 5 if mat == 5 else 16
        if mat == 3 and j == 7 and i <= 6:
            return 4
        return m

    sweep(name, points, w, mat, joint, 11, aspect, axis, 8, colour)


# Wind combs the hair from the right temple across the brow.
for s in (-1, 1):
    for i in range(3):
        tuft(
            "Swept temple",
            [
                (s * (4 + i * 6), 739 - 3 * i, 12 - 7 * i),
                (s * 46, 731, 30 - 12 * i),
                (s * (52 + 3 * i), 695, -16 - 5 * i),
                (s * (14 + 3 * i), 666 - 10 * i, -42),
            ],
            [6, 21, 11, 0],
            head,
            3,
            Y,
        )
    tuft(
        "Ocean lining",
        [(s * 32, 701, 19), (s * 49, 659, 8), (s * 29, 634, 16), (s * 36, 592, 33)],
        [5, 11, 6, 0],
        fringe,
        5,
    )
    tuft(
        "Side lock",
        [(s * 19, 724, 28), (s * 54, 704, 19), (s * 27, 654, 30), (s * 44, 620, 26)],
        [9, 17, 5, 0],
        fringe,
    )
    tuft(
        "Cheek strand",
        [(s * 31, 701, 32), (s * 28, 666, 31), (s * 32, 648, 32), (s * 22, 638, 43)],
        [4, 3.8, 1, 0],
        fringe,
        3,
    )
    tuft(
        "Back locks",
        [(s * 11, 730, -15), (s * 49, 695, -28), (s * 42, 650, -34), (s * 55, 634, -16)],
        [13, 26, 12, 0],
        head,
    )
tuft(
    "Sweep",
    [(-16, 733, 21), (-5, 760, 49), (21, 695, 54), (37, 663, 40)],
    [5, 26, 10, 0],
    fringe,
    3,
    (1, 0.56, 0),
    0.57,
)
tuft(
    "Part",
    [(-19, 732, 28), (1, 734, 60), (-4, 697, 61), (19, 668, 46)],
    [5, 16, 6, 0],
    fringe,
    3,
    (1, 0.37, 0),
)
tuft(
    "Quiff",
    [(-15, 734, 23), (24, 747, 43), (48, 713, 41), (49, 685, 29)],
    [4, 19, 10, 0],
    fringe,
    3,
    (1, 0.7, 0),
)
tuft(
    "Flyaway",
    [(1, 737, 26), (41, 727, 48), (70, 690, 32), (48, 665, 38)],
    [3, 4, 1, 0],
    fringe,
    3,
    (1, 0.6, 0),
)
tuft(
    "Brow",
    [(-13, 734, 23), (-31, 731, 45), (-25, 696, 44), (-41, 678, 27)],
    [5, 17, 6, 0],
    head,
    3,
    (1, -0.3, 0),
)
tuft(
    "Lower fringe",
    [(-17, 727, 35), (-16, 702, 66), (0, 690, 50), (5, 681, 46)],
    [6, 9, 3, 0],
    fringe,
    3,
    (1, 0.6, 0),
)
tuft(
    "Fringe shine",
    [(-18, 725, 41), (-17, 704, 65), (-5, 695, 54), (-1, 687, 52)],
    [1, 3, 1, 0],
    fringe,
    4,
    (1, 0.55, 0),
)
tuft(
    "Side flyaway", [(-19, 737, 28), (-73, 703, 18), (-53, 666, 21), (-80, 637, 34)], [2, 4, 1, 0], fringe, 3
)
tuft("Cowlick", [(-9, 734, 22), (-1, 752, 32), (12, 764, 24), (27, 757, 11)], [4, 3, 1, 0], head, 3, Y)
for i in range(2):
    a = V((-45, 696 + i * 8, 34))
    b = V((-25, 690 + i * 8, 48))
    pipe("Barrette", [a, b], 1.53, 14, head)
    pipe("Wing", [a, (a + b) * 0.5 - Y * 7, b], 0.92, 13, head)
# Hair tie and broad tails with asymmetric pointed tips.
loft(
    "Clasp",
    [(-10, 710, -33, 23, 23), (-15, 717, -38, 26, 26), (-21, 724, -43, 26, 26), (-25, 729, -48, 23, 23)],
    [14, 7, 14],
    head,
    16,
    X,
)
for i, (y, z, x, h) in enumerate(
    [
        (805, -98, -278, 669),
        (754, -61, -312, 519),
        (733, -129, -291, 428),
        (681, -70, -206, 482),
        (777, -115, -218, 573),
        (722, -134, -315, 688),
        (742, -43, -281, 550),
    ]
):
    tuft(
        "Tail lock",
        [(-23, 721, -48), (-88, y, z), (x - 43, h + (133 if i % 2 else -94), z + 26), (x, h, z + 57)],
        [14, 43 if i < 4 else 23, 20, 0],
        tail,
        5 if i in (2, 4) else 3,
        (0.12, 1, 0.05),
        0.66,
    )
for i in range(4):
    tuft(
        "Whip",
        [
            (-27, 723, -48),
            (-126, 842 - i * 32, -75),
            (-320, 670 - i * 45, -39),
            (-334 + i * 34, 617 - i * 59, -12),
        ],
        [4, 9, 3, 0],
        tail,
        3 if i % 2 == 0 else 5,
        Y,
    )
for i in range(3):
    tuft(
        "Ocean wisp",
        [(-27, 723, -48), (-136, 538 - i * 25, -88), (-305, 689 - i * 49, 10), (-328, 508 - i * 72, 40)],
        [3, 12, 8, 0],
        tail,
        5 if i != 1 else 3,
        Y,
    )
for k in range(2):
    sweep(
        "Scarlet tape",
        [
            (-23, 720, -35),
            (-69, 731 - 52 * k, -31),
            (-145, 611 - k * 20, 18),
            (-204 + k * 31, 666 - 85 * k, -33),
        ],
        [6, 10, 10, 0.4],
        7,
        stream,
        13,
        0.13,
        Y,
    )

layer = 2


# Contours of a sleeveless fitted flight suit. Soft darting across the front.
def fit(p, i, a):
    if 4 <= i <= 7 and cos(a) > 0:
        p.z += math.exp(-(((abs(p.x) - 29) / 19) ** 2)) * cos(a) * [5, 12, 8, 2][i - 4]
    return p


def suit(i, j, m):
    if 2 <= i <= 9:
        k = min(j, 31 - j)
        if 4 <= k < 6:
            return 12
        if k >= 12:
            return 11
    return m


loft(
    "Pressure suit",
    [
        (0, 390, -2, 59, 39),
        (0, 420, 0, 66, 43),
        (0, 447, 0, 55, 36),
        (0, 471, 0, 46, 34),
        (0, 501, 0, 52, 36),
        (0, 522, 2, 63, 41),
        (0, 540, 2, 68, 42),
        (0, 557, 0, 68, 36),
        (0, 573, 0, 75, 31),
        (0, 583, -1, 54, 23),
        (0, 588, -2, 24, 21),
        (0, 610, -2, 22, 22),
        (0, 614, -2, 22, 22),
    ],
    [10, 10, 10, 10, 10, 10, 10, 10, 10, 11, 11, 4],
    rib,
    32,
    shade=suit,
    shape=fit,
)
for s in (-1, 1):
    pipe(
        "Turquoise cord",
        [
            (s * 24, 443, 35),
            (s * 18, 471, 32.6),
            (s * 22, 501, 38),
            (s * 26, 522, 53),
            (s * 26, 540, 49),
            (s * 20, 557, 38),
            (s * 16, 573, 31.8),
            (s * 14, 583, 22.9),
            (s * 11, 588, 18.3),
            (s * 11, 610, 18.3),
        ],
        1,
        6,
        rib,
        5,
    )
    panel("Wing insignia", [(0, 551, 41), (s * 19, 565, 34), (s * 5, 561, 37), (0, 563, 36)], 12, rib)
loft(
    "Waist",
    [(0, 420, 0, 68, 45), (0, 424, 0, 69, 46), (0, 445, 0, 59, 40), (0, 448, 0, 58, 39)],
    [11, 17, 11],
    rib,
    26,
)


def badge(name, x, y, z, w, h, m, joint):
    panel(
        name, [(x - w, y - h, z), (x + w, y - h, z), (x + w, y + h, z), (x - w, y + h, z)], m, joint, thick=4
    )


badge("Buckle", 0, 434, 49, 17, 12, 14, rib)
badge("Buckle inset", 0, 434, 50, 13, 9, 9, rib)
badge("Buckle tongue", -7, 434, 51, 9, 6, 17, rib)
for s in (-1, 1):
    badge("Belt loop", s * 34, 434, 42, 5, 14, 11, rib)
    badge("Rivet", s * 34, 434, 43, 2, 2, 14, rib)
    badge("Satchel", s * 72, 399, 13, 18, 24, 11, base)
    badge("Flap", s * 72, 410, 15, 18, 9, 10, base)
    badge("Clasp", s * 72, 402, 17, 6, 5, 13, base)

    def stripe(i, j, m, side=s):
        if m == 10 and (j if side == 1 else 19 - j) in (2, 3) and i in (4, 7, 8):
            return 12
        return m

    loft(
        "Leg",
        [
            (s * 62, 42, 0, 15, 15),
            (s * 60, 105, -4, 17, 20),
            (s * 56, 152, -9, 24, 25),
            (s * 53, 197, 1, 23, 23),
            (s * 52, 219, 6, 24, 26),
            (s * 50, 242, 5, 25, 26),
            (s * 46, 283, 3, 29, 30),
            (s * 42, 301, 0, 33, 35),
            (s * 36, 356, -2, 38, 41),
            (s * 34, 396, -3, 38, 43),
            (s * 31, 422, -3, 32, 34),
        ],
        10,
        base,
        20,
        shade=stripe,
    )
    pipe(
        "Seam",
        [
            (s * x, y, z)
            for x, y, z in [
                (21, 402, 39),
                (19, 356, 36),
                (25, 301, 31),
                (34, 246, 28),
                (39, 213, 27),
                (44, 151, 15),
                (53, 76, 15),
            ]
        ],
        0.95,
        5,
        base,
        5,
    )
    loft(
        "High top",
        [
            (s * 70, 0, 17, 30, 51),
            (s * 70, 6, 17, 31, 53),
            (s * 69, 12, 17, 30, 52),
            (s * 69, 23, 17, 29, 51),
            (s * 68, 31, 14, 28, 44),
            (s * 65, 46, 3, 25, 29),
            (s * 62, 61, 0, 24, 22),
            (s * 62, 68, 0, 30, 27),
            (s * 62, 78, 0, 29, 27),
            (s * 62, 81, 0, 19, 21),
        ],
        [16, 19, 12, 7, 11, 10, 13, 12, 11],
        base,
        14,
    )
    for i in range(4):
        pipe(
            "Lace",
            [(s * 65 - 13, 33 + i * 6, 49 - i * 6), (s * 65 + 13, 33 + i * 6, 49 - i * 6)],
            2,
            12,
            base,
        )
    panel("Tab", [(s * 62 - 11, 78, 28), (s * 62 + 11, 78, 28), (s * 62, 57, 32)], 13, base)
panel("Belt tail", [(-38, 437, 52), (-53, 433, 51), (-82, 334, 57), (-58, 327, 60)], 17, base)
layer = 3
# Jacket body wraps the back, flat cut pieces leave the front open.
loft(
    "Jacket back",
    [
        (0, 480, -29, 67, 16),
        (0, 485, -32, 70, 19),
        (0, 531, -28, 76, 23),
        (0, 577, -20, 86, 25),
        (0, 588, -18, 54, 24),
    ],
    [11, 8, 7, 7],
    rib,
    18,
)
for s in (-1, 1):
    points = [
        (s * x, y, z)
        for x, y, z in [
            (38, 581, 27),
            (72, 583, 20),
            (91, 527, 19),
            (78, 480, 26),
            (57, 472, 45),
            (55, 523, 46),
        ]
    ]
    panel("Bomber • front", points, 7, rib, thick=38)
    pipe("Zipper", [points[4], points[5], points[0]], 2, 13, rib)
    for i in range(10):
        pipe("Tooth", [(s * 56, 479 + 4 * i, 48), (s * 61, 480 + 4 * i, 47)], 0.95, 14, rib, 4)
    panel("Storm flap", [(s * 37, 583, 32), (s * 83, 574, 33), (s * 54, 541, 47)], 9, rib, thick=4)
    pipe("Piping", [(s * 37, 583, 32.7), (s * 77, 575, 34), (s * 54, 541, 48)], 1.2, 13, rib)
    orb("Snap", (s * 71, 570, 37), (3, 3, 2), 14, rib, 7)
    panel(
        "Standing collar",
        [(s * 22, 588, 21), (s * 46, 632, -34), (s * 97, 615, -5), (s * 56, 567, 39)],
        7,
        rib,
        thick=8,
    )
    panel(
        "Collar facing", [(s * 27, 589, 21), (s * 45, 629, -30), (s * 86, 614, -3), (s * 51, 574, 37)], 9, rib
    )
    pipe("Collar trim", [(s * 44, 631, -34), (s * 97, 615, -4), (s * 56, 567, 40)], 2.3, 13, rib)
    pipe("Insignia", [(s * 64, 596, 20), (s * 55, 609, 9), (s * 75, 608, 8), (s * 64, 596, 20)], 1.6, 14, rib)
    owner = arm if s > 0 else rib

    # Bell sleeves with rumpled compression folds.
    def fold(p, i, a):
        p.y += sin(a * 3 + 0.6) * [0, 0, 2, 2, 3, 7, 6, 6, 4, 0, 0, 0, 0][i]
        return p

    def facing(i, j, m):
        if 4 <= i <= 8 and j in [1, 14]:
            return 11
        if 4 <= i <= 8 and j in [2, 13]:
            return 12
        if 4 <= i <= 8 and j in [4, 10]:
            return 8
        return m

    sleeve = loft(
        "Airfoil sleeve",
        [
            (s * x, y, z, w, d)
            for x, y, z, w, d in [
                (126, 449, 4, 23, 25),
                (125, 451, 4, 51, 48),
                (125, 459, 5, 51, 48),
                (124, 468, 6, 50, 48),
                (122, 481, 6, 54, 52),
                (109, 499, 6, 55, 48),
                (114, 511, 4, 47, 45),
                (102, 516, 4, 52, 45),
                (99, 538, 3, 49, 44),
                (94, 552, 2, 46, 43),
                (88, 573, 0, 43, 38),
                (80, 587, 0, 27, 26),
                (76, 591, 0, 9, 10),
            ]
        ],
        [11, 11, 13, 8, 7, 8, 7, 7, 12, 7, 7, 7],
        owner,
        16,
        shade=facing,
        shape=fold,
    )
    # Project the patches onto this sleeve's folds before parenting.
    center = joints[owner][1]
    bvh = BVHTree.FromPolygons(
        [C.transposed() @ v.co / scale + center for v in sleeve.vertices],
        [list(f.vertices) for f in sleeve.polygons],
    )

    def patch(x, y, bvh=bvh, s=s):
        hit, _, _, _ = bvh.ray_cast(V((s * x, y, 100)), -Z)
        return hit + Z * 1.35

    pipe(
        "Shoulder flash",
        [patch(x, y) for x, y in [(66, 586), (79, 583), (90, 579), (100, 573)]],
        2.35,
        17,
        owner,
        5,
    )
    pipe(
        "Sleeve seam",
        [
            patch(x, y)
            for x, y in [(71, 582), (86, 569), (92, 560), (97, 539), (111, 517), (112, 508), (124, 483)]
        ],
        1.3,
        9,
        owner,
    )
    for i in range(3):
        x = 95 + i * 8
        panel(
            "Racing bars",
            [patch(x, 570), patch(x + 5.8, 570), patch(x + 12, 558), patch(x + 6.2, 558)],
            12,
            owner,
            thick=1.6,
        )
    badge("Sleeve tab", s * 149, 461, 48, 5, 12, 9, owner)
    pipe(
        "Pull",
        [(s * 149, 452, 49), (s * 144, 428, 49), (s * 154, 428, 49), (s * 149, 452, 49)],
        1.6,
        14,
        owner,
        5,
    )
    orb("Shoulder snap", (s * 147, 465, 51), (2, 2, 2), 14, owner, 6)
    badge("Zip pull", s * 57, 496, 50, 4, 9, 13, rib)

layer = 4
loft(
    "Left forearm",
    [(-129, 480, 7, 21, 21), (-125, 451, 29, 20, 19), (-103, 438, 53, 16, 15), (-85, 430, 67, 12, 13)],
    1,
    rib,
    12,
    Y,
)
loft(
    "Glove",
    [
        (-101, 438, 53, 17, 17),
        (-92, 433, 61, 17, 16),
        (-86, 431, 67, 16, 16),
        (-73, 429, 68, 17, 12),
        (-53, 424, 63, 14, 9),
    ],
    [11, 13, 11, 10],
    rib,
    12,
    Y,
)
for i in range(4):
    sweep(
        "Glove finger",
        [(-61, 433 - i * 6, 67), (-39, 433 - i * 6, 70), (-38, 425 - i * 6, 66), (-32, 420 - i * 6, 57)],
        [4.3, 4, 3.8, 2],
        11,
        rib,
        6,
        0.86,
        Y,
        6,
    )
pipe("Thumb", [(-74, 440, 64), (-64, 449, 60), (-54, 448, 53)], 5, 11, rib)
loft(
    "Forearm",
    [(125, 461, 9, 21, 22), (139, 480, 33, 21, 20), (159, 510, 57, 15, 16), (178, 544, 73, 11, 12)],
    1,
    wrist,
    14,
    Z,
)
loft(
    "Cuff",
    [(168, 522, 62, 15, 16), (169, 526, 65, 16, 17), (176, 539, 71, 15, 16), (180, 545, 74, 14, 14)],
    [13, 11, 14],
    wrist,
    12,
    Z,
)
loft(
    "Open glove",
    [(174, 538, 71, 10, 12), (182, 546, 74, 12, 13), (195, 550, 76, 9, 19), (208, 553, 80, 7, 16)],
    10,
    palm,
    12,
    Y,
)
for i in range(4):
    length = [31, 36, 32, 24][i]
    z = 66 + i * 8
    lift = [18, 13, 7, 4][i]
    loft(
        "Finger",
        [
            (201, 551 + i, z, 4.7, 4.4),
            (216, 554 + i, z + 1, 4, 4),
            (227 - i * 2, 555 + lift * 0.62, z + 2, 3.7, 3.6),
            (209 + length, 554 + lift, z + 3, 3.4, 3),
            (211 + length, 555 + lift, z + 3, 1.3, 2),
        ],
        [10, 11, 10, 11],
        palm,
        8,
        Y,
    )
    pipe("Gold trim", [(217, 555 + i, z + 1), (220, 556 + i, z + 2)], 4.15, 13, palm, 8)
sweep(
    "Thumb",
    [(185, 549, 68), (195, 559, 59), (189, 568, 57), (205, 576, 54)],
    [7, 6, 5, 2],
    10,
    palm,
    8,
    0.93,
    Z,
)
panel("Gauntlet inlay", [(184, 546, 93), (196, 548, 97), (191, 552, 97)], 14, palm)
layer = 5


def fold(name, pts, mat, j):
    p = [V(v) + joints[bird][1] for v in pts]
    panel(name, p, mat, j, (p[1] - p[0]).cross(p[2] - p[0]).normalized(), 0.3)


for i, s in enumerate((-1, 1)):
    fold("Breast", [(-15, -3, 0), (0, 10, 0), (13, 0, 0), (0, -6, 5 * s)], 21 if i else 13, bird)
    fold("Keel", [(-15, -3, 0), (0, -6, 5 * s), (13, 0, 0)], 17, bird)
    fold("Wing leading edge", [(-7, 1, 0), (8, 1, 0), (18, 26, 27 * s)], 15, wings[i])
    fold("Wing underside", [(8, 1, 0), (17, 3, 10 * s), (18, 26, 27 * s)], 21, wings[i])
    fold("Tail", [(5, 3, s * 3), (11, -1, 0), (35, 15, 0)], 14, bird)
fold("Neck", [(-7, -3, 0), (-19, 22, 0), (-14, 21, 0), (0, 3, 0)], 14, bird)
fold("Beak", [(-19, 22, 0), (-14, 21, 0), (-25, 13, 0)], 15, bird)

# Six seconds at 27 fps. Author one cel every three frames and let the
# runtime compare those 54 drawings with their interpolated poses.
frames = 54
for i in range(frames + 1):
    a = tau * i / frames
    beat = (1 - cos(a)) / 2
    release = sin(pi * max(0, min(1, (i - 14) / 32))) ** 2
    for j, (ob, v, parent) in enumerate(joints):
        pitch = yaw = roll = 0
        delta = V()
        if j == rib:
            yaw = 0.13 + 0.22 * sin(a - 0.55)
            roll = -0.041 + 0.061 * cos(a) - 0.055 * release
            pitch = 0.028 * sin(a * 2)
            delta.y = 2 * sin(a * 2)
        elif j == head:
            yaw = 0.11 + 0.146 * sin(a - 1.6) - 0.69 * release
            roll = 0.06 * sin(2 * a + 0.5) - 0.08
            pitch = 0.04 + 0.1 * sin(a) - 0.21 * release
        elif j == fringe:
            roll = 0.042 * sin(a * 3 - 0.8)
            pitch = 0.035 * cos(a * 3)
        elif j == tail:
            yaw = 0.045 + 0.115 * cos(a * 2 - 0.5)
            roll = 0.05 - 0.12 * sin(a * 2 - 0.65) + 0.07 * cos(a * 3) - 0.03 * release
            pitch = 0.09 * cos(a)
        elif j == stream:
            roll = 0.18 * sin(a * 3 + 0.4) + 0.09
            yaw = -0.19 * cos(a * 2)
        elif j in ears:
            pitch = 0.12 * sin(a * 3 + j)
            roll = 0.15 * sin(a * 3 - 0.45) + 0.05 * cos(a * 4 + j)
        elif j == arm:
            roll = -0.05 + 0.19 * release + 0.04 * sin(a)
        elif j == wrist:
            roll = 0.18 * cos(a - 1.4) + 0.23 * release
            yaw = -0.15 * sin(a - 0.5)
        elif j == palm:
            roll = -0.1 + 0.11 * sin(a - 0.4) - 0.13 * release
        elif j == bird:
            # Follow the palm until lift-off. Then fly above her brow in world space.
            bpy.context.view_layer.update()
            hand = joints[palm][0].matrix_world
            at = C.transposed() @ (hand @ (C @ V((28, 62 + 7 * sin(3 * a), 7)) * scale)) / scale
            lift = sin(pi * max(0, min(1, (i - 16) / 29)))
            target = V((185 - 346 * release, 792 + 24 * cos(4 * a), 140 - 43 * sin(2 * a)))
            at.x = at.x * (1 - lift) + target.x * lift
            at.y += (target.y - at.y) * min(1, lift * 1.52)
            at.z += (target.z - at.z) * lift
            delta = at - v
            roll = 0.13 * sin(a * 3)
            yaw = -0.59 + 0.42 * sin(a) - pi * 0.63 * release
        elif j in wings:
            pitch = (1 if j == wings[0] else -1) * (0.64 * sin(6 * a) + 0.19)
        ob.location = C @ (v - (joints[parent][1] if parent is not None else V()) + delta) * scale
        rot = Matrix.Rotation(yaw, 3, Y) @ Matrix.Rotation(pitch, 3, X) @ Matrix.Rotation(roll, 3, Z)
        ob.rotation_quaternion = (C @ rot @ C.transposed()).to_quaternion()
        for prop in ("location", "rotation_quaternion"):
            ob.keyframe_insert(data_path=prop, frame=i * 3 + 1)

scene.frame_set(1)
scene.world = bpy.data.worlds.new("Softbox")
scene.world.color = (0.55, 0.55, 0.55)
studio = group("07 • Studio")


def aim(ob, at):
    ob.rotation_euler = (C @ V(at) * scale - ob.location).to_track_quat("-Z", "Y").to_euler()


for p, w in [((-320, 1240, 650), 110), ((500, 890, -300), 160)]:
    lamp = bpy.data.lights.new("Softbox", "AREA")
    lamp.energy = w
    lamp.size = 2.3
    o = bpy.data.objects.new("Softbox", lamp)
    studio.objects.link(o)
    o.location = C @ V(p) * scale
    aim(o, (0, 530, 0))
cam = bpy.data.objects.new("Portrait", bpy.data.cameras.new("Portrait"))
studio.objects.link(cam)
scene.camera = cam
cam.data.type = "ORTHO"


def camera(angle, y, w, elev=0):
    cam.location = (
        C @ V((1250 * sin(angle) * cos(elev), y + 1250 * sin(elev), 1250 * cos(angle) * cos(elev))) * scale
    )
    aim(cam, (0, y, 0))
    cam.data.ortho_scale = w * scale


camera(-0.29, 598, 876)
# Open on a framed, textured preview without lights and control axes in the way.
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        viewport = area.spaces.active
        viewport.overlay.show_overlays = False
        viewport.shading.color_type = "TEXTURE"
        viewport.region_3d.view_perspective = "CAMERA"
        viewport.region_3d.view_camera_zoom = 12
scene.render.resolution_percentage = 100
scene.render.resolution_x = 960
scene.render.resolution_y = 600
scene.render.engine = "CYCLES"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "Standard"
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(root / "art-source/yura/Yura.blend"), compress=True)
if os.getenv("CHECK_YURA"):
    folder = Path(os.environ["CHECK_YURA"])
    folder.mkdir(exist_ok=True, parents=True)
    scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 420
    scene.render.resolution_y = 510
    clay = bpy.data.materials.new("Clay")
    for mode in ("colour", "clay"):
        scene.view_layers[0].material_override = clay if mode == "clay" else None
        for i in range(10):
            camera(i * pi / 4, 381, 866 if i < 8 else 798, 0 if i < 8 else (1 if i == 8 else -1) * 1.48)
            scene.render.filepath = str(folder / f"{mode}{i}.png")
            bpy.ops.render.render(write_still=True)
        camera(-0.34, 666, 246)
        scene.render.filepath = str(folder / f"{mode}detail.png")
        bpy.ops.render.render(write_still=True)

# Export evaluated Blender triangles and sampled joint transforms together.
# Two position bands, three normal fields and a joint/material/UV band.
W = 1024


def unit(u):
    return min(255, max(0, round(255 * u)))


def pack(v):
    return bytes(unit(x * 0.5 + 0.5) for x in v)


def split(v):
    q = [min(65535, max(0, round(65535 * (0.5 + 0.25 * x)))) for x in v]
    return bytes(x >> 8 for x in q), bytes(x & 255 for x in q)


scene.frame_set(1)
records = []
for ob, j in parts:
    me = ob.data
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        mat = mats.index(me.materials[tri.material_index])
        if tri.area < 1e-12:
            continue
        for loop_index in tri.loops:
            vert = me.vertices[me.loops[loop_index].vertex_index]
            pos = C.transposed() @ vert.co / scale
            bind = pos + joints[j][1]
            raw = C.transposed() @ tri.normal
            hull = C.transposed() @ vert.normal
            clean = hull.copy()
            if mat == 0:
                # Broad cheek planes, independent of the tiny modeled nose.
                clean = V((bind.x * 0.017, (bind.y - 673) * 0.008, 1)).normalized()
            elif j in (head, fringe) and mat in (3, 4, 5, 16):
                cap = (bind - V((0, 681, 0))).normalized()
                clean = (cap * 0.79 + hull * 0.21).normalized()
            elif j == tail:
                clean = (hull * 0.55 + V((0, 0.3, 0.5))).normalized()
            elif j in (bird, *wings):
                clean = raw
            u, v = 0, 0
            if mat == 0:
                u, v = me.uv_layers.active.data[loop_index].uv
                v = 1 - v
            records.append(
                (
                    *split(pos / 400),
                    pack(raw),
                    pack(clean),
                    pack(hull),
                    bytes((mat, unit(u), unit(v))),
                    bytes((j, 0, 0)),
                )
            )
rows = math.ceil(len(records) / W)
height = rows * 7 + frames + 1
buf = bytearray(W * height * 3)


def put(x, y, b):
    offset = (y * W + x) * 3
    buf[offset : offset + 3] = b


for i, rec in enumerate(records):
    for k, data in enumerate(rec):
        put(i % W, i // W + rows * k, data)
for i in range(frames):
    scene.frame_set(i * 3 + 1)
    for j, (ob, _, _) in enumerate(joints):
        world = ob.matrix_world
        rotation = C.transposed() @ world.to_3x3() @ C
        offset = (C.transposed() @ world.translation / scale - V((0, 400, 0))) / 400
        for k, col in enumerate([*rotation.col, offset]):
            hi, lo = split(col)
            put(j * 8 + k, 7 * rows + i, hi)
            put(j * 8 + k + 4, 7 * rows + i, lo)
for i, c in enumerate(colors):
    put(i, height - 1, bytes.fromhex(c))


def chunk(tag, b):
    return struct.pack(">I", len(b)) + tag + b + struct.pack(">I", zlib.crc32(tag + b))


def write_atlas(dest):
    raw = b"".join(b"\0" + buf[y * W * 3 : (y + 1) * W * 3] for y in range(height))
    data = chunk(b"IHDR", struct.pack(">IIBBBBB", W, height, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    dest.write_bytes(b"\x89PNG\r\n\x1a\n" + data)


write_atlas(root / "src/engine/art/meshes/yura.png")
print(
    "Yura",
    len(records) // 3,
    "triangles",
    len(parts),
    "parts",
    len(colors),
    "materials",
    len(joints),
    "joints",
    height,
    "rows",
)
source = root / "src/demos/anime_3d.goose"
s = source.read_text()
for key, value in [("MESH_H", height), ("NUM_VERTS", len(records))]:
    s = re.sub(rf"let {key} = \d+;", f"let {key} = {value};", s)
source.write_text(s)
