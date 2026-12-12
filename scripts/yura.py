"""Build Yura in an isolated Blender session. Run from the repository root.
blender -b --factory-startup -t 6 --python-exit-code 1 -P scripts/yura.py
"""

import math
import os
import sys
from itertools import pairwise
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

root = Path.cwd()
if not bpy.app.background or bpy.data.filepath:
    raise RuntimeError("Run with --background --factory-startup in a fresh session")
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.path.insert(0, str(root / "scripts"))
sys.dont_write_bytecode = True
import numpy as np
import yura_mesh
import yura_studio

scene = bpy.context.scene
scene.name = "Yura • Sundown dispatch"
scene.render.fps = 27
scene.frame_start = 1
scene.frame_end = 216
# Model with Y up, Z forward. The Blender scene uses metres and Z up.
# One model unit is one pixel on the standing study, about 1.84 mm.
# Both studies share an eye line. The sole offset puts the figure on Z = 0.
scale = 0.00184
floor_offset = 232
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
# These stable IDs are also used by the lighting branches in anime_3d.goose.
paints = {
    0: ("Porcelain", "f4bea3"),
    1: ("Apricot", "edb89e"),
    2: ("Rose", "de796c"),
    3: ("Indigo", "27213e"),
    4: ("Violet", "55487c"),
    5: ("Peacock", "13889d"),
    6: ("Jade", "61fff7"),
    7: ("Signal", "f42c39"),
    8: ("Scarlet", "ad142e"),
    9: ("Oxblood", "650f29"),
    10: ("Graphite", "37354e"),
    11: ("Carbon", "1b172d"),
    12: ("Ivory", "fff1e3"),
    13: ("Brass", "f69d33"),
    14: ("Gold", "ffdb64"),
    15: ("Sunlight", "fffac6"),
    16: ("Ink", "110c20"),
    17: ("Amber", "ff731e"),
    19: ("Sole", "514861"),
    20: ("Scarlet satin", "974151"),
    21: ("Feather", "ffc634"),
    23: ("Eye", "ffccbb"),
    24: ("Lips", "ffccbb"),
    25: ("Brows", "ffccbb"),
    26: ("Arrows", "ffccbb"),
    27: ("Ear", "ffccbb"),
    28: ("Amber • cornea", "fff7dd"),
    29: ("Lashes", "210e1d"),
    30: ("Sky", "38b7c8"),
    32: ("Lapel", "ed2439"),
    33: ("Lining", "671120"),
    34: ("Silk twill", "df2436"),
    35: ("Zip", "f0c98e"),
    36: ("Webbing", "171222"),
    37: ("Leather", "211d32"),
    38: ("Beacon", "fffce5"),
    39: ("Suit • graphite", "393249"),
    40: ("Suit • tights", "342b41"),
    41: ("Stretch • violet", "635674"),
    42: ("Panel • twill", "e23748"),
    43: ("Side seam • pearl", "ebd6e0"),
    45: ("Stitch • ash", "8f80a0"),
    46: ("Stitch • carbon", "151122"),
    47: ("Stitch • blue", "4ed1dc"),
    48: ("Stitch • white", "fff0e9"),
    49: ("Binding • plum", "463a59"),
    50: ("Wine liner", "31151e"),
    51: ("Ivory teeth", "fff4e8"),
    52: ("Mouth • interior", "4f1427"),
    53: ("Mouth • tongue", "bb4354"),
}
mats = {}
sheet = bpy.data.images.load(str(root / "public/art/blender/yura-paint.webp"))
if tuple(sheet.size) != (1536, 1024):
    raise ValueError("The character sheet UVs require the 1536 × 1024 artwork")
sheet.pack()
for i, (name, c) in paints.items():
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    col = tuple((u / 255) ** 2.2 for u in bytes.fromhex(c)) + (1,)
    m.diffuse_color = col
    bs.inputs["Base Color"].default_value = col
    bs.inputs["Roughness"].default_value = 0.73
    if 23 <= i <= 27 or i in (3, 5, 20, 30) or 32 <= i <= 35 or i in (40, 42):
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = sheet
        tex.location = (-530, 150)
        m.node_tree.links.new(tex.outputs["Color"], bs.inputs["Base Color"])
    mats[i] = m

paint_id = {m: i for i, m in mats.items()}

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


# The right-hand study is the bind pose for the clothes, arms and legs.
# Measure the visible landmarks there and construct the depth separately.
def mark(x, row, depth):
    return V((x - 294, 761 - row, depth))


def rotation(yaw=0, pitch=0, roll=0):
    return Matrix.Rotation(yaw, 3, Y) @ Matrix.Rotation(pitch, 3, X) @ Matrix.Rotation(roll, 3, Z)


def between(x, a, b):
    return min(b, max(a, x))


def ease(t):
    t = between(t, 0, 1)
    return t * t * (3 - 2 * t)


hero = rotation(0.758, -0.397, -0.322)
origin = V((0, 674, 0))


def from_sheet(x, y, depth):
    return origin + hero.transposed() @ V(((x - 548) / 5, (329 - y) / 5, depth))


tie_socket = from_sheet(376, 52, -27)
base = pivot("Pelvis", mark(331, 365, 0))
rib = pivot("Spine", mark(332, 330, 0), base)
neck_pivot = mark(292.5, 102, -30.5)
# The head was built in its own coordinates from the enlarged portrait.
head = pivot("Head", (0, 653, -4), rib)
fringe = pivot("Side locks", (0, 712, 15), head)
tail = pivot("Ponytail", tie_socket, head)
stream = pivot("Silk streamers", tie_socket, head)
ears = [pivot("Pendant", (s * 31.7, 656, 9.5), head) for s in (-1, 1)]
arm = pivot("Sleeve", mark(373, 181, -63), rib)
wrist = pivot("Forearm", mark(439, 287, -67), arm)
palm = pivot("Palm", mark(500, 169, -16), wrist)
bird = pivot("Sunbird", (206, 604, 80))
wings = [pivot("Fold", (206, 605, 80), bird) for _ in range(2)]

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
        for loop in me.loops:
            a, b = uv[loop.vertex_index]
            uvs.data[loop.index].uv = (a, 1 - b)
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


# The left portrait on the model sheet is our colour source and our pose guide.
# The fitted view looks up at the jaw. Units for landmarks are artwork pixels
# and signed depth in model units. All surfaces are built in head space.
def bake_uv(x, y):
    return (x / 1536, y / 1024)


def tree(me, j):
    return BVHTree.FromPolygons(
        [C.transposed() @ v.co / scale + joints[j][1] for v in me.vertices],
        [list(p.vertices) for p in me.polygons],
    )


# A conforming makeup pass. Cast an artist-defined UV patch onto the sculpted
# volume. Only its ink is borrowed from the sheet. No background, hair or
# silhouette is printed on the face. The two eyes share the near-eye island.
def makeup(name, skin, rows, material, mirror=False, cols=8):
    verts, faces, coords = [], [], []
    for i, (left, right, y) in enumerate(rows):
        for j in range(cols + 1):
            t = j / cols
            x = left + (right - left) * t
            hit = complexion(skin, x, y)
            if mirror:
                hit.x = -hit.x
            verts.append(hit)
            coords.append(bake_uv(x, y))
            if i and j:
                k = i * (cols + 1) + j
                q = (k - cols - 2, k - 1, k, k - cols - 1)
                faces.append(tuple(reversed(q)) if mirror else q)
    surface(name, verts, faces, [material] * len(faces), head, coords)


def complexion(skin, x, y):
    # Project the sheet along the camera that painted it. The same
    # mapping fits the canthi, eyebrows and cheek marks to the skull.
    projection = Matrix.Diagonal((0.851, 1, 1))
    start = origin + projection @ (from_sheet(x, y, 120) - origin)
    hit, normal, _, _ = skin.ray_cast(start, projection @ -hero.row[2])
    if hit is None:
        raise ValueError(f"Outside the portrait at {x},{y}")
    return hit + normal * 0.18


def eyelids(skin, mirror):
    # Columns run from the outer flick of liner to the tear duct. Each
    # follows the upper fold, over the cornea and back over the lower lid.
    bounds = [
        (511.5, 202, 207),
        (519, 197, 222),
        (528, 194, 232),
        (537, 191, 237),
        (547, 191, 242),
        (556.7, 191, 245),
        (560, 191, 246),
        (564, 191, 248),
        (570, 191, 248),
        (577, 192, 249),
        (584, 193, 250),
        (591, 194, 250.5),
        (598, 195, 251),
        (605, 197, 252),
        (612, 198, 254),
        (619, 200, 255),
        (626, 203, 256),
        (632, 206, 257),
        (638, 209, 258),
        (643, 212, 259),
        (646.7, 214, 259),
        (653, 218, 259),
        (659, 224, 259),
        (663, 246, 258),
    ]
    open_eye, shut_eye, faces, paint, uv = [], [], [], [], []

    def add(a, b, x, y):
        open_eye.append(a)
        shut_eye.append(b)
        uv.append(bake_uv(x, y))

    def quad(face, mat):
        faces.append(tuple(reversed(face)) if mirror else face)
        paint.append(mat)

    for i, (x, brow, cheek) in enumerate(bounds):
        dx = x - 591.5
        upper = 231.7 - 8.41 + 0.129 * dx + 0.00657 * dx * dx
        lower = 231.7 + 5.96 + 0.185 * dx - 0.00445 * min(dx, 0) ** 2 + 0.00079 * dx * dx
        if x < 557:
            upper = 204 + 0.47 * (x - 511.5)
            lower = upper + 1
        if x > 646:
            upper = 250 + 0.37 * (x - 646.7)
            lower = upper + 1
        lower = max(lower, upper + 0.38)
        # The globe is roundest below the iris. The outer corners
        # taper to the skin. A strip rolls in behind the raised lashes.
        arc = max(0, 1 - ((x - 599) / 47) ** 2)
        rim = ease((x - 512) / 34) * ease((665 - x) / 28)
        close = 0.15 * upper + 0.85 * lower + 6.0 * arc - 2.4 * rim
        top = upper - brow
        base = cheek - lower
        rails = [
            (brow, brow, 0.0),
            (upper - top * 0.69, upper - top * 0.60, 0.14 * rim),
            (upper - top * 0.43, upper - top * 0.36, 0.34 * arc),
            (upper - top * 0.26, close - top * 0.26, 1.45 * arc + 0.14 * rim),
            (upper - top * 0.12, close - top * 0.12, 1.74 * arc + 0.59 * rim),
            (upper - 0.28, close - 0.28, 1.24 * arc + 0.89 * rim),
            (upper, close, 1.26 * arc),
        ]
        for k in range(1, 5):
            f = k / 4
            rails.append((upper + f * (lower - upper), close, arc * (1.26 + 1.12 * f * (1 - f))))
        rails.extend(
            [
                (lower + 0.42, close + 0.42, 1.27 * arc + 0.32 * rim),
                (lower + 0.28 * base, close + 0.28 * base, 1.01 * arc + 0.2 * rim),
                (lower + 0.64 * base, close + 0.61 * base, 0.39 * arc),
                (cheek, cheek, 0.0),
            ]
        )
        for j, (y, blink_y, height) in enumerate(rails):
            a = complexion(skin, x, y)
            b = complexion(skin, x, blink_y)
            # Let the outer skin feather into the socket. The wet edge
            # stays on the globe as the two lids meet.
            edge = 0.41 if j in (0, 14) else 0.0
            a.z += height - edge
            b.z += (height if j < 5 or j > 11 else 1.47 * arc + (0.53 * rim if j == 5 else 0)) - edge
            a.y += arc * (0.32 * ease(j / 4) - 0.57 * ease((j - 6) / 4)) * ease((14 - j) / 3)
            add(a, b, x, y)
            if i and j:
                end = len(uv) - 1
                mat = 23
                if 556.7 < x <= 646.7:
                    if 7 <= j <= 10:
                        mat = 28
                    elif j in (6, 11):
                        mat = 29
                quad((end - 16, end - 15, end, end - 1), mat)

    # Model the long swept lashes from the sheet in section.
    # Their roots ride the upper lid right through the closed pose.
    for i, width, reach, sweep, lift in [
        (4, 1.04, 3.65, 3.72, 1.58),
        (6, 0.67, 3.28, 2.9, 1.89),
        (9, 0.51, 2.83, 1.81, 1.51),
        (12, 0.32, 1.93, 0.93, 1.03),
    ]:
        root = i * 15 + 5
        start = len(uv)
        for t in (0, 0.48, 1):
            centre = V((-sweep * t, lift * (0.38 * t + 0.62 * t * t), t * reach - 0.26))
            for u, h in ((-1, 0), (0, 0.45), (1, 0), (0, -0.29)):
                offset = centre + width * (1.01 - t) * V((u, h, 0))
                # Follow the tilt of the lid as it sweeps down.
                folded = offset + t * V((-0.32 * sweep, -lift - 0.38, -0.21 * reach))
                add(open_eye[root] + offset, shut_eye[root] + folded, 540, 212)
            if t:
                for k in range(4):
                    prev = start + k
                    nxt = start + (k + 1) % 4
                    quad((prev, prev + 4, nxt + 4, nxt), 29)
                start += 4

    if mirror:
        for point in open_eye + shut_eye:
            point.x = -point.x
    mesh = surface("Eyes • cinnabar liner", open_eye, faces, paint, head, uv)
    fold = mesh.attributes.new("Lid edge", "FLOAT", "POINT")
    for k in range(15 * len(bounds)):
        row = k % 15
        fold.data[k].value = max(5 - row, row - 11, 0) / 5
    ob = parts[-1][0]
    ob.shape_key_add(name="Rest")
    key = ob.shape_key_add(name="Blink", from_mix=False)
    for vertex, point in zip(key.data, shut_eye):
        vertex.co = C @ (point - joints[head][1]) * scale
    blinks[ob] = key


blinks = {}


# Opening, rounding, left corner lift and lip seal for the dialogue.
# Let the P close fully before landing on the open vowel.
speech = [
    (0, 0.05, 0.05, 0, 0.25),
    (3, 0.04, 0, 0, 0.66),
    (4, 0.17, 0.35, 0, 0),
    (5, 0.54, 0.88, 0, 0),
    (6, 0.61, 0.90, 0, 0),
    (7, 0.34, 0.43, 0.09, 0),  # You're
    (8, 0.04, 0, 0.08, 0.08),
    (9, 0.42, 0, 0.08, 0),
    (10, 0.62, 0, 0.08, 0),  # such
    (11, 0, 0, 0, 0),
    (12, 0.35, 0.27, 0, 0),
    (13, 0.55, 0.16, 0, 0),  # a
    (14, 0, 0.22, 0.07, 1),
    (15, 0, 0.19, 0.12, 1),  # P
    (16, 0.96, 0.08, 0.29, 0),
    (17, 0.76, 0, 0.38, 0),
    (18, 0.19, 0, 0.63, 0),
    (19, 0.01, 0, 0.94, 0.22),
    (20, 0, 0, 1, 0.6),
    (22, 0, 0, 0.84, 0.64),
    (24, 0, 0, 0.32, 0.55),
    (29, 0, 0, 0, 0),
    (50, 0, 0, 0, 0),
    (56, 0, 0, 0.78, 0.62),
    (64, 0, 0, 0.55, 0.39),
    (72, 0.05, 0.05, 0, 0.25),
]


def mouth(skin, border):
    # The upper and lower lip have separate UV rails. Trace their
    # inside edges, then set the teeth, recess and tongue between them.
    # Use the long side of the upper lip to paint a centred bow. The
    # bottom lip keeps its asymmetric glint as it follows the jaw.
    upper_uv = [
        (624, 362),
        (629, 362),
        (636, 362.5),
        (643, 362),
        (650, 361.5),
        (657, 361),
        (664, 359),
        (671, 358),
        (676, 357),
        (670, 358),
    ]
    lower_uv = [
        (625, 362),
        (629, 363),
        (634, 363),
        (640, 364),
        (646, 363),
        (652, 362),
        (658, 362),
        (664, 363),
        (670, 364),
        (675, 366),
        (680, 367),
        (685, 369),
        (690, 371),
        (695, 373),
        (699, 376),
        (702, 379),
        (704, 382),
        (707, 384),
        (710, 386),
    ]
    uv, faces, paint = [], [], []

    # The outer loop is the cut edge of the face. Keep those vertices
    # identical in every key so even a wide vowel seals against the skin.
    top, bottom_loop = border[0], border[-1]
    sides = [row[k] for k in (0, -1) for row in border[1:-1]]

    def profile(opening, rounding, lift, seal):
        points = []
        for i in range(len(lower_uv)):
            t = (i - 9) / 9
            edge_weight = 1 - abs(t) ** 1.56
            corner = max(0, -t) ** 1.9 + 0.43 * max(0, t) ** 2
            x = t * 10.1 * (1 - 0.39 * rounding + 0.075 * lift)
            spread = edge_weight**0.79 * opening
            tooth = min(1.0, max(0.0, (0.63 - abs(t)) * 6))
            rise = 3.65 * lift * corner + 0.32 * lift
            bow = 0.61 * math.exp(-(((abs(t) - 0.22) / 0.28) ** 2))
            edge = 647.6 + bow + 0.24 * edge_weight + 1.06 * spread + rise
            gap = (0.2 * edge_weight + 1.3 * edge_weight**2.25) * (1 - seal) ** 2 + 6.28 * spread
            bottom = edge - gap
            enamel = min(gap * 0.68, tooth * (0.74 * (1 - seal) + 1.11 * spread))
            teeth = edge - enamel - gap * 0.085
            tongue = bottom + (0.055 + 0.245 * spread) * gap
            # The vermilion rolls back into the opening on each side.
            # Keep the teeth behind the wet edge as the lips round.
            arch = 0.24 * opening + 1.22 * rounding
            crown = 0.42 * math.exp(-((t / 0.26) ** 2))
            recess = min(1.0, gap / 4.5)
            rows = [
                (edge + 2.13 + 0.47 * edge_weight, 0.42),
                (edge + 1.4, 1.62),
                (edge + 0.52, 2.18 + crown),
                (edge, 1.94 + crown),
                (edge - gap * 0.085, 1.13 - 1.02 * recess),
                (teeth, 1.09 - 1.21 * recess),
                (teeth * 0.56 + tongue * 0.44, 0.53 - 2.02 * recess),
                (tongue, 0.52 - 1.57 * recess),
                (bottom + gap * 0.028, 0.86 - 1.1 * recess),
                (bottom, 1.78),
                (bottom - 0.58, 2.16),
                (bottom - 1.44, 2.38),
                (bottom - 2.41, 1.62),
                (bottom - 3.65, 0.46),
                (bottom - 4.72, 0.06),
            ]
            points.append(top[i])
            for r, (y, depth) in enumerate(rows, start=1):
                corner_scale = 0.12 + 0.88 * math.sqrt(edge_weight)
                if r < 4:
                    y = edge + (y - edge) * corner_scale
                if r > 10:
                    y = bottom + (y - bottom) * (0.58 + 0.42 * edge_weight)
                hit = skin.ray_cast(V((x, y, 90)), -Z)[0]
                lift_z = arch * ease(r / 3) * ease((16 - r) / 3)
                points.append(hit + Z * (edge_weight * (depth + lift_z)))
            points.append(bottom_loop[i])
        return points + sides

    for i, (x, lower) in enumerate(lower_uv):
        # The ivory and tongue stop short of the dark corners.
        fill = {5: 50, 6: 51 if 5 <= i <= 14 else 50, 7: 52, 8: 52, 9: 53 if 5 <= i <= 14 else 52, 10: 50}
        u, upper = upper_uv[9 - abs(i - 9)]
        for r, texel in enumerate(
            [
                (u, upper - 19),
                (u, upper - 11.5),
                (u, upper - 6),
                (u, upper - 2),
                (u, upper),
                (u, upper),
                (u, upper),
                (x, lower),
                (x, lower),
                (x, lower),
                (x, lower),
                (x, lower + 2.5),
                (x, lower + 6.5),
                (x, lower + 10.5),
                (x, lower + 14.8),
                (x, lower + 20),
                (x, lower + 32),
            ]
        ):
            uv.append(bake_uv(*texel))
            if r and i:
                a = len(uv) - 1
                faces.append((a - 18, a - 17, a, a - 1))
                paint.append(fill.get(r, 24))
    # Stitch the strips beside each moving corner to the cheek. The
    # six fixed anchors follow the rings between the nose and the chin.
    inside = len(faces)
    for right in (False, True):
        start = 17 * (len(lower_uv) - 1) if right else 0
        anchor = start
        for rail in range(1, 17):
            here = start + rail
            if anchor != here - 1:
                faces.append((anchor, here - 1, here) if right else (anchor, here, here - 1))
            if rail in (1, 3, 5, 11, 13, 15):
                next_anchor = len(uv)
                uv.append(bake_uv(607, 319))
                faces.append((anchor, here, next_anchor) if right else (anchor, next_anchor, here))
                anchor = next_anchor
    paint.extend([24] * (len(faces) - inside))
    mesh = surface("Lacquered lips", profile(0, 0, 0, 0), faces, paint, head, uv)
    arc = mesh.attributes.new("Lip arc", "FLOAT", "CORNER")
    for loop in list(mesh.loops)[: 4 * inside]:
        arc.data[loop.index].value = (loop.vertex_index % 17) / 16
    for triangle in list(mesh.polygons)[inside:]:
        for index in triangle.loop_indices:
            mesh.uv_layers.active.data[index].uv = (607 / 1536, 1 - 319 / 1024)
    ob = parts[-1][0]
    ob.shape_key_add(name="Rest")
    for n, name in enumerate(("Jaw", "Round", "Smirk", "Seal")):
        key = ob.shape_key_add(name=name)
        positions = profile(*[int(i == n) for i in range(4)])
        for vert, point in zip(key.data, positions):
            vert.co = C @ (point - joints[head][1]) * scale
        for line in speech:
            key.value = line[n + 1]
            key.keyframe_insert(data_path="value", frame=1 + 3 * line[0])
    return ob


def portrait():
    # Sculpt the head in its own axes. Control the jaw in three views:
    # front half-width, depth at the chin/philtrum, turn into the side of
    # the jaw, then the back of the skull. The chin rounds underneath
    # before the contour rises towards the ears.
    # height, half-width, front, side, back, nose projection, nose radius
    contours = [
        (628, 2.15, 33.25, 32, 31, 0, 4),
        (628.6, 4.1, 34.5, 30, 27, 0, 4),
        (630, 6.7, 35.5, 26, 22, 0, 4),
        (632.9, 10.3, 36.6, 20, 14, 0, 4),
        (636.6, 14.6, 37.4, 15, 7, 0, 4),
        (641, 18.7, 38, 10, 0, 0, 4),
        (644, 21.5, 39.3, 6, -6.5, 0, 4),
        (646, 23.2, 39.6, 3, -12, 0, 4),
        (648, 24.9, 39.7, 1, -18, 0, 4),
        (650, 26.6, 39.8, 0, -23, 0, 4),
        (652, 28.1, 39.8, -0.5, -27, 0.1, 4),
        (654, 29.6, 39.5, -1, -31, 0.45, 3.6),
        (655.1, 30.3, 39.6, -1.3, -32.5, 1.6, 3.5),
        (655.9, 30.9, 39.7, -1.5, -34, 3.35, 3.3),
        (656.65, 31.4, 39.75, -1.7, -34.8, 5.1, 3.6),
        (657.5, 31.9, 39.8, -1.8, -35.5, 7.45, 4.1),
        (658.25, 32.2, 39.85, -2, -36, 8.44, 4.5),
        (659, 32.6, 39.9, -2, -37, 8.59, 4.6),
        (660, 33, 39.96, -2, -38, 8.04, 4.55),
        (661, 33.5, 40, -2, -39, 7.26, 4.45),
        (663, 34.3, 40, -2, -40.5, 5.97, 4.2),
        (665, 34.9, 40, -2, -42, 4.94, 4),
        (670, 35.9, 39.6, -2, -44, 3.12, 4.3),
        (673, 36.2, 39.4, -2, -45.5, 2.23, 4.6),
        (675, 36.3, 39.3, -2, -46, 1.62, 4.9),
        (679, 36.5, 40, -2, -46, 0.73, 5.8),
        (684, 36.6, 41.4, -2, -46, 0, 6),
        (689, 36.7, 42, -2, -46, 0, 6),
        (695, 36.4, 41, -2, -45, 0, 6),
        (702, 35.3, 38, -2, -43, 0, 6),
        (710, 32.3, 34, -2, -39, 0, 6),
        (717, 28, 29, -2, -34, 0, 6),
        (723, 22.2, 22, -2, -27, 0, 6),
        (728, 14, 13, -2, -18, 0, 6),
        (730, 8, 6, -2, -11, 0, 6),
        (731, 2, 0, -2, -5, 0, 6),
    ]
    # Move detail from the back of the skull, under the hair, to the
    # six strips that turn into the wings and nostrils.
    arcs = [tau * j / 48 for j in range(48) if j <= 12 or j >= 36 or j % 2 == 0]
    angles = sorted(arcs + [k * pi / 48 for k in (1, 3, 5, 91, 93, 95)])
    n = len(angles)
    pts = []
    for y, w, front, side, back, bump, radius in contours:
        for a in angles:
            a -= 0.13 * sin(3 * a) * math.exp(-2 * (1 - cos(a)))
            x = w * sin(a)
            c = cos(a)
            z = side + c * ((front - side) if c > 0 else (side - back))
            if c > 0:
                u = abs(x)
                z += bump * math.exp(-((x / radius) ** 2))
                wing = math.exp(-(((u - 3.9) / 1.85) ** 2) - ((y - 656.9) / 1.72) ** 2)
                nostril = math.exp(-(((u - 2.6) / 0.94) ** 2) - ((y - 656) / 0.68) ** 2)
                groove = math.exp(-((u / 1.16) ** 2) - ((y - 652.3) / 1.9) ** 2)
                z += 1.68 * wing - 0.86 * nostril - 0.31 * groove
                z += 3.1 * sin(a) ** 2 * c
                socket = math.exp(-(((u - 17) / 10) ** 2) - ((y - 676) / 6) ** 2)
                cheek = math.exp(-(((u - 20) / 13) ** 2) - ((y - 662) / 7.6) ** 2)
                z += 1.35 * cheek - 1.6 * socket
                z -= 1.5 * math.exp(-(((u - 13) / 8) ** 2) - ((y - 647) / 7) ** 2)
            # Taper the jaw in plan as well as in front. Keep the nose
            # and mouth forward while the ramus turns up to the ears.
            lower = ease((701 - y) / 30)
            flank = ease((39 - z) / 30)
            x *= 1 - (0.048 + 0.066 * flank) * lower * (0.25 + 0.75 * ease((y - 636) / 25))
            z -= 3.55 * ease((645 - y) / 17) * ease((z - 10) / 21)
            underside = ease((30 - z) / 44) * ease((681 - y) / 34)
            pts.append((x, y + 8.8 * underside, z))
    # Sample the original cheek for lip placement before opening the
    # mouth. Preserve the surrounding edge exactly, including its depth.
    faces = grid(n, len(contours))
    skin = BVHTree.FromPolygons(pts, faces)
    rings = [i for i, row in enumerate(contours) if 636.6 <= row[0] <= 654]
    border = [[V(pts[i * n + j % n]) for j in range(-9, 10)] for i in reversed(rings)]
    cut = {i * n + j % n for i in rings[:-1] for j in range(-9, 9)}
    faces = [f for k, f in enumerate(faces) if k not in cut]
    used = sorted({i for face in faces for i in face})
    remap = {old: new for new, old in enumerate(used)}
    pts = [pts[i] for i in used]
    faces = [tuple(remap[i] for i in face) for face in faces]
    me = surface("Portrait • cheek and jaw", pts, faces, [0] * len(faces), head)
    # Raise the shadow towards the ears so the chin still tapers from below.
    # Interpolate distance before cutting the shadow, as in the FACE shader.
    jaw = me.attributes.new("Jaw contour", "FLOAT", "POINT")
    for datum, (x, y, z) in zip(jaw.data, pts):
        # Round the tip, then steepen the sides behind the cheeks.
        rise = 0.564 * (math.hypot(x, 2.9) - 2.9) + 0.0105 * x * x
        retreat = 0.45 * (30.4 - z) + 0.33 * max(24 - z, 0)
        datum.value = y - 628.35 - rise - retreat
    for r in (False, True):
        makeup(
            "Brows",
            skin,
            [
                (556, 596, 168),
                (544, 622, 171),
                (535, 638, 176),
                (528, 651, 182),
                (557, 653, 187),
                (592, 655, 191),
                (617, 658, 197),
                (634, 661, 204),
                (644, 661, 210),
                (654, 662, 214),
                (661, 663, 216),
            ],
            25,
            r,
        )
        eyelids(skin, r)
        makeup(
            "Twin cheek arrows",
            skin,
            [
                (522, 532, 251),
                (521, 556, 256),
                (522, 581, 261),
                (525, 588, 267),
                (529, 577, 274),
                (533, 570, 281),
                (535, 565, 287),
                (552, 561, 296),
            ],
            26,
            r,
            6,
        )
    return mouth(skin, border)


lips = portrait()
# Boundary vertices never leave their bind positions. Keep them out of
# the animation texture so the seam is bit-identical to the face.
speech_keys = list(lips.data.shape_keys.key_blocks)[1:]
lip_index = {}
for k, vertex in enumerate(lips.data.vertices):
    if any((key.data[k].co - vertex.co).length > 1e-7 for key in speech_keys):
        lip_index[k] = len(lip_index)


def low_angle_offset(p):
    # A second sculpt for the view under the chin. Move the cheeks in
    # towards the nose, then open a little space between eyes and lips.
    # Fade to the original skull behind the ears. Units match the sheet.
    x, y, z = p
    front = ease((z - 6) / 27)
    lower = 1 - ease((y + 24) / 44)
    taper = (0.165 + 0.026 * lower) * ease((z + 25) / 33)
    lift = -3.6 + 6.8 * ease((y - 4) / 19)
    return V((-x * taper, front * lift, -2 * front * lower))


def low_angle_key(ob):
    if not ob.data.shape_keys:
        ob.shape_key_add(name="Rest")
    key = ob.shape_key_add(name="Low angle", from_mix=False)
    key.value = 0.0  # Bake the dialogue without the camera correction.
    for vertex, target in zip(ob.data.vertices, key.data):
        delta = low_angle_offset(C.transposed() @ vertex.co / scale)
        target.co = vertex.co + C @ delta * scale
    return key


# The skin, eyelids, makeup and mouth share the correction.
# Keep the ear anchors and hair in their original head coordinates.
correctives = {ob: low_angle_key(ob) for ob, _ in parts}


def ear(side):
    # The helix curls out of the side of the skull, folding back
    # towards the lobe. Recess the concha inside the rim.
    rim = [
        (382, 334, 36),
        (382, 317, 35),
        (388, 301, 36),
        (402, 287, 36),
        (414, 283, 34),
        (430, 285, 32),
        (445, 294, 31),
        (455, 307, 31),
        (461, 330, 32),
        (462, 346, 32),
        (462, 365, 35),
        (455, 380, 36),
        (446, 385, 37),
        (431, 383, 39),
        (418, 373, 40),
        (399, 359, 40),
        (386, 348, 39),
    ]
    centre = V((427, 336, 37))
    # Turn the rim back from the lobe so that the ear follows the temple.
    lobe = from_sheet(439, 372, 39)
    anchor = joints[ears[int(side > 0)]][1]
    bend = rotation(-0.64)
    pts, uv, fs = [], [], []
    n = len(rim)
    for i, (r, h) in enumerate(
        ((0.65, -9), (1, 0), (0.93, 2.1), (0.74, 2.4), (0.59, 0.5), (0.34, -2), (0.065, -2.5))
    ):
        for j, q in enumerate(rim):
            u, v, d = centre.lerp(V(q), r)
            p = bend @ (from_sheet(u, v, d + h) - lobe)
            p.x *= -side
            pts.append(anchor + p - Z)
            uv.append(bake_uv(u, v))
            if i:
                a = (i - 1) * n + j
                b = (i - 1) * n + (j + 1) % n
                fs.append((a, a + n, b + n, b))
    m = [27] * len(fs)
    fs.extend((tuple(range(n)), tuple(reversed(range(6 * n, 7 * n)))))
    m.extend((2, 27))
    if side == 1:
        fs = [tuple(reversed(f)) for f in fs]
    surface("Ear • helix", pts, fs, m, head, uv)


def earrings():
    for s in (-1, 1):
        # The lobe and hook share an anchor, with a separate swing for each drop.
        ear(s)
        j = ears[int(s > 0)]
        a = joints[j][1]
        orb("Stud", a, (2.3, 2.4, 2.3), 13, head, 8)
        pipe("Hook", [a, a - Y * 4 + Z * 1.6, a - Y * 7], 1.02, 13, j)
        for k in (-1, 1):
            pipe("Kite frame", [a - Y * 6, a + X * k * 5.2 - Y * 18, a - Y * 32], 0.95, 14, j)
        loft(
            "Light shard",
            [(*a - Y * 29, 0.15, 0.1), (*a - Y * 18, 3, 2.1), (*a - Y * 9, 0.15, 0.1)],
            [38, 38],
            j,
            4,
        )


earrings()


layer = 1


def curve(knots, t):
    # Catmull-Rom interpolation through the section centres.
    i = min(int(t), len(knots) - 2)
    a, b, c, d = (V(knots[min(max(0, k), len(knots) - 1)]) for k in (i - 1, i, i + 1, i + 2))
    t -= i
    return b + 0.5 * t * ((c - a) + t * ((2 * a - 5 * b + 4 * c - d) + t * (3 * (b - c) + d - a)))


# Reuse small swatches of directional brushwork along the growth direction.
# Each row sets the left and right rails of an island on the original sheet.
silk = [
    (616, 32, 658, 23),
    (626, 66, 699, 48),
    (649, 119, 732, 82),
    (678, 171, 779, 136),
    (710, 215, 805, 176),
    (757, 266, 822, 249),
    (800, 313, 840, 302),
    (843, 376, 853, 361),
]
plume = [
    (555, 70, 578, 99),
    (510, 56, 537, 112),
    (470, 72, 497, 136),
    (417, 104, 448, 145),
    (380, 145, 396, 187),
    (352, 187, 372, 222),
]
sea = [
    (1040, 112, 1050, 121),
    (1023, 125, 1035, 128),
    (1016, 141, 1029, 145),
    (1013, 156, 1024, 160),
    (1018, 179, 1025, 179),
    (1024, 187, 1026, 187),
]
glacier = [
    (730, 473, 763, 473),
    (734, 495, 756, 497),
    (738, 508, 752, 509),
    (741, 541, 749, 543),
    (742, 589, 750, 588),
    (746, 603, 751, 601),
]
broad = [
    (215, 115, 231, 173),
    (171, 126, 207, 199),
    (141, 170, 170, 232),
    (99, 204, 115, 236),
    (48, 204, 67, 239),
    (8, 217, 14, 240),
]
gloss = [
    (201, 208, 216, 218),
    (162, 226, 183, 247),
    (110, 229, 149, 283),
    (65, 233, 90, 286),
    (13, 237, 17, 278),
]


# A swept scalp with a widow's peak and a raised temple over the ear.
cap = []
for t in (0, 0.12, 0.27, 0.46, 0.66, 0.82, 0.94, 0.995):
    for j in range(32):
        a = j * tau / 32
        low = 655 + 52 * max(0, cos(a)) ** 2 - 16 * max(0, -cos(a))
        b = math.asin((low - 683) / 55)
        phi = b + (pi / 2 - b) * t
        cap.append((43 * sin(a) * cos(phi), 683 + 55 * sin(phi), -4 + 48 * cos(a) * cos(phi)))
# Lay the brushwork diagonally across the crown, sweeping from
# the base of the tie towards the forehead between the bangs.
scalp_uv = []
for x, y, z in cap:
    u = min(0.97, max(0.03, 0.55 + 0.013 * (z - 0.62 * x)))
    t = min(0.91, max(0.04, 0.39 + 0.0086 * (x + 0.62 * z)))
    left, top, right, bottom = curve(plume, t * (len(plume) - 1))
    scalp_uv.append(bake_uv(left + (right - left) * u, top + (bottom - top) * u))
surface("Crown", cap, grid(32, 8), [3] * 226, head, scalp_uv)


# Cross sections follow the spine of each lock, with a steep dark underside
# and a shallow ridge on the painted side. Use a constant guide for the
# section axes to prevent flips at the inflections.
def lock(name, knots, joint=head, mat=3, *, map_to=None, depth=0.46, guide=None, steps=3, n=8):
    if guide is None:
        guide = hero.row[2]
    if mat == 5 and not map_to:
        map_to = sea if name.startswith(("Nape", "Ear", "Wind", "Right")) else glacier
    guide = V(guide)
    pts, uv, paint = [], [], []
    count = steps * (len(knots) - 1)
    for i in range(count + 1):
        t = i / count
        k = t * (len(knots) - 1)
        data = curve(knots, k)
        centre = V(data[:3])
        width = max(data.w, 0.065)
        tangent = (
            curve(knots, min(k + 0.05, len(knots) - 1)) - curve(knots, max(0, k - 0.05))
        ).xyz.normalized()
        across = guide.cross(tangent).normalized()
        out = tangent.cross(across)
        if map_to:
            left, top, right, bottom = curve(map_to, t * (len(map_to) - 1))
        for j in range(n):
            angle = tau * j / n
            u, v = sin(angle), cos(angle)
            p = centre + width * (across * u + out * v * depth)
            pts.append(p)
            side = u * 0.5 + 0.5
            if map_to:
                uv.append(bake_uv(left + (right - left) * side, top + (bottom - top) * side))
            else:
                uv.append((side, t))
            if i:
                is_back = cos(angle + pi / n) < 0
                paint.append((16 if mat != 5 else 30) if is_back else mat)
    return surface(
        name, pts, [tuple(reversed(f)) for f in grid(n, count + 1)], paint + [paint[0], paint[-1]], joint, uv
    )


def sheet_lock(name, path, *args, **kwargs):
    lock(name, [(*from_sheet(x, y, d), w / 5) for x, y, d, w in path], *args, **kwargs)


# Sweep the fringe across the temple in head space. A dark inner
# lock leads to the bridge. The larger sections leave the eye and the
# mouth clear when viewed from the far side.
lock(
    "Brow • silk",
    [
        (-14, 719, 31, 5),
        (-12, 704, 43.5, 8),
        (-7, 692, 46, 5.1),
        (-3, 678, 47, 2.1),
        (1, 670, 46, 1.05),
        (5, 664, 44, 0),
    ],
    fringe,
    map_to=silk,
    guide=(0, 0, 1),
)
lock(
    "Bangs • arch",
    [
        (-8, 726, 25, 4),
        (-10, 720, 38, 8.5),
        (1, 708, 48, 11),
        (14, 698, 47, 10),
        (24, 689, 42, 6.6),
        (32, 681, 34, 3),
        (37, 671, 28, 0),
    ],
    fringe,
    map_to=silk,
    guide=(0.36, 0.1, 1),
)
lock(
    "Bangs • blade",
    [
        (-4, 732, 19, 5.5),
        (-3, 725, 36, 10),
        (12, 711, 46, 12.5),
        (28, 695, 42, 11),
        (39, 678, 30, 7),
        (45, 653, 24, 2.5),
        (53, 642, 26, 0),
    ],
    fringe,
    map_to=silk,
    guide=(0.59, 0.05, 0.97),
)
lock(
    "Bangs • quill",
    [
        (-1, 735, 16, 4),
        (7, 727, 33, 8),
        (22, 709, 42, 9),
        (38, 693, 36, 7),
        (48, 676, 28, 3.8),
        (53, 665, 18, 0),
    ],
    fringe,
    map_to=silk,
    guide=(0.6, 0.15, 0.95),
)
lock(
    "Fine lock",
    [(-2, 728, 26, 1), (14, 720, 43, 3.1), (32, 705, 48, 2.3), (44, 688, 41, 1.15), (46, 677, 36, 0)],
    fringe,
    map_to=plume,
    guide=(0.52, 0.05, 0.89),
)
lock(
    "Fine lock",
    [(19, 716, 38, 1), (40, 701, 42, 2), (56, 680, 33, 1.7), (58, 657, 21, 0.9), (50, 651, 18, 0)],
    fringe,
    map_to=plume,
    guide=(0.86, 0, 0.7),
)
sheet_lock(
    "Ink point", [(582, 42, -7, 12), (605, 3, 1, 16), (643, -44, -1, 7), (725, -63, -4, 0)], head, map_to=silk
)

# Combed temple, two ribbon-fine stray hairs, dark lashes of hair at the cheek.
sheet_lock(
    "Temple • inner",
    [
        (598, 80, 16, 24),
        (545, 114, 24, 26),
        (476, 155, 28, 31),
        (390, 248, 32, 28),
        (342, 336, 33, 12),
        (348, 412, 38, 0),
    ],
    head,
    map_to=plume,
)
sheet_lock(
    "Temple • sweep",
    [
        (590, 94, 20, 14),
        (532, 84, 21, 32),
        (441, 120, 21, 41),
        (365, 190, 24, 34),
        (309, 260, 26, 11),
        (257, 288, 29, 0),
    ],
    head,
    map_to=plume,
)
sheet_lock(
    "Temple • flow",
    [
        (585, 108, 21, 3),
        (535, 131, 28, 19),
        (492, 171, 31, 26),
        (427, 230, 34, 32),
        (362, 289, 36, 19),
        (312, 403, 41, 0),
    ],
    head,
    map_to=plume,
)
sheet_lock(
    "Temple • arch",
    [(590, 109, 20, 3), (552, 91, 26, 21), (476, 102, 28, 24), (416, 132, 28, 13), (353, 189, 33, 0)],
    head,
    map_to=plume,
)
sheet_lock(
    "Temple • crest",
    [(563, 96, 23, 17), (549, 56, 18, 15), (505, 66, 13, 16), (461, 103, 16, 0)],
    head,
    map_to=plume,
)
sheet_lock(
    "Loose strand",
    [(587, 105, 24, 4), (530, 88, 30, 7), (432, 151, 35, 3), (329, 247, 40, 1.3), (265, 256, 43, 0)],
    head,
    map_to=plume,
    depth=0.6,
    n=6,
)
sheet_lock(
    "Loose strand",
    [(540, 151, 26, 4), (459, 231, 35, 7), (337, 303, 40, 3), (270, 317, 44, 0)],
    head,
    map_to=plume,
    n=6,
)
lock(
    "Cheek • hook",
    [
        (-29, 690, 30, 2),
        (-28, 677, 30, 2.2),
        (-25.5, 660, 31.7, 1.64),
        (-21.5, 648, 33, 0.83),
        (-14, 640, 36, 0),
    ],
    head,
    map_to=plume,
)
lock(
    "Cheek • blade",
    [(-33, 683, 27, 1), (-36, 670, 28, 2.6), (-35, 656, 26, 3), (-32, 642, 24, 1.8), (-33, 625, 19, 0)],
    fringe,
    map_to=silk,
)
sheet_lock(
    "Temple • tip",
    [(538, 146, 31, 3), (494, 203, 39, 10), (442, 289, 44, 9), (363, 369, 46, 0)],
    head,
    map_to=plume,
)
lock(
    "Cheek • jade",
    [(-34, 688, 25, 1.6), (-30.8, 652, 29, 3.8), (-26, 628, 25, 3.4), (-35, 609, 14, 1.9), (-46, 595, 8, 0)],
    fringe,
    5,
    guide=(-0.65, 0.0, 0.76),
)
lock(
    "Cheek • curl",
    [(-32, 663, 25, 1), (-31, 647, 28, 2), (-30, 627, 26, 1.5), (-37, 615, 21, 0.9), (-43, 606, 11, 0)],
    fringe,
    5,
)
sheet_lock(
    "Ear • curl",
    [(384, 259, 27, 2), (352, 339, 33, 17), (347, 405, 41, 6), (391, 481, 48, 0)],
    fringe,
    map_to=plume,
)
sheet_lock(
    "Ear • lining", [(340, 261, 8, 15), (339, 370, 16, 27), (371, 486, 23, 12), (428, 558, 31, 0)], fringe, 5
)
# Part the locks in front of and behind the far ear. In the close-up
# the pendant needs room to swing between the cheek and the collar.
lock(
    "Temple • right",
    [(31, 695, 26, 7.6), (38, 673, 24, 7.2), (42, 650, 21, 5.9), (46, 628, 18, 3.4), (50, 614, 23, 0)],
    fringe,
    map_to=silk,
    guide=(0.95, 0, 0.4),
)
lock(
    "Right curl",
    [(31, 694, 28, 2.5), (27.5, 662, 29, 3.4), (28.5, 646, 31, 2.1), (26.5, 640, 33, 0)],
    fringe,
    5,
    guide=(0.7, 0.0, 0.8),
)
lock(
    "Ocean sweep",
    [(34, 683, 20, 3.4), (34, 657, 26, 5.6), (34, 636, 29, 4.1), (41, 620, 31, 2.3), (49, 611, 29, 0)],
    fringe,
    5,
    guide=(0.58, 0, 0.8),
)
lock("Fine jade", [(30, 682, 27, 0.6), (40, 668, 13, 1.6), (37, 637, -2, 2.4), (14, 597, 2, 0)], fringe, 5)
lock(
    "Quill",
    [(34, 699, 31, 2), (42, 675, 26, 3.7), (48, 648, 19, 2.2), (44, 633, 21, 1), (37, 630, 27, 0)],
    fringe,
    map_to=plume,
    guide=(0.68, 0, 0.81),
)

lock(
    "Nape • down",
    [(36, 674, 15, 2.2), (39, 654, -5, 7.6), (35, 630, -11, 4.6), (33, 614, -14, 0)],
    fringe,
    5,
)
sheet_lock(
    "Nape • lift", [(715, 317, -17, 8), (726, 428, -16, 42), (723, 526, -8, 22), (782, 671, 11, 0)], fringe, 5
)
lock(
    "Flare",
    [(32, 686, 30, 0.6), (45, 661, 23, 1.8), (46, 634, 17, 1), (54, 604, 13, 0)],
    fringe,
    map_to=plume,
)
lock("Sideburn", [(36, 673, 30, 1.8), (40, 654, 23, 2.8), (42, 644, 16, 1.8), (45, 628, 7, 0)], fringe, 5)
sheet_lock(
    "Ear • thread", [(422, 256, 26, 6), (367, 357, 44, 8), (360, 427, 46, 3), (421, 485, 53, 0)], fringe, 5
)
sheet_lock("Brow • point", [(564, 93, 26, 15), (571, 101, 27, 17), (601, 121, 27, 0)], head, map_to=plume)
sheet_lock("Brow • point", [(575, 41, 21, 8), (587, 93, 30, 19), (618, 128, 31, 0)], head, map_to=silk)
lock(
    "Flight",
    [(9, 704, 51, 0.7), (28, 693, 46, 1.6), (41, 680, 37, 1), (49, 659, 30, 0.6), (48, 643, 24, 0)],
    fringe,
    map_to=plume,
    guide=(0.47, 0.05, 0.98),
)
# Enclose the back of the head. Plait smaller locks into the tie.
for s in (-1, 1):
    lock(
        "Nape • crown",
        [
            (s * 14, 729, -23, 10),
            (s * 34, 709, -25, 19),
            (s * 41, 685, -24, 18),
            (s * 35, 662, -19, 12),
            (s * 40, 643, -12, 0),
        ],
        head,
        map_to=plume,
        guide=(s * 0.84, 0.1, -0.60),
    )
    lock(
        "Nape • comb",
        [
            (s * 9, 725, -33, 8),
            (s * 22, 713, -41, 18),
            (s * 33, 691, -41, 17),
            (s * 26, 665, -38, 11),
            (s * 24, 646, -26, 0),
        ],
        head,
        map_to=silk,
        guide=(s * 0.56, 0.19, -0.84),
    )
    lock(
        "Sides",
        [(s * 13, 730, -16, 11), (s * 34, 711, -6, 16), (s * 42, 686, -7, 13), (s * 47, 651, -8, 0)],
        map_to=plume,
        guide=(s * 0.9, 0, 0.2),
    )
# Narrow combed sections on the reverse keep the hair dimensional
# below the tie and between the sideburns and the crown.
for side in (-1, 1):
    lock(
        "Nape • plait",
        [
            (5 * side, 716, -45, 6),
            (15 * side, 696, -53, 14),
            (14 * side, 675, -52, 10),
            (8 * side, 660, -44, 5),
            (12 * side, 648, -36, 0),
        ],
        head,
        map_to=silk,
        guide=(0.21 * side, 0, -1),
    )
    lock(
        "Nape • streak",
        [
            (22 * side, 718, -34, 0.1),
            (38 * side, 703, -36, 2.4),
            (45 * side, 688, -35, 2.9),
            (43 * side, 674, -32, 1.8),
            (32 * side, 659, -27, 0),
        ],
        head,
        5,
        guide=(0.75 * side, 0, -0.7),
        n=6,
    )
    lock(
        "Braid",
        [
            (17 * side, 731, 8, 10),
            (31 * side, 718, 16, 12),
            (41 * side, 699, 14, 11),
            (46 * side, 686, 9, 7),
            (49 * side, 674, 6, 0),
        ],
        head,
        map_to=plume,
        guide=(side, 0.41, 0.42),
    )

# Two inset triangular clips follow the curvature of the temple.
for i in range(2):
    x, y, d = [(423, 144, 43), (400, 180, 45)][i]

    def pin(u, v, x=x, y=y, d=d):
        return from_sheet(x + u, y + v, d - 0.032 * u + 0.038 * v)

    def plate(label, points, material, thickness):
        panel(label, [pin(*q) for q in points], material, head, hero.row[2], thickness)

    panel(
        "Clip • back",
        [pin(*q) - hero.row[2] * 0.73 for q in [(0, 1), (68, 31), (61, 46), (10, 32)]],
        11,
        head,
        hero.row[2],
        4,
    )
    plate("Clip • enamel", [(2, 3), (66, 32), (62, 42), (12, 25)], 13, 3.1)
    pipe("Top edge", [pin(0, 0) + hero.row[2] * 0.5, pin(66, 31) + hero.row[2] * 0.5], 0.51, 14, head, 5)
    pipe("Bezel", [pin(0, 0), pin(13, 28), pin(31, 14)], 0.50, 14, head, 5)
    panel(
        "Triangular inset",
        [pin(7, 6) + hero.row[2] * 0.49, pin(23, 14) + hero.row[2] * 0.49, pin(15, 22) + hero.row[2] * 0.49],
        11,
        head,
        hero.row[2],
    )
# Lacquer on the tie is held between two polished brass rims.
p0 = from_sheet(419, 115, -19)
p1 = from_sheet(365, 35, -29)
across = (p1 - p0).normalized().cross(hero.row[2]).normalized()
axis = (p1 - p0).normalized()
rim = across.cross(axis)


lock(
    "Tied hair",
    [
        (*from_sheet(467, 203, -22), 18),
        (*from_sheet(422, 152, -22), 17),
        (*from_sheet(402, 100, -22), 15),
        (*tie_socket, 15),
    ],
    head,
    3,
    map_to=plume,
    depth=0.82,
)


def cuff_pt(t, a, r):
    return p0.lerp(p1, t) + r * (across * sin(a) + rim * cos(a))


tie = [
    (0, 12),
    (0.1, 19),
    (0.17, 19.5),
    (0.3, 19.5),
    (0.31, 18.75),
    (0.72, 18.75),
    (0.73, 19.5),
    (0.85, 19.5),
    (0.86, 19.1),
    (1, 18),
]
loft(
    "Lacquered hair tie",
    [(*p0.lerp(p1, t), r, r) for t, r in tie],
    [16, 13, 14, 13, 8, 13, 14, 13, 16],
    head,
    24,
    across,
)
for i in range(10):
    a = tau * i / 10
    pipe(
        "Filigree",
        [cuff_pt(0.27, a, 19), cuff_pt(0.76, a + pi / 10, 19.7), cuff_pt(0.27, a + 2 * pi / 10, 19)],
        0.71,
        13,
        head,
        5,
    )
# The ponytail leaves the ferrule in a fan. Separate rolls of jade
# undersilk peek through the much darker top. Leave the negative spaces
# inside the two low curls open even when the head turns.
mane = pivot("High plumes", tie_socket, head)
lining = pivot("Jade lining", tie_socket, head)
ribbon = pivot("Free streamer", tie_socket, head)
hair = (mane, tail, lining, stream, ribbon)


def curl(j, rows, mat, map_to, root=7, depth=0.46, steps=3, n=8):
    bind = hero.transposed()
    position = neck_pivot + rotation(0.704, -0.397, -0.322) @ (tie_socket - joints[head][1])
    points = [(*tie_socket, root)]
    for x, y, z, width in rows:
        at = tie_socket + bind @ (mark(x, y, z) - position)
        points.append((*at, width))
    lock(
        "Wind • " + joints[j][0].name,
        points,
        j,
        mat,
        depth=depth,
        guide=bind @ Z,
        map_to=map_to,
        steps=steps,
        n=n,
    )


# Topknot and ribbons of light at the crown.
curl(
    mane,
    [(237, 18, -65, 15), (209, 7, -73, 14), (171, -1, -64, 10), (121, 14, -83, 3), (89, 39, -92, 0)],
    3,
    silk,
)
curl(
    mane,
    [(235, 20, -72, 10), (215, 11, -77, 9), (178, 7, -75, 5), (147, 12, -99, 3), (132, 42, -120, 0)],
    3,
    broad,
)
curl(mane, [(240, 12, -60, 7), (225, 4, -69, 5), (201, 2, -74, 1.3), (169, -4, -70, 0)], 3, gloss, n=6)
curl(
    mane,
    [
        (236, 18, -72, 17),
        (197, 28, -90, 26),
        (154, 47, -91, 18),
        (110, 32, -75, 9),
        (91, 34, -66, 6),
        (71, 45, -61, 2),
        (66, 65, -56, 0),
    ],
    3,
    plume,
)
curl(
    mane,
    [(225, 15, -52, 11), (201, 12, -40, 9), (168, 18, -35, 7), (143, 38, -27, 4), (118, 54, -38, 0)],
    3,
    silk,
    steps=4,
)
# Black outer loop. The fine tip folds back towards the underside.
curl(
    tail,
    [
        (234, 27, -59, 18),
        (198, 30, -60, 25),
        (151, 64, -51, 22),
        (93, 83, -43, 15),
        (45, 125, -18, 12),
        (36, 166, -12, 9),
        (46, 205, -14, 7),
        (68, 232, -16, 3.8),
        (92, 244, -21, 2.4),
        (108, 232, -25, 0),
    ],
    3,
    broad,
)
curl(
    tail,
    [
        (225, 38, -70, 11),
        (174, 55, -70, 17),
        (121, 67, -54, 16),
        (52, 71, -47, 7),
        (24, 85, -38, 4),
        (13, 107, -34, 3),
        (22, 126, -30, 0),
    ],
    3,
    silk,
    steps=4,
)
curl(
    lining,
    [
        (235, 34, -48, 8),
        (196, 47, -45, 15),
        (142, 76, -57, 20),
        (93, 95, -56, 18),
        (69, 107, -58, 11),
        (70, 140, -71, 4),
        (91, 148, -83, 0),
    ],
    5,
    sea,
)
curl(
    tail,
    [
        (232, 33, -29, 11),
        (189, 49, -18, 18),
        (147, 61, -27, 13),
        (110, 69, -30, 10),
        (82, 84, -20, 8),
        (59, 116, -7, 0),
    ],
    3,
    gloss,
)
curl(
    mane,
    [
        (217, 40, -23, 10),
        (170, 53, -42, 11),
        (131, 88, -35, 9),
        (77, 111, -6, 5),
        (34, 145, 3, 2),
        (12, 181, -8, 0),
    ],
    3,
    plume,
    n=6,
)
# Loose inner blades. One curls towards the viewer, one away.
curl(
    tail,
    [
        (231, 35, -48, 16),
        (200, 63, -44, 23),
        (155, 94, -36, 23),
        (119, 132, -16, 15),
        (110, 167, -15, 9),
        (124, 196, -21, 4),
        (141, 199, -28, 0),
    ],
    3,
    plume,
)
curl(
    tail,
    [
        (238, 33, -25, 13),
        (205, 36, -20, 14),
        (166, 66, -10, 12),
        (127, 110, -6, 11),
        (114, 156, -2, 6),
        (132, 186, 4, 0),
    ],
    3,
    silk,
)
curl(
    lining,
    [
        (229, 54, -71, 12),
        (180, 70, -55, 19),
        (146, 96, -45, 22),
        (119, 137, 2, 14),
        (108, 159, 9, 7),
        (125, 186, 15, 0),
    ],
    5,
    glacier,
)
curl(
    tail,
    [(245, 43, -88, 15), (205, 80, -93, 17), (190, 108, -96, 16), (157, 135, -91, 6), (133, 152, -93, 0)],
    3,
    broad,
)
curl(
    mane,
    [(245, 53, -94, 8), (206, 80, -122, 9), (188, 94, -109, 6), (182, 127, -103, 3), (151, 155, -96, 0)],
    3,
    plume,
    n=6,
)
# The sea-green lining sweeps out of the shade and towards the sun.
curl(lining, [(242, 57, -80, 9), (217, 85, -87, 10), (194, 94, -98, 8), (172, 113, -97, 0)], 5, sea)
curl(
    lining,
    [
        (238, 49, -92, 8),
        (192, 74, -120, 14),
        (151, 83, -102, 11),
        (99, 111, -93, 9),
        (44, 142, -60, 7),
        (25, 164, -55, 0),
    ],
    5,
    glacier,
)
curl(
    lining,
    [
        (245, 51, -71, 9),
        (215, 76, -63, 8),
        (191, 119, -59, 7),
        (155, 147, -65, 10),
        (102, 162, -56, 10),
        (48, 189, -54, 10),
        (19, 223, -40, 7),
        (23, 249, -34, 4),
        (47, 269, -28, 0),
    ],
    5,
    sea,
    steps=4,
)
curl(
    lining,
    [
        (224, 58, -84, 5),
        (185, 124, -97, 6),
        (121, 164, -99, 10),
        (84, 171, -86, 10),
        (51, 202, -73, 9),
        (39, 241, -61, 6),
        (50, 284, -55, 3),
        (81, 299, -40, 0),
    ],
    5,
    glacier,
    steps=4,
)
curl(
    tail,
    [
        (235, 50, -101, 7),
        (216, 70, -108, 8),
        (194, 120, -95, 8),
        (179, 154, -98, 5),
        (150, 166, -92, 3),
        (133, 157, -75, 0),
    ],
    3,
    silk,
)
curl(
    tail,
    [
        (230, 60, -53, 7),
        (175, 122, -59, 5),
        (115, 154, -56, 3.5),
        (62, 180, -51, 3.6),
        (25, 194, -43, 2.4),
        (11, 223, -25, 1.8),
        (20, 247, -24, 0),
    ],
    3,
    broad,
    n=6,
)

# A loose wisp peels off the tied mass, just above the head.
curl(mane, [(237, 24, -63, 3.2), (192, 16, -32, 3.1), (145, 11, -45, 1.8), (122, 3, -50, 0)], 3, silk, n=6)
curl(
    lining,
    [(218, 55, -86, 4), (165, 97, -58, 7), (75, 96, -46, 4), (19, 115, -26, 1.7), (8, 150, -23, 0)],
    5,
    sea,
    n=6,
    steps=4,
)
satin = [
    (202, 295, 181, 320),
    (155, 299, 162, 336),
    (113, 311, 137, 336),
    (62, 329, 102, 340),
    (34, 354, 70, 372),
    (6, 383, 40, 396),
]
curl(
    stream,
    [
        (248, 46, -37, 4.2),
        (233, 65, -5, 6),
        (212, 68, 6, 7.6),
        (190, 81, 12, 4.6),
        (163, 84, 21, 6.6),
        (132, 93, 26, 4.2),
        (87, 83, 36, 0),
    ],
    20,
    satin,
    root=3,
    depth=0.22,
    n=6,
    steps=4,
)
curl(
    ribbon,
    [
        (244, 61, -22, 4),
        (208, 79, -8, 5),
        (198, 95, -6, 6),
        (173, 102, 7, 7.6),
        (149, 128, 9, 7),
        (139, 143, 12, 0),
    ],
    20,
    satin,
    root=3,
    depth=0.24,
    n=6,
    steps=4,
)

layer = 2


def ink_uv(x, y):
    return bake_uv(x + 910, y)


def sections(name, rows, owner, paint, back=11, *, n=32, shape=None, print_at=None):
    """Sew curved cross sections from the full figure, top to bottom.

    The rails locate the outside tangents of the silhouette. Depth, skew and
    the seams inside each ring describe the volume even on its hidden side.
    """
    pts, uv, colors = [], [], []
    for i, (y, left, right, depth, radius, skew) in enumerate(rows):
        for j in range(n):
            angle = tau * j / n
            u, v = sin(angle), cos(angle)
            x = (left + right) * 0.5 + (right - left) * 0.5 * u
            z = depth + v * radius - u * skew
            point = mark(x, y, z)
            if shape:
                point = shape(point, i, u, v)
            pts.append(point)
            if print_at:
                a, b = print_at(point.x + 294, 761 - point.y, i, u, v)
                uv.append(ink_uv(a, b))
            if i:
                front = cos(angle + pi / n) > 0
                material = paint if front else back
                if callable(material):
                    material = material(i, j, angle + pi / n)
                colors.append(material)
    faces = [tuple(reversed(f)) for f in grid(n, len(rows))]
    return surface(name, pts, faces, colors + [colors[n // 2], colors[-n // 2]], owner, uv)


# A shallow hollow under each ear leads into a flared base. End the
# throat inside the collar before the suit widens into the shoulders.
sections(
    "Neck",
    [
        (83, 275, 311, -30, 18, 1),
        (95, 275.4, 310, -29, 17.6, 1),
        (102, 278, 307.5, -29.8, 16, 1.5),
        (110, 279.5, 305.5, -31, 14.5, 2),
        (117, 278.6, 305.6, -31, 14.7, 2),
        (125, 276.2, 306.3, -30, 16, 2),
        (134, 275.8, 306.8, -29, 17, 2),
    ],
    rib,
    1,
    1,
    n=24,
)

# The fore and aft depths vary independently. Model the clavicle,
# rib cage, side plane, tucked waist and hip in a continuous surface.
torso = [
    # Round the edge back into the cloth, with a narrow seam below it.
    (124.2, 273.8, 308.2, -29.9, 18.2, 2),
    (124.9, 272.5, 309.5, -29.9, 19.5, 2),
    (125.9, 273, 309, -29.9, 19, 2),
    (127.5, 272.4, 310, -29.5, 19.9, 2.4),
    (137, 270.6, 312, -28, 22.5, 3),
    (146, 264, 317, -25, 26, 5),
    (151, 248, 337, -24, 31, 20),
    (155, 230, 352, -24, 36, 32),
    (161, 221, 361, -21, 40, 41),
    (168, 223, 368, -16, 48, 41),
    (178, 238, 376, -13, 51, 32),
    (188, 246, 382, -11, 52, 26),
    (198, 250, 386, -9, 53, 22),
    (208, 255, 384, -7, 51, 22),
    (218, 260, 382, -5, 50, 21),
    (225, 268, 377, -4, 49, 20),
    (233, 275, 377, -3, 48, 17),
    (246, 281, 376, -3, 48, 15),
    (258, 296, 375, -4, 46, 13),
    (269, 304, 375, -5, 44, 10),
    (277, 306, 376, -4, 43, 9),
    (286, 301, 378, -3, 44, 8),
    (295, 295, 382, -3, 47, 9),
    (306, 286, 385, -2, 49, 10),
    (316, 275, 391, 0, 50, 12),
    (329, 266, 398, 1, 52, 14),
    (339, 263, 400, 2, 53, 13),
    (347, 263, 400, 2, 53, 12),
]


def fit(p, i, u, v):
    if i < 6:
        # Tilt the entire neck opening. Ease into the skew at the shoulders.
        p.y -= 2.3 * v + 1.5 * u
    if v > 0:
        w = p.x + 294
        # The jacket opening follows the two domed front panels, then
        # the darts turn in towards the side of the ribs.
        arc = [0, 0, 0, 0, 0, 0, 1, 2, 4, 8, 16, 24, 30, 29, 18, 6, 3, 2, 2, 3, 4, 6, 7, 9, 10, 9, 7, 6][i]
        prominence = math.exp(-(((w - 318) / 27) ** 2)) + 0.98 * math.exp(-(((w - 369) / 24) ** 2))
        p.z += arc * prominence * (1 - (1 - v) ** 3)
        p.z += (0, 0, 0, 0, 1.2, 4, 10)[min(i, 6)] * max(0, u) * v
        if i >= 15:
            p.z -= 2 * math.exp(-(((w - 355) / 5) ** 2))
    else:
        p.z += 4 * v
    return p


def suit_paint(i, j, a):
    if i < 6:
        return 49 if i == 3 else 11
    return 11 if sin(a) < -0.54 else 39


fabric = sections("Pressure suit", torso, rib, suit_paint, 10, n=48, shape=fit)
jersey = tree(fabric, rib)


def on_form(bvh, x, y, offset=1):
    pt, _, _, _ = bvh.ray_cast(mark(x, y, 210), -Z)
    if pt is None:
        raise ValueError(f"{x},{y} is off the fabric")
    return pt + offset * Z


def running_stitch(name, bvh, points, width, mat, owner):
    seam = []
    for a, b in pairwise(points):
        steps = max(2, math.ceil((V(a) - V(b)).length / 4.7))
        for i in range(steps):
            seam.append(on_form(bvh, *V(a).lerp(V(b), i / steps), width * 0.7))
    seam.append(on_form(bvh, *points[-1], width * 0.7))
    pipe(name, seam, width, mat, owner, 5)


# The close camera resolves the piping and the small double chevron
# at several times the scale of the standing study. Trace them as
# curved inlays fitted to the same triangles that receive the light.
def stitched_surface(mesh, owner):
    # Clip each motif against the actual triangles. Its depth then
    # follows every fold, including points between the drawn corners.
    mesh.calc_loop_triangles()
    pts = [C.transposed() @ v.co / scale + joints[owner][1] for v in mesh.vertices]
    triangles = []
    for tri in mesh.loop_triangles:
        a, b, c = (pts[k] for k in tri.vertices)
        if (b - a).cross(c - a).z > 0:
            corners = [a, b, c]
            x, y, _ = zip(*corners)
            triangles.append((corners, min(x), max(x), min(y), max(y)))

    def motif(label, paint, sections, depth=0.68):
        points, faces = [], []

        def clip(path, edge, start):
            clipped = []
            prev = path[-1]
            side = edge.cross(prev - start).z
            for point in path:
                new = edge.cross(point - start).z
                if (new < 0) != (side < 0):
                    clipped.append(prev.lerp(point, side / (side - new)))
                if new >= 0:
                    clipped.append(point)
                prev, side = point, new
            return clipped

        for (start, end), (last, tip) in pairwise(sections):
            for tri in [(start, end, last), (end, tip, last)]:
                a, b, c = (mark(*pt, 0) for pt in tri)
                if (b - a).cross(c - a).z < 0:
                    b, c = c, b
                left, top, _ = zip(a, b, c)
                x0, x1, y0, y1 = min(left), max(left), min(top), max(top)
                for corners, lx, hx, ly, hy in triangles:
                    if lx > x1 or hx < x0 or ly > y1 or hy < y0:
                        continue
                    path = corners
                    for u, v in [(a, b), (b, c), (c, a)]:
                        path = clip(path, v - u, u)
                        if len(path) < 3:
                            break
                    if len(path) < 3:
                        continue
                    start_at = len(points)
                    points.extend(p + Z * (depth * 0.43) for p in path)
                    for k in range(2, len(path)):
                        if (path[k - 1] - path[0]).cross(path[k] - path[0]).z > 1e-4:
                            faces.append((start_at, start_at + k - 1, start_at + k))

        if not faces:
            raise ValueError(f"{label} misses its surface")
        surface("Stitch • " + label, points, faces, [paint] * len(faces), owner)

    return motif


stitch = stitched_surface(fabric, rib)

stitch(
    "Collar facing",
    49,
    [
        ((276, 129), (296, 129)),
        ((278, 143), (296, 140)),
        ((280, 147), (295, 150)),
        ((286, 151), (297, 154)),
    ],
)
stitch(
    "High light",
    41,
    [
        ((299, 131), (302, 131)),
        ((306, 144), (310, 144)),
        ((314, 151), (321, 153)),
    ],
)
stitch(
    "Raglan",
    43,
    [
        ((282, 180), (284, 182)),
        ((283, 200), (292, 188)),
        ((286, 213), (301, 207)),
        ((294, 219), (312, 224)),
        ((303, 223), (318, 225)),
        ((317, 227), (323, 239)),
        ((323, 238), (328, 242)),
    ],
)
stitch(
    "Raglan shade",
    45,
    [((286, 201), (293, 202)), ((287, 209), (301, 207)), ((299, 219), (313, 224)), ((307, 223), (317, 225))],
    1.18,
)
stitch(
    "Dart",
    43,
    [
        ((298, 248), (318, 255)),
        ((307, 266), (319, 266)),
        ((308, 280), (316, 279)),
        ((302, 289), (308, 292)),
    ],
)
stitch(
    "Vent",
    43,
    [
        ((359, 177), (362, 178)),
        ((376, 190), (381, 192)),
        ((379, 201), (383, 203)),
        ((377, 210), (381, 213)),
        ((373, 219), (375, 223)),
        ((373, 236), (375, 238)),
    ],
)
stitch(
    "Violet",
    41,
    [((295, 179), (312, 178)), ((301, 188), (332, 183)), ((315, 186), (345, 192)), ((336, 189), (348, 193))],
)
stitch(
    "Turn",
    41,
    [
        ((345, 173), (349, 174)),
        ((341, 178), (362, 178)),
        ((346, 181), (372, 186)),
        ((359, 183), (375, 190)),
    ],
)
stitch(
    "Gather",
    46,
    [
        ((302, 222), (316, 224)),
        ((313, 224), (329, 218)),
        ((326, 223), (345, 209)),
        ((348, 208), (353, 201)),
    ],
)
stitch(
    "Bias",
    49,
    [
        ((335, 224), (348, 215)),
        ((343, 231), (357, 214)),
        ((368, 219), (371, 218)),
    ],
)
stitch(
    "Panel",
    49,
    [((339, 238), (343, 233)), ((345, 253), (365, 237)), ((352, 260), (371, 243)), ((339, 296), (340, 291))],
)
stitch(
    "Embroidered wing",
    48,
    [((305, 166), (306, 166)), ((315, 170), (327, 168)), ((328, 173), (332, 166))],
    1.32,
)
stitch(
    "Embroidered tail",
    48,
    [((312, 174), (314, 174)), ((322, 177), (330, 176)), ((336, 183), (338, 171))],
    1.52,
)
for seam in (
    [
        (295, 130.4),
        (295, 138),
        (296, 146),
        (298, 151),
        (298, 156),
        (296, 178),
        (309, 185),
        (318, 194),
        (322, 202),
        (324, 213),
        (324, 224),
        (326, 232),
        (325, 244),
        (331, 254),
        (333, 269),
        (331, 284),
        (330, 302),
        (330, 320),
    ],
    [
        (303, 131),
        (306, 138),
        (309, 142),
        (312, 145),
        (319, 151),
        (321, 153),
        (334, 162),
        (345, 168),
        (364, 176),
        (373, 182),
        (378, 191),
        (378, 202),
        (376, 209),
        (371, 219),
        (374, 229),
        (374, 238),
        (372, 253),
        (372, 270),
        (373, 285),
        (375, 303),
        (376, 325),
    ],
):
    running_stitch("Stitch • piping", jersey, seam, 0.77, 47, rib)
stitch("Chest reveal", 43, [((279, 169), (283, 171)), ((281, 181), (289, 177)), ((282, 201), (284, 185))])
stitch("Crest", 45, [((301, 244), (314, 251)), ((307, 256), (318, 263)), ((306, 269), (313, 272))], 1.3)
stitch(
    "Turned edge",
    13,
    [((299, 291), (306, 292)), ((307, 293), (315, 303)), ((314, 307), (321, 311)), ((324, 325), (332, 324))],
    1.7,
)
stitch(
    "Shoulder flash", 13, [((378, 300), (381, 302)), ((374, 313), (378, 315)), ((370, 326), (374, 327))], 1.7
)


# The belt rides on the pelvis. It conceals the joint with the spine
# during the turn. Fold the strap over the top of the left thigh.
hips = [
    (311, 281, 386, -2, 49, 10),
    (324, 267, 397, -1, 53, 11),
    (336, 257, 400, 0, 57, 12),
    (349, 250, 404, -2, 60, 11),
    (361, 245, 411, -3, 61, 11),
    (373, 241, 419, -6, 62, 12),
    (383, 246, 418, -7, 61, 12),
    (394, 265, 402, -7, 58, 12),
    (401, 290, 376, -7, 52, 10),
    (408, 311, 360, -8, 44, 7),
    (415, 320, 347, -10, 32, 4),
    (422, 326, 343, -14, 23, 3),
]


def hip_uv(x, y, i, u, v):
    return between(x, 319, 374), between(y, 355, 398)


def hip_paint(i, j, a):
    return 40 if -0.28 < sin(a) < 0.75 and i > 3 and i < 9 else 11


sections("Hip yoke", hips, base, hip_paint, 10, print_at=hip_uv)
waist = mark(331, 334, 2)
belt_roll = rotation(0.37, 0, -0.093)


def girdle(p, i, a):
    return waist + belt_roll @ p


loft(
    "Belt",
    [(0, -14, 0, 79, 61), (0, -11, 0, 79, 62), (0, 11, 0, 73, 58), (0, 14, 0, 72, 57)],
    [11, 17, 11],
    base,
    40,
    shape=girdle,
)


def leather(name, x, y, width, height, depth, thick, paint, b=2):
    w, h = width * 0.5, height * 0.5
    corners = [
        (-w + b, -h),
        (w - b, -h),
        (w, -h + b),
        (w, h - b),
        (w - b, h),
        (-w + b, h),
        (-w, h - b),
        (-w, -h + b),
    ]
    points = [
        waist + belt_roll @ V((x + u, y + v, depth - 0.0055 * (x + u) ** 2 - 0.22 * v)) for u, v in corners
    ]
    panel(name, points, paint, base, belt_roll @ Z, thick)


leather("Buckle • bronze frame", 0, 0, 37, 29, 65, 6, 13)
leather("Recess", 0, 0, 34, 25, 66, 2, 11)
leather("Enamel", 0, 0, 28, 23, 67, 2, 17)
for s in (-1, 1):
    leather("Keep", s * 26, 0, 12, 30, 65, 4, 36)
    leather("Stud", s * 26, 4, 4, 5, 66, 1, 13, 1)
    leather("Catch", s * 15, 1, 4, 14, 69, 3, 14, 1)
    leather("Latch", 0, s * 11, 12, 3, 69, 2, 14, 1)
    leather("Belt loop", s * 36, 0, 3, 28, 64, 3, 9, 1)


def luggage(s):
    left = s < 0
    centre = mark(*((247, 406, 54) if left else (416, 377, -2)))
    rot = rotation(-0.57 if left else 1.03, -0.05, -0.135 if left else 0.29)

    def bag(x, y, z):
        return centre + rot @ V((x, y, z))

    def tile(name, outline, at, mat, thick=2):
        panel(name, [bag(x, y, at) for x, y in outline], mat, base, rot @ Z, thick)

    def pocket(name, steps, mat):
        pts = []
        for y, w, d in steps:
            pts.extend(
                bag(x, y, z)
                for x, z in [
                    (-w + 4, d),
                    (w - 4, d),
                    (w, d - 4),
                    (w, -d + 4),
                    (w - 4, -d),
                    (-w + 4, -d),
                    (-w, -d + 4),
                    (-w, d - 4),
                ]
            )
        surface(name, pts, grid(8, len(steps)), [mat] * ((len(steps) - 1) * 8 + 2), base)

    pocket("Messenger bag", [(-33, 19, 10), (-30, 23, 13), (19, 23, 13), (31, 20, 11)], 37)
    pocket("Hinged flap", [(1, 24, 14), (18, 24, 15), (31, 23, 14), (34, 21, 11)], 11)
    pocket("Hanger", [(17, 12, 9), (28, 11, 11), (38, 9, 8)], 36)
    tile("Leather pinch", [(-7, 1), (6, 2), (11, 19), (5, 18)], 17, 11)
    tile("Snap", [(-5, -6), (4, -4), (9, 14), (1, 12)], 19, 13)
    for k in (-1, 1):
        x = k * 19
        tile("Binding", [(x - 3, -29), (x + 3, -29), (x + 3, 28), (x - 3, 28)], 14, 17)
        pipe(
            "Stitching",
            [bag(21 * k, 27, 13), bag(22 * k, 8, 15), bag(17 * k, 3, 15), bag(2 * k, 3, 15)],
            1.2,
            13,
            base,
            5,
        )
    pipe("Loop", [bag(-23, 25, 9), bag(-23, 35, 3), bag(18, 35, 3), bag(25, 27, 0)], 1.6, 13, base, 6)
    # A leather sling holds the bag clear of the hip.
    if left:
        a, b, c = mark(263, 388, 63), mark(295, 370, 75), mark(334, 342, 59)
    else:
        a, b, c = mark(426, 392, 10), mark(406, 371, 39), mark(385, 345, 46)
    for k in (-1, 1):
        pipe("Sling welt", [a + Y * k * 9, b + Y * k * 9, c + Y * k * 9], 1.2, 13, base, 6)
    panel(
        "Cross strap", [a + Y * 9, b + Y * 9, c + Y * 9, c - Y * 9, b - Y * 9, a - Y * 9], 11, base, thick=5
    )


for side in (-1, 1):
    luggage(side)


# Place the knee divots above the calf swell. The planted leg stays
# nearly vertical. The other one sweeps back and turns out at the ankle.
plant = [
    (340, 271, 309, 7, 28, 3),
    (357, 250, 317, 10, 45, 5),
    (370, 244, 321, 12, 52, 6),
    (392, 237, 325, 12, 55, 7),
    (415, 234, 326, 13, 57, 7),
    (442, 235, 323, 14, 56, 7),
    (456, 237, 320, 16, 54, 6),
    (480, 241, 316, 17, 52, 5),
    (508, 246, 312, 17, 46, 5),
    (529, 250, 309, 15, 40, 4),
    (550, 252, 306, 13, 35, 2),
    (570, 254, 303, 12, 32, 2),
    (584, 254, 300, 11, 28, 1),
    (594, 253, 298, 9, 28, 2),
    (603, 250, 298, 7, 26, 2),
    (615, 249, 297, 5, 23, 1),
    (632, 246, 292, 2, 24, 2),
    (648, 241, 291, -2, 28, 4),
    (669, 234, 292, -6, 32, 4),
    (689, 230, 293, -7, 34, 4),
    (707, 231, 291, -5, 32, 4),
    (728, 235, 287, -4, 30, 4),
    (750, 240, 284, -3, 25, 3),
    (782, 246, 281, -1, 22, 2),
    (811, 251, 282, 3, 18, 1),
    (838, 254, 285, 4, 17, 1),
    (876, 254, 283, 3, 17, 1),
]
free = [
    (341, 359, 397, -6, 29, 3),
    (361, 348, 408, -10, 43, 5),
    (380, 343, 419, -14, 50, 5),
    (404, 337, 427, -15, 54, 6),
    (430, 339, 433, -15, 55, 6),
    (452, 342, 436, -14, 55, 6),
    (469, 349, 438, -14, 51, 5),
    (491, 357, 439, -12, 48, 3),
    (512, 368, 440, -12, 43, 3),
    (537, 381, 441, -14, 36, 3),
    (561, 389, 443, -16, 33, 3),
    (578, 393, 446, -18, 30, 3),
    (591, 395, 449, -17, 30, 3),
    (602, 397, 449, -16, 30, 4),
    (615, 401, 450, -17, 27, 4),
    (633, 405, 455, -21, 25, 3),
    (651, 406, 462, -26, 28, 4),
    (672, 406, 470, -32, 33, 4),
    (690, 408, 475, -36, 37, 4),
    (711, 415, 480, -39, 36, 4),
    (732, 425, 484, -44, 32, 4),
    (756, 437, 486, -49, 28, 4),
    (781, 446, 489, -56, 24, 3),
    (804, 456, 492, -62, 21, 3),
    (830, 463, 498, -69, 19, 3),
    (848, 468, 503, -75, 18, 3),
    (874, 470, 504, -81, 18, 3),
]


def leg(rows, load):
    def cut(p, i, u, v):
        if 11 <= i <= 16:
            if v < 0:
                p.z -= 5 * v
            if i in (12, 13, 14):
                p.z += 5 * max(0, v) ** 3
        return p

    def tights(x, y, i, u, v):
        l, r = rows[i][1:3]
        if load and i < 8:
            if x < 307:
                x = min(x, 272 if i <= 6 else 274)
                if i <= 4:
                    x = between(x, 248, 263)
            else:
                x = max(310, x)
        return between(x, l + 3, r - 3), between(y, 364, 827)

    def stripes(i, j, a):
        if i <= 2:
            return 11
        if load and i < 8 and (-0.2 < sin(a) < 0.75 or i < 5):
            return 10
        if not load and i < 5:
            return 39
        if abs(sin(a)) > 0.97:
            return 10
        return 40

    def reverse(i, j, a):
        side = sin(a) * (-1 if load else 1)
        if side > 0.91 and i in (7, 9, 19):
            return 12
        if side < -0.87:
            return 37
        return 10 if side < 0.46 else 11

    mesh = sections("Leg • running tights", rows, base, stripes, reverse, n=28, shape=cut, print_at=tights)

    if load:
        cloth = tree(mesh, base)
        running_stitch(
            "Racing seam",
            cloth,
            [(286, 345), (292, 369), (287, 393), (284, 422), (289, 447), (296, 466), (301, 483)],
            0.9,
            6,
            base,
        )
    else:
        cloth = tree(mesh, base)
        running_stitch(
            "Racing seam",
            cloth,
            [(376, 350), (380, 360), (387, 370), (394, 381), (399, 393), (403, 406), (405, 418), (406, 430)],
            0.98,
            6,
            base,
        )


leg(plant, True)
leg(free, False)


# Build the trainers on one last, then plant one and turn the other out.
# The same seams, welt and overlapping straps continue around the heel.
def trainer(foot, yaw):
    turn = rotation(yaw)

    def place(x, y, z):
        return foot + turn @ V((x, y, z))

    def tab(name, pts, mat, d=1.5, normal=Z):
        panel("Trainer • " + name, [place(*p) for p in pts], mat, base, turn @ normal, d)

    # Height, heel and toe distances, half width. Pull the instep
    # tight under the webbing and flare the collar above the ankle.
    last = [
        (0, -48, 118, 39),
        (7, -51, 124, 42),
        (14, -51, 126, 43),
        (19, -50, 125, 43),
        (23, -49, 121, 42),
        (26, -47, 120, 41),
        (30, -46, 117, 40),
        (37, -43, 110, 38),
        (43, -40, 103, 36),
        (46, -39, 97, 35),
        (49, -37, 83, 33),
        (54, -35, 76, 32),
        (66, -32, 62, 29),
        (76, -30, 53, 28),
        (84, -29, 46, 28),
        (103, -27, 34, 26),
        (116, -26, 31, 26),
        (132, -24, 29, 25),
        (148, -22, 26, 23),
        (158, -20, 22, 22),
    ]
    n = 20

    def shape(y, u, v, margin=0):
        i = next(i for i, row in enumerate(last[1:]) if row[0] >= y)
        a, b = last[i], last[i + 1]
        t = (y - a[0]) / (b[0] - a[0])
        heel, toe, w = [x + (z - x) * t for x, z in zip(a[1:], b[1:])]
        z = (heel + toe) * 0.5 + (toe - heel) * 0.5 * math.copysign(abs(v) ** 0.71, v)
        narrow = 1 - 0.18 * max(0, -v) ** 0.5 * between((80 - y) / 32, 0, 1)
        x = w * narrow * math.copysign(abs(u) ** 0.77, u)
        if y < 42:
            x *= 1 - 0.20 * math.exp(-(((z - 23) / 23) ** 2))
        arch = math.exp(-(((z - 28) / 21) ** 2))
        if y < 47:
            y += (1 - y / 47) * (17 * arch + 7 * max(0, -v) ** 6 + 5 * max(0, v) ** 7)
        if y > 110:
            y += (y - 110) * (0.08 * u - 0.10 * v)
        return place(x + u * margin, y, z + v * margin)

    def material(i, j):
        k = min(j, n - 1 - j)
        if i == 1:
            return 46
        if i == 2:
            return 16 if k in (0, 3, 6, 9) else 17 if k == 1 else 8 if k < 5 else 19
        if i == 3:
            return 19 if k in (0, 9) else 7 if k < 5 else 43
        if i == 4:
            return 19 if not k else 17 if k == 1 else 8 if k <= 3 else 12
        if i == 5:
            return 16 if k <= 2 else 12
        if i < 9:
            if k <= 1:
                return 12
            if k == 2:
                return 43
            if k == 3 and i < 8:
                return 12
            if k >= 8:
                return 13 if i < 8 else 43
            if k >= 4:
                return 12 if i < 7 or k >= 7 else 11
        if i == 9 and k < 3:
            return 43
        if i == 10 and k < 2:
            return 12
        if i < 14 and k == 3:
            return 8 if i != 12 else 7
        if 11 <= i <= 14 and k == 1:
            return 43
        if i > 14 and k == 3:
            return 7
        if i > 14 and k == 4:
            return 9
        if i > 14 and k == 2:
            return 43 if i <= 16 else 7
        if 9 <= i < 12 and k == 7:
            return 45
        if i < 16 and k < 1:
            return 39
        if k >= 8:
            return 46
        if i > 18:
            return 9
        return 11

    pts, colors = [], []
    for i, (y, *_) in enumerate(last):
        for j in range(n):
            angle = tau * j / n
            pts.append(shape(y, sin(angle), cos(angle)))
            if i:
                colors.append(material(i, j))
    surface("Trainer • running sole", pts, grid(n, len(last)), colors + [16, 11], base)

    def wrap(name, path, lo, hi, paint, r=2):
        # Both band edges are sampled directly on the instep.
        p = []
        faces = []
        for j, (a, y) in enumerate(path):
            for h in (lo, hi):
                p.append(shape(y + h, sin(a), cos(a), r))
            if j:
                k = 2 * j
                faces.append((k - 2, k, k + 1, k - 1))
        surface("Trainer • " + name, p, faces, [paint] * len(faces), base)

    for sign in (-1, 1):
        across = [(j * pi / 12, 95 + sign * j * 4.15 - abs(j) * 1.12) for j in range(-8, 9)]
        h = 2.4 + sign * 1.6
        wrap("cross strap", across, -11, 11, 46, h)
        wrap("binding", across, -9, 8, 43, h + 0.6)
        wrap("racing stripe", across, -5, 6, 13, h + 1.3)
        label = across[2:5] if sign > 0 else across[-5:-2]
        wrap("label", label, -7, 7, 11, h + 2.3)
        wrap("print", [(a + 0.061, y) for a, y in label], -2, 2, 14, h + 3.8)
        # Laces disappear under the edges of the quarter panels.
        for y in (58, 70):
            wrap(
                "laces", [(j * 0.21, y + sign * j * 2.7) for j in range(-2, 3)], -1.6, 1.6, 46, 3 + sign * 0.5
            )
        wrap(
            "piping",
            [(sign * x, y) for x, y in [(1.48, 41), (1.39, 55), (1.22, 66), (1.03, 81)]],
            -4,
            4,
            8,
            1.5,
        )
        wrap(
            "heel cup",
            [(sign * x, y) for x, y in [(1.67, 53), (2.05, 50), (2.48, 73), (3.14, 74)]],
            -7,
            1,
            7,
            1.7,
        )
    cuff = [(j * pi / 10, 124 - 9 * cos(j * pi / 10)) for j in range(-10, 11)]
    for name, lo, hi, mat, margin in [
        ("counter", -8, 11, 46, 6),
        ("ankle clasp", -5, 10, 49, 7),
        ("turned edge", 9, 12, 43, 7),
        ("ankle lining", 11, 24, 48, 4),
        ("binding", 23, 25, 11, 4.2),
    ]:
        wrap(name, cuff, lo, hi, mat, margin)
    wrap("wing tips", cuff[7:14], -7, 10, 43, 7.5)
    wrap("wing tips", cuff[8:13], -9, 11, 12, 8.0)
    # A shaped tongue under the ankle wrap, and a raised brass clasp.
    tab("tongue", [(-13, 137, 31), (13, 137, 31), (10, 163, 26), (-10, 163, 26)], 8, 13)
    tab("lining", [(-9, 143, 31), (9, 143, 31), (8, 160, 29), (-8, 160, 29)], 11, 3)
    tab("catch", [(-16, 129, 42), (16, 129, 42), (0, 102, 46)], 46, 10)
    tab("badge", [(-14, 127, 43), (14, 127, 43), (0, 104, 47)], 13, 3)
    tab("enamel", [(-10, 125, 44), (10, 125, 44), (0, 109, 48)], 11, 1.4)
    tab("heel tape", [(-9, 35, -46), (9, 35, -46), (8, 140, -27), (-8, 140, -27)], 11, 6, -Z)
    tab("reflector", [(-8, 53, -44), (8, 53, -44), (7, 69, -41), (-7, 69, -41)], 12, 4, -Z)
    for mat, r, pad in [(46, 1.4, 1), (39, 2, 0.80)]:
        cap = []
        for y, w in [(0, 0.46), (8, 0.42), (24, 0.27), (27, 0.22)]:
            for j in range(-2, 3):
                a = w * pad * j * 0.5
                cap.append(shape(y * pad, sin(a), cos(a), r))
        faces = [(q, q + 1, q + 6, q + 5) for q in range(15) if q % 5 != 4]
        surface("Trainer • toe guard", cap, faces, [mat] * len(faces), base)
    wrap("toe seam", [(a * 0.29, 34 - 0.85 * abs(a)) for a in range(-4, 5)], -1.6, 0.6, 46, 0.7)
    tab("arrow", [(-12, 49, 88), (12, 49, 88), (0, 57, 76)], 7, 2)
    for z in (-29, -14, 65, 84, 100):
        w = 21 if z < 0 else 30
        tab("tread", [(-w, 0, z), (w, 0, z), (w - 2, 0, z + 12), (2 - w, 0, z + 12)], 16, 7, -Y)


trainer(mark(271, 993, 3), 0.092)
trainer(mark(482, 993, -78), 0.768)
strap = [
    ((302, 315, 88), (319, 318, 86)),
    ((296, 354, 86), (314, 356, 84)),
    ((290, 390, 86), (310, 393, 85)),
    ((282, 437, 87), (306, 439, 86)),
    ((274, 478, 85), (304, 481, 85)),
]
for (a, b), (c, d) in pairwise(strap):
    panel("Belt tail", [mark(*v) for v in (a, b, d, c)], 17, base, thick=4)
panel(
    "Strap • loop",
    [mark(*pos) for pos in [(288, 384, 89), (312, 387, 89), (310, 402, 90), (286, 399, 91)]],
    36,
    base,
    thick=4,
)
pipe(
    "Strap • seal",
    [mark(*pos) for pos in [(291, 453, 90), (300, 469, 90), (279, 468, 90), (291, 453, 90)]],
    2,
    11,
    base,
    6,
)


layer = 3


# Sew a curved piece of fabric between two rails. Only the outside
# receives the embroidered fabric. Turn back and stitch the edges.
def pattern(name, rows, mat, owner=rib, thickness=1.6, edge=8, cols=4):
    pts, uv, faces, paint = [], [], [], []
    for left, right, texL, texR, dart in rows:
        for i in range(cols + 1):
            t = i / cols
            p = V(left).lerp(V(right), t)
            p.z += dart * 4 * t * (1 - t)
            pts.append(p)
            a, b = V(texL).lerp(V(texR), t)
            uv.append(bake_uv(a, b))
    n = len(pts)
    stride = cols + 1
    pts.extend(p - Z * thickness for p in pts[:n])
    uv *= 2
    for j in range(len(rows) - 1):
        for i in range(cols):
            k = j * stride + i
            faces.append((k, k + 1, k + stride + 1, k + stride))
    paint.extend([mat] * len(faces))
    faces.extend(tuple(k + n for k in reversed(f)) for f in faces[:])
    paint.extend([9] * len(paint))
    border = [
        *range(cols),
        *range(cols, n - stride, stride),
        *range(n - 1, n - stride, -1),
        *range(n - stride, 0, -stride),
    ]
    for i, a in enumerate(border):
        b = border[(i + 1) % len(border)]
        faces.append((b, a, a + n, b + n))
        paint.append(edge)
    if (pts[1] - pts[0]).cross(pts[stride] - pts[0]).z < 0:
        faces = [tuple(reversed(f)) for f in faces]
    return surface(name, pts, faces, paint, owner, uv)


def cut_piece(name, rows, material=42, owner=rib, thickness=4, edge=9, cols=6):
    pieces = []
    for a, b, arc, *art in rows:

        def uv(pt):
            return (pt[0] + 910, pt[1])

        ta, tb = art or (uv(a), uv(b))
        pieces.append((mark(*a), mark(*b), ta, tb, arc))
    return pattern(name, pieces, material, owner, thickness, edge, cols)


def seam_path(name, points, width, mat, owner=rib):
    pipe(name, [mark(*p) for p in points], width, mat, owner, 6)


def inset(name, verts, paint, owner=rib, thick=2):
    panel(name, [mark(*p) for p in verts], paint, owner, thick=thick)


# Allow the shoulder line to tip away from the head. Hollow out the back
# of the coat around the shoulder blades instead of bridging the sleeve gap.
sections(
    "Bomber • back",
    [
        (135, 254, 338, -65, 11, 23),
        (145, 233, 363, -64, 21, 35),
        (160, 214, 386, -59, 28, 44),
        (178, 211, 394, -58, 30, 45),
        (189, 216, 396, -61, 32, 44),
        (207, 226, 389, -66, 30, 37),
        (228, 235, 391, -67, 25, 32),
        (249, 242, 391, -68, 22, 30),
        (264, 240, 390, -71, 24, 28),
        (268, 242, 390, -69, 23, 29),
    ],
    rib,
    11,
    7,
)
sections(
    "Collar • nape",
    [
        (116, 242, 284, -62, 9, 16),
        (121, 232, 349, -65, 17, 28),
        (125, 219, 388, -64, 20, 45),
        (134, 216, 392, -61, 19, 49),
        (148, 223, 381, -58, 21, 47),
        (153, 226, 377, -58, 23, 42),
        (163, 224, 372, -57, 25, 38),
    ],
    rib,
    9,
    8,
)


# The wing motif wraps the back, following its curvature in depth.
def crest(x, y):
    return mark(x, y, -103 - (x - 306) * 0.467)


for s in (-1, 1):
    for name, color, points in [
        ("Back yoke", 11, [(0, 214), (41, 176), (33, 203), (0, 228)]),
        ("Courier wing", 12, [(0, 221), (39, 184), (30, 201), (0, 228)]),
        ("Tail feather", 13, [(0, 248), (21, 217), (0, 233)]),
    ]:
        panel(name, [crest(306 + s * x, y) for x, y in points], color, rib, -Z, 3)
    seam_path(
        "Side dart",
        [
            (306 + s * 56, 178, -97 - s * 25),
            (306 + s * 48, 205, -99 - s * 24),
            (306 + s * 52, 232, -95 - s * 21),
            (306 + s * 48, 263, -93 - s * 20),
        ],
        1.4,
        9,
    )
seam_path(
    "Hem",
    [(243, 266, -49), (286, 266, -81), (310, 266, -94), (331, 266, -101), (360, 266, -107), (386, 266, -109)],
    3,
    11,
)
# Use the larger portrait for the triangle badge, the topstitching
# and the brass facing. Match the edges to the standing study.
cut_piece(
    "Collar • scarlet turned edge",
    [
        ((209, 132, 7), (210, 134, 8), 0, (98, 534), (98, 542)),
        ((221, 126, 2), (224, 137, 19), 1, (144, 514), (154, 570)),
        ((231, 121, -2), (240, 143, 30), 1.6, (208, 485), (227, 592)),
        ((242, 117, -9), (253, 148, 32), 2, (267, 464), (310, 616)),
        ((249, 115, -12), (262, 154, 31), 2.6, (325, 439), (373, 647)),
        ((253, 118, -11), (269, 160, 29), 1.8, (344, 445), (426, 678)),
        ((256, 126, -6), (274, 166, 32), 1.4, (372, 533), (462, 701)),
        ((264, 141, 7), (277, 171, 38), 1.5, (411, 604), (484, 717)),
        ((275, 161, 23), (278, 176, 44), 1, (466, 679), (503, 735)),
        ((278, 176, 44), (278, 179, 45), 0, (505, 733), (511, 742)),
    ],
    32,
    thickness=4,
)
cut_piece(
    "Lapel • folded lining",
    [
        ((210, 134, 6), (226, 151, 1), 2, (116, 558), (134, 568)),
        ((222, 136, 18), (228, 158, 12), 2, (151, 571), (167, 660)),
        ((239, 142, 25), (238, 165, 21), 2, (224, 587), (218, 686)),
        ((251, 149, 30), (245, 172, 26), 1, (310, 610), (316, 697)),
        ((262, 154, 29), (254, 176, 33), 1, (391, 651), (388, 747)),
        ((271, 163, 31), (269, 179, 38), 0.7, (439, 680), (447, 769)),
        ((277, 171, 41), (278, 181, 43), 0, (494, 722), (478, 760)),
    ],
    33,
    thickness=9,
    edge=11,
)
cut_piece(
    "Collar • brass facing",
    [
        ((319, 125, -47), (405, 123, -90), 2, (829, 592), (1004, 627)),
        ((320, 132, -36), (393, 137, -80), 2, (829, 610), (963, 675)),
        ((331, 141, -23), (377, 155, -57), 2, (831, 650), (906, 736)),
        ((342, 149, -11), (374, 165, -42), 3, (833, 695), (862, 778)),
        ((356, 162, 2), (374, 178, -20), 1.2, (839, 745), (848, 804)),
        ((374, 181, 5), (377, 184, 6), 0, (843, 780), (846, 801)),
    ],
    32,
    thickness=4,
    edge=11,
)
cut_piece(
    "Collar • rolled edge",
    [
        ((404, 124, -94), (390, 142, -86), 0, (115, 556), (134, 569)),
        ((391, 139, -82), (385, 155, -74), 1, (151, 571), (167, 660)),
        ((377, 153, -63), (390, 173, -57), 1, (224, 587), (218, 686)),
        ((374, 163, -40), (398, 182, -47), 1, (310, 610), (316, 697)),
        ((374, 176, -19), (394, 198, -22), 1, (391, 651), (388, 747)),
        ((373, 181, 2), (386, 204, -6), 0, (494, 722), (478, 760)),
    ],
    33,
    thickness=8,
    edge=11,
)

# Each half falls away from the rib cage along the zip, leaving a gap
# between the back hem and the belt. The nearer side turns out to camera.
cut_piece(
    "Jacket • near side",
    [
        ((226, 158, 25), (261, 158, 29), 2),
        ((213, 177, 28), (275, 170, 39), 8),
        ((214, 193, 35), (279, 186, 57), 6),
        ((222, 208, 37), (279, 206, 62), 5),
        ((228, 227, 35), (274, 226, 60), 6),
        ((228, 248, 33), (266, 250, 59), 6),
        ((221, 269, 29), (259, 274, 58), 4),
        ((221, 281, 25), (254, 294, 57), 3),
    ],
    thickness=21,
    edge=11,
    cols=10,
)
cut_piece(
    "Jacket • far side",
    [
        ((374, 163, -28), (385, 168, -39), 2, (431, 698), (250, 695)),
        ((376, 177, 7), (401, 178, -28), 3, (383, 750), (223, 713)),
        ((386, 194, 12), (405, 188, -26), 6, (406, 786), (256, 734)),
        ((388, 207, 14), (406, 206, -29), 6, (391, 826), (267, 755)),
        ((386, 228, 15), (403, 225, -27), 6, (361, 892), (288, 850)),
        ((386, 247, 14), (408, 246, -21), 6, (374, 935), (307, 923)),
        ((388, 267, 13), (413, 264, -17), 4, (348, 957), (292, 887)),
        ((387, 281, 14), (411, 285, -13), 3, (341, 994), (296, 936)),
    ],
    34,
    thickness=17,
    edge=11,
)
inset("Jacket • lower facing", [(387, 261, 17), (414, 265, -10), (411, 285, -8), (387, 281, 16)], 11, thick=4)
seam_path("Pocket", [(396, 219, 8), (404, 244, -1), (412, 264, -9)], 1.2, 13)
orb("Rivet", mark(397, 270, 9), (1.6, 2.1, 1.9), 13, rib, 8)
cut_piece(
    "Lapel • far point",
    [
        ((375, 162, -17), (377, 162, -19), 0, (844, 604), (853, 605)),
        ((377, 174, 3), (390, 171, -8), 0.6, (847, 660), (922, 648)),
        ((384, 188, 11), (401, 178, -14), 1, (856, 716), (974, 648)),
        ((389, 199, 15), (394, 188, 1), 0.3, (856, 766), (916, 712)),
        ((389, 203, 16), (391, 201, 11), 0.1, (842, 782), (849, 781)),
    ],
    32,
    thickness=4,
)
seam_path("Fold", [(375, 163, -16), (399, 177, -12), (397, 183, -6), (390, 201, 15)], 1.24, 13)
inset(
    "Underlap • near",
    [(224, 160, 25), (262, 161, 24), (273, 212, 36), (260, 252, 31), (250, 292, 41), (214, 272, 18)],
    11,
    thick=39,
)
inset(
    "Underlap • far",
    [(377, 173, -21), (401, 182, -39), (409, 272, -29), (386, 289, 1), (375, 262, 0), (379, 213, 0)],
    11,
    thick=57,
)
cut_piece(
    "Point • turned lapel",
    [
        ((233, 179, 65), (234, 181, 66), 0, (829, 592), (831, 602)),
        ((244, 177, 61), (251, 192, 69), 2, (849, 603), (932, 677)),
        ((256, 173, 56), (262, 201, 72), 2, (885, 621), (942, 697)),
        ((270, 167, 47), (274, 212, 69), 2, (935, 630), (906, 736)),
        ((272, 170, 47), (275, 211, 68), 1.6, (947, 635), (905, 737)),
        ((277, 180, 51), (276, 207, 66), 1.4, (914, 693), (884, 763)),
    ],
    32,
    thickness=3,
)
seam_path(
    "Lapel • edge",
    [(268, 168, 53), (250, 176, 63), (233, 180, 67), (252, 192, 72), (265, 204, 73), (274, 218, 69)],
    1.14,
    13,
)
orb("Rivet", mark(248, 180, 70), (1.85, 1.8, 1.8), 14, rib, 7)
for zipper in [
    [
        (374, 164, -19),
        (379, 180, 9),
        (387, 196, 16),
        (388, 213, 16),
        (386, 235, 16),
        (386, 260, 17),
        (388, 280, 17),
    ],
    [
        (275, 166, 42),
        (279, 179, 49),
        (280, 201, 64),
        (279, 214, 63),
        (269, 244, 61),
        (261, 270, 60),
        (253, 295, 58),
    ],
]:
    seam_path("Tape", zipper, 2.4, 11)
    for a, b in pairwise(zipper):
        steps = max(1, round((V(a) - V(b)).length / 4.7))
        for i in range(steps):
            c = mark(*V(a).lerp(V(b), i / steps)) + 2.15 * Z
            pipe("Tooth", [c - X * 1.35, c + X * 1.35], 0.72, 13, rib, 4)
    x, y, z = zipper[-1]
    inset(
        "Stop",
        [(x - 3, y, z + 1), (x + 3, y, z + 1), (x + 3, y - 10, z + 3), (x - 3, y - 10, z + 3)],
        13,
        thick=4,
    )
    orb("Rivet", mark(x, y - 5, z + 4), (1.1, 1.4, 1), 11, rib, 7)
seam_path("Pocket • binding", [(257, 204, 64), (246, 247, 54), (241, 267, 51)], 1.3, 13)
seam_path("Pull", [(406, 279, -1), (406, 309, 0), (410, 317, 0), (404, 317, 0), (406, 309, 0)], 1.44, 13)
inset("Snap", [(402, 277, 3), (409, 278, 2), (408, 303, 2), (403, 300, 3)], 11, thick=5)


# Cut the two sleeves on different axes. The large open cuffs turn
# back inside themselves. The last three rings form the dark lining.
def sleeve(name, rings, owner, reverse=False):
    n = 36
    points, uv, colors = [], [], []
    for i, (l, r, d, flare, material, inside) in enumerate(rings):
        for j in range(n):
            angle = tau * j / n
            u, v = sin(angle), cos(angle)
            x, y, z = V(l).lerp(V(r), 0.5 + 0.5 * u)
            depth = d * v
            crease = sin(3 * angle - 0.28 * i)
            if 1 < i < len(rings) - 6:
                depth += v * (3 * crease + 1.4 * sin(5 * angle + 0.3 * i))
            y += flare * v
            if len(rings) - 4 <= i:
                depth *= 0.94
            points.append(mark(x, y, z + depth))
            # The broad race stripes come from the large portrait. On
            # the folds under the arm use the smaller, curved side swatch.
            if not reverse and i <= 6:
                q = (u + 1) * 0.5
                left, top, right, bottom = [
                    (166, 713, 240, 727),
                    (145, 717, 245, 734),
                    (75, 735, 252, 754),
                    (31, 748, 264, 773),
                    (10, 781, 274, 816),
                    (10, 825, 299, 860),
                    (8, 879, 315, 907),
                ][i]
                uv.append(bake_uv(left + (right - left) * q, top + (bottom - top) * q))
            elif reverse:
                uv.append(ink_uv(between(x, 408, 486), between(y, 199, 314)))
            else:
                uv.append(ink_uv(between(x, 115, 239), between(y, 203, 309)))
            if i:
                dark = cos(angle + pi / n) < 0
                hue = inside if dark else material
                if hue == 42:
                    if reverse:
                        hue = 7 if u < 0.12 else 8
                    else:
                        hue = [11, 11, 7, 8, 7][i - 9]
                colors.append(hue)
    faces = grid(n, len(rings))
    if not reverse:
        faces = [tuple(reversed(f)) for f in faces]
    return surface(name, points, faces, colors + [9, 11], owner, uv)


near_sleeve = [
    ((230, 156, 20), (243, 157, 15), 8, 0, 7, 9),
    ((210, 161, 19), (249, 162, 20), 26, 0, 34, 8),
    ((195, 168, 17), (251, 178, 22), 36, -2, 34, 7),
    ((177, 181, 15), (247, 189, 25), 45, -3, 34, 7),
    ((151, 204, 17), (246, 203, 30), 51, -7, 34, 7),
    ((137, 221, 24), (242, 221, 32), 53, -11, 34, 12),
    ((128, 234, 30), (234, 242, 35), 52, -16, 34, 7),
    ((125, 239, 34), (232, 246, 39), 51, -18, 9, 9),
    ((117, 250, 42), (230, 254, 45), 53, -21, 8, 7),
    ((110, 268, 50), (235, 256, 51), 56, -23, 42, 7),
    ((112, 276, 51), (237, 260, 52), 57, -24, 42, 11),
    ((118, 297, 54), (237, 262, 53), 60, -25, 42, 7),
    ((110, 312, 55), (241, 267, 57), 58, -28, 8, 7),
    ((118, 323, 57), (244, 272, 59), 59, -30, 42, 8),
    ((132, 337, 58), (245, 274, 62), 59, -35, 7, 7),
    ((141, 354, 62), (244, 276, 62), 59, -36, 8, 8),
    ((144, 367, 63), (244, 279, 66), 58, -34, 11, 11),
    ((148, 362, 59), (240, 282, 61), 53, -30, 11, 11),
    ((154, 342, 53), (232, 278, 52), 47, -24, 11, 11),
    ((154, 301, 25), (211, 265, 24), 29, -11, 11, 11),
]
near_shell = sleeve("Near sleeve", near_sleeve, rib)
trim = stitched_surface(near_shell, rib)
trim(
    "Sleeve fold",
    9,
    [((125, 244), (145, 221)), ((162, 229), (164, 224)), ((192, 224), (201, 226)), ((222, 231), (227, 235))],
)
trim(
    "Sleeve • inset", 43, [((139, 269), (154, 266)), ((153, 242), (165, 244)), ((178, 220), (180, 225))], 1.4
)
trim(
    "Sleeve • shadow",
    9,
    [((118, 309), (122, 300)), ((150, 287), (144, 289)), ((187, 272), (200, 266)), ((233, 254), (235, 256))],
)
trim("Sleeve • fold", 8, [((176, 246), (183, 242)), ((200, 239), (192, 240)), ((220, 245), (229, 252))])
trim(
    "Sleeve • cuff facing",
    46,
    [((143, 354), (151, 336)), ((159, 322), (172, 306)), ((199, 284), (223, 266)), ((238, 279), (241, 272))],
)
trim(
    "Sleeve • gold strap",
    13,
    [((110, 276), (113, 288)), ((138, 267), (143, 281)), ((156, 263), (163, 275)), ((180, 256), (186, 268))],
    2.2,
)
trim("Sleeve • contrast", 14, [((133, 269), (139, 282)), ((141, 267), (147, 279))], 2.9)
trim(
    "Sleeve • binding",
    46,
    [((149, 277), (161, 270)), ((159, 303), (173, 294)), ((170, 319), (184, 309))],
    3.1,
)
trim(
    "Sleeve • brass charm",
    13,
    [((151, 270), (161, 264)), ((160, 276), (165, 270)), ((164, 280), (166, 275))],
    4.4,
)
trim(
    "Sleeve • white binding",
    12,
    [((151, 279), (157, 276)), ((157, 291), (163, 288)), ((171, 314), (178, 310))],
    4.55,
)
trim(
    "Sleeve • piping", 13, [((183, 278), (187, 285)), ((200, 273), (205, 279)), ((212, 267), (213, 271))], 4.6
)


# The far arm disappears into a loose tube at the elbow.
sections(
    "Sleeve • far shoulder",
    [
        (164, 350, 380, -56, 13, 9),
        (175, 347, 397, -61, 24, 10),
        (188, 348, 408, -63, 31, 9),
        (209, 352, 426, -64, 36, 7),
        (228, 360, 439, -65, 38, 7),
        (248, 375, 449, -66, 40, 4),
        (269, 384, 457, -64, 41, 3),
        (286, 393, 458, -66, 37, 2),
        (299, 409, 452, -66, 30, 1),
    ],
    arm,
    7,
    8,
)
cut_piece(
    "Stripe",
    [
        ((392, 179, -39), (398, 182, -38), 2),
        ((398, 187, -27), (408, 192, -33), 1),
        ((402, 194, -26), (417, 206, -34), 2),
        ((408, 201, -25), (419, 211, -34), 1),
    ],
    12,
    arm,
)
# Increasing height along the forearm reverses the winding of the tube.
far_shell = sleeve(
    "Raised sleeve",
    [
        ((395, 286, -55), (420, 313, -71), 25, 2, 8, 8),
        ((398, 269, -53), (451, 326, -62), 37, 5, 8, 7),
        ((403, 245, -54), (455, 307, -58), 44, 6, 9, 7),
        ((399, 231, -50), (466, 297, -54), 48, 8, 42, 9),
        ((418, 214, -47), (477, 294, -51), 49, 11, 42, 7),
        ((429, 220, -45), (484, 291, -48), 46, 13, 9, 9),
        ((441, 205, -41), (492, 286, -41), 50, 15, 42, 7),
        ((448, 197, -39), (498, 282, -38), 52, 17, 42, 7),
        ((453, 194, -37), (501, 279, -36), 54, 20, 13, 13),
        ((461, 189, -33), (504, 275, -32), 53, 22, 11, 11),
        ((468, 187, -32), (505, 271, -29), 52, 23, 11, 11),
        ((468, 193, -34), (499, 269, -31), 48, 21, 11, 11),
        ((454, 204, -41), (481, 274, -42), 41, 18, 11, 11),
        ((424, 252, -58), (446, 280, -60), 25, 6, 11, 11),
    ],
    wrist,
    True,
)


flap = stitched_surface(far_shell, wrist)
flap("Lining", 9, [((409, 284), (409, 295)), ((426, 274), (421, 290)), ((439, 257), (449, 245))])
flap("Sleeve • dart", 9, [((441, 210), (440, 215)), ((430, 235), (439, 282)), ((430, 242), (439, 262))])
flap(
    "Sleeve • underarm",
    9,
    [((422, 294), (417, 310)), ((437, 290), (451, 303)), ((461, 270), (455, 307))],
    1.4,
)


def pull_tab(mesh, x, y, owner):
    z = on_form(tree(mesh, owner), x, y).z
    inset(
        "Buckle • tab",
        [(x - 5, y, z), (x + 6, y - 3, z), (x + 3, y + 51, z + 2), (x - 4, y + 50, z + 2)],
        8,
        owner,
        thick=5,
    )
    for k in (-1, 1):
        seam_path(
            "Pull",
            [(x, y + 50, z + 3), (x + 3 * k, y + 51, z + 3), (x + k * 4, y + 70, z + 3), (x, y + 70, z + 3)],
            1.26,
            13,
            owner,
        )
    inset(
        "Stop",
        [(x - 4, y + 42, z + 3), (x + 3, y + 43, z + 3), (x + 4, y + 52, z + 4), (x - 4, y + 52, z + 4)],
        13,
        owner,
        thick=5,
    )
    orb("Rivet", mark(x, y + 5, z + 2), (3, 3, 2), 13, owner, 8)


pull_tab(near_shell, 143, 329, rib)
pull_tab(far_shell, 472, 282, wrist)


layer = 4


def limb(name, rows, mat, owner, n=14):
    # Local X of each oval points toward the camera. The sides of the
    # finger therefore turn around the bent knuckle without twisting.
    return loft(name, [(*mark(x, y, z), d, w) for x, y, z, w, d in rows], mat, owner, n, Z)


# The inside of the elbow is in the cuff. A slim wrist emerges from
# the opening at an angle and rests on the raised hip.
limb(
    "Left forearm",
    [
        (166, 268, 47, 19, 21),
        (181, 287, 64, 18, 19),
        (197, 301, 88, 17, 17),
        (209, 315, 99, 15, 16),
        (225, 329, 109, 12, 13),
        (239, 337, 112, 10, 10),
    ],
    1,
    rib,
)
limb(
    "Wrist • ribbing",
    [
        (226, 329, 111, 12, 12),
        (230, 332, 112, 14, 14),
        (235, 336, 113, 15, 15),
        (240, 338, 114, 14, 15),
        (246, 338, 115, 13, 16),
    ],
    [11, 37, 37, 11],
    rib,
)
limb(
    "Glove • hand on hip",
    [
        (236, 337, 113, 11, 13),
        (242, 339, 114, 14, 15),
        (253, 337, 112, 14, 17),
        (263, 331, 108, 17, 17),
        (275, 324, 105, 19, 17),
        (282, 321, 103, 16, 14),
    ],
    [11, 37, 37, 37, 11],
    rib,
)
limb(
    "Thumb • rest",
    [
        (247, 330, 103, 7, 9),
        (259, 321, 93, 7, 9),
        (273, 311, 86, 6, 6),
        (283, 300, 75, 5, 5),
        (293, 298, 67, 4, 4),
    ],
    11,
    rib,
    9,
)


def digit(name, knots, widths, owner):
    rows = []
    for i, w in enumerate(widths):
        pt = curve(knots, i * (len(knots) - 1) / (len(widths) - 1))
        rows.append((*pt, w, w * 1.04))
    cloth = [37] * (len(rows) - 1)
    cloth[0] = cloth[-2] = 11
    return limb(name, rows, cloth, owner, 9)


for i, (y, z, x, tip) in enumerate(
    [(306, 96, 313, 316), (315, 106, 314, 331), (325, 113, 309, 340), (333, 115, 300, 348)]
):
    digit(
        "Glove • curled finger",
        [
            (261, y + 10, z + 3),
            (271, y + 3, z + 5),
            (283, y, z + 6),
            (x - 14, tip - 7, z + 1),
            (x - 4, tip - 1, z - 6),
            (x, tip, z - 9),
        ],
        [4, 5.1, 5.3, 5.1, 4.7, 4.5, 4.3, 4, 3.8, 3.5, 1.3],
        rib,
    )
    seam_path(
        "Glove • stitched knuckle", [(270, y, z + 8), (279, y - 3, z + 10), (287, y - 3, z + 11)], 0.6, 4
    )
seam_path("Glove • cuff seam", [(232, 343, 122), (236, 336, 129), (241, 330, 124), (245, 325, 121)], 1.2, 36)


# Release hand. Give the middle finger the longest reach. The fingertips
# describe a fan in plan and the palm is cupped, with its pad lower
# than the metacarpals and the opposing thumb on the far side.
limb(
    "Forearm",
    [
        (438, 283, -66, 21, 23),
        (447, 259, -59, 22, 22),
        (456, 237, -49, 19, 21),
        (466, 218, -38, 17, 18),
        (478, 198, -27, 13, 14),
        (490, 182, -19, 10.5, 11),
        (501, 169, -16, 10, 10),
    ],
    1,
    wrist,
    18,
)
limb(
    "Cuff • leather binding",
    [
        (493, 178, -18, 11, 11),
        (495, 175, -17, 13, 13),
        (499, 171, -16, 13, 14),
        (502, 168, -15, 14, 14),
        (503, 166, -14, 12, 11),
    ],
    [11, 37, 37, 11],
    wrist,
)
limb(
    "Glove • palm",
    [
        (496, 172, -16, 9, 10),
        (503, 167, -15, 10, 14),
        (510, 162, -15, 12, 17),
        (521, 160, -15, 11, 21),
        (532, 161, -15, 9, 22),
        (540, 161, -15, 8, 19),
        (545, 160, -15, 6, 15),
    ],
    [11, 37, 37, 11, 37, 11],
    palm,
)
digits = []
for i, (name, curve_pts) in enumerate(
    [
        ("Index", [(533, 158, -30), (544, 155, -29), (550, 148, -30), (554, 139, -32), (559, 136, -32)]),
        ("Middle", [(537, 159, -21), (551, 155, -22), (560, 144, -22), (567, 137, -23), (574, 136, -24)]),
        ("Ring", [(536, 161, -11), (550, 158, -10), (563, 149, -11), (575, 146, -9), (583, 148, -8)]),
        ("Little", [(531, 164, -1), (543, 163, 1), (551, 158, 3), (558, 152, 6), (566, 151, 7)]),
    ]
):
    joint = pivot(name, mark(*curve_pts[0]), palm)
    digits.append(joint)
    size = 1 - 0.12 * (i == 3)
    digit(
        "Glove • " + name,
        curve_pts,
        [size * v for v in [4.1, 4.9, 4.6, 4.3, 3.9, 3.7, 3.5, 3.1, 2.1, 1.2]],
        joint,
    )
    if i == 2:
        limb("Band", [(546, 159, -10, 4.85, 4.85), (549, 158, -10, 4.9, 4.9)], 13, joint, 10)
thumb = pivot("Thumb", mark(505, 159, -24), palm)
digit(
    "Glove • thumb",
    [(503, 164, -24), (511, 154, -29), (521, 150, -32), (531, 143, -37), (536, 136, -37)],
    [7, 7.8, 7.4, 6.8, 6, 5.4, 5, 4.4, 3.9, 3, 1.6],
    thumb,
)
seam_path("Glove • seam", [(509, 158, 0), (516, 154, 2), (530, 154, 3), (539, 156, 3)], 0.85, 4, palm)
inset("Glove • inlay", [(510, 154, 1), (516, 150, 0), (528, 151, 3), (534, 155, 4)], 13, palm, 2)

layer = 5


def fold(name, pts, mat, j=bird):
    p = [V(v) * 1.40 + joints[bird][1] for v in pts]
    normal = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
    panel(name, p, mat, j, normal, 0.21)


# Keep the creases sharp. Both roots meet on the common hinge along X,
# and the front and back edges meet along the spine of the paper bird.
for i, s in enumerate((-1, 1)):
    centre = (1, -2, 6 * s)
    keel = (1, -8, 0)
    throat = (-14, -2, 0)
    tip = (14, 1, 0)
    ridge = (1, 11, 0)
    fold("Breast", [throat, centre, ridge], 21 if i else 13)
    fold("Keel", [throat, centre, keel], 17)
    fold("Flank", [ridge, centre, tip], 14)
    fold("Breast • underside", [keel, centre, tip], 13)
    # Valley fold and the two facets of the wing. Even edge-on, a
    # sliver of dark amber separates the gold foil from the sunset.
    lead = (-9, 0.89, 0)
    aft = (10, 0.89, 0)
    end = (16, 26, 29 * s)
    middle = (2, 2, 9 * s)
    elbow = (17, 4, 12 * s)
    fold("Wing • root", [lead, middle, aft], 13, wings[i])
    fold("Wing • foil", [lead, end, middle], 15, wings[i])
    fold("Wing • fold", [middle, end, elbow], 14, wings[i])
    fold("Wing • return", [middle, elbow, aft], 21, wings[i])
    fold("Tail", [(4, 4, 0), (11, -1, 3 * s), (35, 15, 0)], 14)
    fold("Tail • underside", [(11, -1, 3 * s), (14, -1, 0), (35, 15, 0)], 13)
    fold("Neck", [(-11, 0, 0), (-19, 23, 0), (-15, 22, s * 1.6)], 14)
    fold("Neck • inside", [(-11, 0, 0), (-15, 22, s * 1.6), (-3, 4, s * 2)], 21)
    fold("Beak", [(-19, 23, 0), (-15, 22, s * 1.6), (-26, 13, 0)], 15)
    fold("Throat", [(-15, 22, s * 1.6), (-18, 18, 0), (-26, 13, 0)], 17)

# The third shot opens onto a landing pad. A thin warm edge, lit
# seam and painted markings put the boots in contact with the roof.
layer = 6
groups.append(group("07 • Landing pad"))
pad = pivot("Rooftop", (0, -floor_offset, 0))
for i, (name, code) in enumerate(
    (
        ("Deck", "3d314a"),
        ("Joint", "171326"),
        ("Tar", "2b233b"),
        ("Mauve", "48344d"),
        ("Copper", "b36554"),
        ("Sun strip", "ffbc68"),
        ("Skylight", "67516b"),
        ("Shadow", "201b31"),
        ("Contact", "110f23"),
        ("Reflector", "ffe6a4"),
        ("Flare", "f18a5a"),
        ("Night", "24182e"),
    ),
    54,
):
    paints[i] = (name, code)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = tuple((u / 255) ** 2.2 for u in bytes.fromhex(code)) + (1,)
    if mat.node_tree is None:
        mat.use_nodes = True
    mats[i] = mat
    paint_id[mat] = i


def deck(points, coat, y=0):
    pts = [V((x, y - floor_offset, z)) for x, z in points]
    if (pts[1] - pts[0]).cross(pts[2] - pts[0]).y < 0:
        pts.reverse()
    surface("Landing pad", pts, [tuple(range(len(pts)))], [coat], pad)


def slab(left, right, back, front, color, h=0):
    deck([(left, back), (right, back), (right, front), (left, front)], color, h)


def ledge(left, right, top, bottom, z, color):
    points = [
        (x, y - floor_offset, z) for x, y in [(left, bottom), (right, bottom), (right, top), (left, top)]
    ]
    surface("Edge", points, [(0, 1, 2, 3)], [color], pad)


slab(-1600, 1600, -454, 810, 55, -1)
for i in range(-4, 5):
    x = 476 * i - 171
    for j in range(3):
        z = j * 370 - 444
        slab(x, x + 471, z, z + 364, (54, 57, 54, 56)[(i + j) % 4])
        slab(x, x + 470, z, z + 5, 60, 0.35)
        slab(x - 1, x + 4, z, z + 364, 56, 0.48)
        slab(x + 30, x + 82, z + 5, z + 13, 55, 0.52)
        slab(x + 402, x + 436, z + 5, z + 13, 55, 0.52)
    slab(x, x + 472, -473, -399, 56, 28)
    ledge(x, x + 472, 29, -2, -399, 65)
    ledge(x, x + 472, 30, 26, -398, 58)
    ledge(x + 131, x + 346, 22, 12, -398, 55)
    ledge(x + 145, x + 327, 19, 15, -397, 64)
    ledge(x + 163, x + 310, 19, 16, -396, 63)
    slab(x, x + 473, -473, -465, 59, 29)
    for k in range(4):
        offset = x + 237 + 22 * k
        deck([(offset, -347), (offset + 12, -347), (offset + 50, -281), (offset + 38, -281)], 58, 0.88)
slab(-1600, 1600, -380, -367, 58, 0.68)
slab(-1600, 1600, -354, -351, 64, 0.78)
slab(-1600, 1600, 260, 271, 58, 0.78)
slab(-1600, 1600, 242, 246, 64, 0.88)

# Cel cast shadows run away from the setting sun, softened at each sole.
deck([(-55, -27), (9, -14), (-288, 380), (-286, 476), (-563, 720), (-822, 793)], 61, 1.3)
deck([(149, -89), (212, -68), (-132, 440), (-695, 753), (-390, 422)], 61, 1.5)
for u, v, angle in [(-23, 3, 0.092), (188, -78, 0.768)]:
    for size, mat, h in [(1.26, 61, 1.7), (1, 62, 2.1)]:
        pts = []
        for k in range(16):
            a = k * tau / 16
            x = 44 * sin(a) * size
            z = 87 * cos(a) * size + 37
            pts.append((u + x * cos(angle) + z * sin(angle) - 6, v - x * sin(angle) + z * cos(angle) + 2))
        deck(pts, mat, h)

# Animate the shoulder, head and eyes on different beats. Hold each
# pose for three frames at 27 fps. Frame 34 is the first chin lift.
frames = 72


def chin_pitch(i):
    # A strong chin lift and a low camera together foreshorten the face.
    # Key the pitch in degrees independently of shoulder and wrist motion.
    keys = (
        (0, -6),
        (5, -3),
        (11, -8.5),  # Lift on "such".
        (16, -3),  # Dip into "punk".
        (20, -7.2),
        (23, -11),
        (27, -8),
        (35, -13),  # Follow the crane with the eyes leading.
        (41, -12),
        (50, -5),
        (54, -9),
        (64, 1),
        (67, 4),
        (frames, -6),
    )
    for (start, a), (end, b) in pairwise(keys):
        if i <= end:
            return math.radians(a + (b - a) * ease((i - start) / (end - start)))


def acting(i):
    i %= frames
    a = tau * (i - 11) / frames
    phase = tau * i / frames
    release = sin(pi * between((i - 24) / 26, 0, 1)) ** 2
    flick = math.exp(-(((i - 27) / 2.4) ** 2)) - 0.50 * math.exp(-(((i - 23) / 1.8) ** 2))
    address = ease((i - 12) / 6) * (1 - ease((i - 20) / 5))
    # Start turned toward the bird. Lead with the eyes and shoulder.
    wind_up = 1 - ease((i - 1) / 8) + ease((i - 62) / 10)
    down = 1 - ease((i - 3) / 8) + ease((i - 62) / 10)
    lead = ease((i - 1) / 4) * (1 - ease((i - 5) / 6))
    settle = ease((i - 48) / 5) * (1 - ease((i - 58) / 10))
    tense = ease((i - 22) / 4) * ease((33 - i) / 5)
    gather = ease((i - 29) / 7) * ease((49 - i) / 6)
    challenge = ease((i - 3) / 7) * ease((19 - i) / 7)
    spine = rotation(
        0.09 * sin(a) + 0.19 * wind_up - 0.15 * address - 0.43 * release + 0.15 * settle,
        0.033 * sin(a * 2) + 0.089 * wind_up + 0.054 * address + 0.117 * gather,
        -0.027 * sin(a) + 0.044 * wind_up - 0.04 * lead + 0.04 * address + 0.138 * release - 0.043 * settle,
    )
    gaze = rotation(
        0.704
        + 0.106 * sin(a)
        + 0.23 * down
        - 0.15 * lead
        - 0.053 * challenge
        - 0.154 * address
        - 0.78 * release
        - 0.30 * settle
        + 0.147 * tense,
        chin_pitch(i),
        -0.322
        + 0.04 * challenge
        + 0.098 * sin(2 * a)
        + 0.27 * down
        + 0.165 * address
        + 0.39 * release
        - 0.052 * settle,
    )
    return a, phase, release, flick, spine, gaze


# Each tuft has a second control, with a Hook weighted by distance
# from the tie. Both the Blender scene and the vertex shader deform
# the *same* continuous strands. No spring integration runs on the web.
tip = {j: pivot(joints[j][0].name + " • ends", joints[j][1], j) for j in (*hair, fringe)}


def tip_weight(j, vertex):
    if j not in tip:
        return 0
    reach = vertex.co.length / scale
    if j == fringe:
        return ease((reach - 32) / 86)
    if j in (ribbon, stream):
        return ease((reach - 26) / 121)
    return ease((reach - 63) / 195)


for ob, j in parts:
    if j not in tip:
        continue
    group_tip = ob.vertex_groups.new(name="Follow through")
    for v in ob.data.vertices:
        group_tip.add([v.index], tip_weight(j, v), "REPLACE")
    flex = ob.modifiers.new("Follow through", "HOOK")
    flex.object = joints[tip[j]][0]
    flex.vertex_group = group_tip.name
    flex.falloff_type = "NONE"
    flex.matrix_inverse = Matrix.Identity(4)


def wind_motion(k):
    # A wind-loaded spring pulls two guides behind the moving tie.
    # Integrate at 90 Hz, settling into a loop before sampling the keys.
    # Light silk tracks the gusts faster than the lower heavy curls.
    silk = k >= 3
    mass = [1.0, 1.34, 1.55, 0.55, 0.69][k]
    lengths = (80, 166 if silk else 240)
    positions = [V(), V()]
    speeds = [V(), V()]
    out = []
    dt = 1 / 90
    for step in range(-frames * 20, frames * 10):
        f = step / 10
        a, _phase, release, flick, spine, gaze = acting(f)
        anchor = joints[rib][1] + spine @ (
            neck_pivot - joints[rib][1] + gaze @ (tie_socket - joints[head][1])
        )
        start = V((anchor.z, -anchor.y, 0))
        shifts = []
        for m, reach in enumerate(lengths):
            lag = 0.47 * k + 0.74 * m
            gust = 0.064 * sin(3 * a - lag) + 0.047 * cos(5 * a - lag * 1.6) + 0.02 * sin(7 * a - lag)
            lift = gust * (1.55 if silk else 0.89) + 0.14 * release - 0.052 * flick
            wind = 0.098 * sin(2 * a + k * 0.28 - 0.62 * m) + 0.05 * sin(4 * a - lag)
            target = V((wind, -lift, 0))
            if m:
                target = target * 0.63 + shifts[0] * 0.37
            goal = start + reach * target
            if step == -frames * 20:
                positions[m] = goal
            freq = (14 - 6.1 * m) / math.sqrt(mass)
            acceleration = (goal - positions[m]) * freq**2 - speeds[m] * 1.36 * freq
            speeds[m] += acceleration * dt
            positions[m] += speeds[m] * dt
            shifts.append((positions[m] - start) / reach)
        if step >= 0 and step % 10 == 0:
            out.append(shifts)
    return out


responses = [wind_motion(k) for k in range(len(hair))]


def breeze(k, i, m):
    shifts = responses[k]
    # The guides are neutral at the first chin lift (Blender frame 34).
    yaw, roll, _ = shifts[i % frames][m] - shifts[11][m]
    yaw = between(yaw, -0.37, 0.37)
    roll = between(roll, -0.34, 0.34)
    return rotation(yaw, 0, roll) @ hero


for i in range(frames + 1):
    a, phase, release, flick, spine, gaze = acting(i)
    # Reach before she releases the crane. Fold the hand back across her
    # chest on the bank, then turn the palm up and cushion the return.
    show = ease((i - 20) / 5) * ease((32 - i) / 4)
    gather = ease((i - 29) / 9) * ease((49 - i) / 7)
    recover = ease((i - 43) / 6) * ease((59 - i) / 6)
    catch = math.exp(-(((i - 53) / 2.1) ** 2)) - 0.43 * math.exp(-(((i - 49) / 2.6) ** 2))
    for j, (ob, v, parent) in enumerate(joints):
        rot = Matrix.Identity(3)
        delta = V()
        if j == rib:
            rot = spine
            delta.y = 2 * sin(a * 2)
        elif j == head:
            rot = spine.transposed() @ gaze
            delta = neck_pivot - v
        elif j == fringe:
            rot = rotation(0.045 * release, 0.032 * sin(3 * a), 0.031 * sin(3 * a) + 0.069 * release)
        elif j == tip[fringe]:
            sway = 0.063 * sin(3 * a - 0.64) - 0.061 * flick
            rot = rotation(0.031 * sin(a * 2), 0.052 * sin(4 * a), sway + 0.09 * release)
        elif j in hair:
            rot = gaze.transposed() @ breeze(hair.index(j), i, 0)
        elif parent in hair:
            k = hair.index(parent)
            rot = breeze(k, i, 0).transposed() @ breeze(k, i, 1)
        elif j == ears[1]:
            # Hang both drops in world space. As the shoulder rises
            # let the far one swing forward over the lapel.
            slip = ease((i - 43) / 8) * ease((63 - i) / 5)
            rot = gaze.transposed() @ rotation(
                0.19 * sin(2 * a),
                -0.30 - 0.055 * sin(2 * a) - 0.18 * show - 0.26 * slip + 0.15 * release,
                -0.155 + 0.046 * sin(3 * a + j) - 0.15 * slip,
            )
        elif j == ears[0]:
            rot = gaze.transposed() @ rotation(
                0.19 * sin(a * 2),
                0.15 * sin(3 * a + j) - 0.15,
                0.09 * sin(3 * a + j) - 0.09,
            )
        elif j == arm:
            rot = rotation(
                -0.21 * release - 0.095 * gather - 0.09 * show,
                0.083 * flick - 0.05 * gather,
                0.19 * flick + 0.19 * release + 0.041 * sin(a) - 0.105 * gather - 0.13 * catch,
            )
        elif j == wrist:
            rot = rotation(
                -0.14 * sin(a) - 0.23 * gather - 0.08 * show,
                0.045 * sin(a) + 0.29 * gather + 0.095 * show,
                0.061 * sin(a)
                + 0.14 * flick
                - 0.31 * release
                + 0.51 * gather
                + 0.16 * recover
                - 0.12 * catch,
            )
        elif j == palm:
            rot = rotation(
                -0.11 * release - 0.21 * gather,
                -0.19 * flick + 0.09 * sin(a),
                0.31 * flick
                - 0.29 * release
                + 0.07 * sin(a)
                + 0.47 * gather
                + 0.035 * recover
                - 0.12 * catch,
            )
            rot = rot @ rotation(0, 0.88 * show + 0.43 * gather + 0.46 * recover, 0)
        elif j in digits:
            k = digits.index(j)
            splay = (k - 1.5) * (0.13 * show + 0.09 * recover)
            rot = rotation(
                0.038 * (k - 1.5) * flick - splay,
                0,
                (-0.09 + 0.081 * k) * sin(a)
                + (0.20 - 0.099 * k) * flick
                - 0.11 * release
                + (0.28 + 0.13 * k) * gather
                - (0.10 + 0.093 * k) * recover
                + 0.20 * catch,
            )
        elif j == thumb:
            rot = rotation(
                0.055 * sin(phase) + 0.28 * show,
                0.06 + 0.06 * recover,
                flick * 0.25 + 0.1 * sin(phase * 2) - 0.08 * show + 0.16 * gather,
            )
        elif j == bird:
            bpy.context.view_layer.update()
            hand = joints[palm][0].matrix_world
            hold = C.transposed() @ (hand @ (C @ V((37, 21, 9)) * scale)) / scale
            hold.y += 66 + 5 * sin(3 * phase) - floor_offset
            # Throw from her moving palm. The bird makes a banked turn across
            # the skyline. Keep the wings above the eyes on both crossings.
            flight = [
                hold,
                V((205, 730, 51)),
                V((89, 789, 102)),
                V((-35, 796, 147)),
                V((-156, 781, 220)),
                V((-208, 784, 364)),
                V((-139, 798, 476)),
                V((-34, 798, 434)),
                V((66, 794, 268)),
                V((155, 751, 104)),
                V((209, 686, 52)),
                hold,
            ]
            u = 11 * max(0, min(1, (i - 26) / 26))
            at = curve(flight, u)
            turn = [-0.54, -0.27, 0.14, 0.26, 0.56, 1.44, 2.50, 2.93, 3.33, 3.83, 5.08, tau - 0.54]
            yaw = curve([(r, 0, 0) for r in turn], u).x
            delta = at - v
            rise = math.exp(-(((i - 28) / 2.5) ** 2))
            rot = rotation(
                yaw,
                0.13 * cos(3 * phase) + 0.56 * release,
                0.16 * sin(phase * 3) - 0.12 * release - 0.35 * rise,
            )
        elif j in wings:
            rot = rotation(0, (1 if j == wings[0] else -1) * (0.82 * sin(8 * phase) + 0.02), 0)
        if parent is None:
            delta.y += floor_offset
        ob.location = C @ (v - (joints[parent][1] if parent is not None else V()) + delta) * scale
        orient = (C @ rot @ C.transposed()).to_quaternion()
        if orient.dot(ob.rotation_quaternion) < 0:
            orient.negate()
        ob.rotation_quaternion = orient
        for prop in ("location", "rotation_quaternion"):
            ob.keyframe_insert(data_path=prop, frame=i * 3 + 1)


# Export the same held mouth shapes seen on the Blender timeline.
yura_studio.hold_on_threes()
scene.frame_set(1)
scene.world = bpy.data.worlds.new("Softbox")
scene.world.color = (0.55, 0.55, 0.55)
studio = group("08 • Studio")


def aim(ob, at):
    ob.rotation_euler = (C @ V(at) * scale - ob.location).to_track_quat("-Z", "Y").to_euler()


for p, w in [((-320, 1240, 650), 110), ((500, 890, -300), 160)]:
    lamp = bpy.data.lights.new("Softbox", "AREA")
    lamp.energy = w
    lamp.size = 2.3
    o = bpy.data.objects.new("Softbox", lamp)
    studio.objects.link(o)
    o.location = C @ (V(p) + Y * floor_offset) * scale
    aim(o, (0, 530 + floor_offset, 0))
cam = bpy.data.objects.new("Portrait", bpy.data.cameras.new("Portrait"))
studio.objects.link(cam)
scene.camera = cam
cam.data.type = "ORTHO"


def camera(angle, y, w, elev=0):
    y += floor_offset
    cam.location = (
        C @ V((1250 * sin(angle) * cos(elev), y + 1250 * sin(elev), 1250 * cos(angle) * cos(elev))) * scale
    )
    aim(cam, (0, y, 0))
    cam.data.ortho_scale = w * scale


camera(0, 598, 876)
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
if os.getenv("CHECK_YURA"):
    scene.frame_set(34)
    groups[layer].hide_render = True
    folder = Path(os.environ["CHECK_YURA"])
    folder.mkdir(exist_ok=True, parents=True)
    scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 420
    scene.render.resolution_y = 510
    clay = bpy.data.materials.new("Clay")
    clay.diffuse_color = (0.315, 0.286, 0.337, 1)
    if clay.node_tree is None:
        clay.use_nodes = True
    clay_bs = next(n for n in clay.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    clay_bs.inputs["Base Color"].default_value = clay.diffuse_color
    clay_bs.inputs["Roughness"].default_value = 0.82
    for mode in ("colour", "clay"):
        scene.view_layers[0].material_override = clay if mode == "clay" else None
        for i in range(10):
            camera(i * pi / 4, 265, 1094 if i < 8 else 946, 0 if i < 8 else (1 if i == 8 else -1) * 1.48)
            scene.render.filepath = str(folder / f"{mode}{i}.png")
            bpy.ops.render.render(write_still=True)
        camera(-0.035, 666, 246)
        scene.render.filepath = str(folder / f"{mode}detail.png")
        bpy.ops.render.render(write_still=True)

    scene.view_layers[0].material_override = None
    groups[layer].hide_render = False
    scene.render.resolution_x = 960
    scene.render.resolution_y = 600
    scene.render.filepath = "//"
# One small RGB texture holds the rig and face keys. Geometry goes
# into interleaved attributes so the GPU can reuse transformed vertices.
W = 1024


def unit(u):
    return min(255, max(0, round(255 * u)))


def pack(v):
    return bytes(unit(x * 0.5 + 0.5) for x in v)


def split(v):
    q = [min(65535, max(0, round(65535 * (0.5 + 0.25 * x)))) for x in v]
    return bytes(x >> 8 for x in q), bytes(x & 255 for x in q)


def portrait_paint(mat):
    return mat == 0 or 23 <= mat <= 29 or 50 <= mat <= 53


def portrait_direction(bind):
    # Widen the band of light over the cheekbone, tuck it back under the
    # cheek, then turn the normal around the much smaller chin. Keep the
    # slopes almost linear across the moving mouth and the painted eyes.
    x, y = bind.x, bind.y - 674
    cheek = math.exp(-(((y + 9.6) / 7.6) ** 2))
    temple = ease((abs(x) - 11) / 17)
    hollow = ease((-y - 10) / 13)
    chin = ease((-y - 33) / 12)
    dx = x * (0.0185 + 0.006 * temple - 0.0045 * cheek + 0.002 * hollow + 0.018 * chin)
    dy = 0.005 * (y + 1) + 0.027 * cheek + 0.014 * hollow + 0.105 * chin - 0.061 * ease((-y - 42) / 6)
    return V((dx, dy, 1))


def hemisphere(count):
    for i in range(count):
        r = math.sqrt((i + 0.5) / count)
        angle = i * 2.39996323
        yield V((r * cos(angle), r * sin(angle), math.sqrt(1 - r * r)))


# Measure local visibility on the dressed model. A cosine-weighted
# hemisphere darkens overlapping folds without painting in a key light.
# The separate back-light visibility masks the bright sunset rim.
def bake_visibility():
    scene.frame_set(34)
    points, triangles, locks = [], [], []
    for ob, j in parts:
        if j in (bird, *wings, pad) or ob.name.startswith("Stitch"):
            continue
        start = len(points)
        points.extend(ob.matrix_world @ v.co / scale for v in ob.data.vertices)
        ob.data.calc_loop_triangles()
        faces = [tuple(k + start for k in t.vertices) for t in ob.data.loop_triangles]
        triangles.extend(faces)
        if groups[1] in ob.users_collection:
            locks.extend(faces)
    bvh = BVHTree.FromPolygons(points, triangles, all_triangles=True)
    rays = list(hemisphere(24))
    sun = C @ V((0.87, 0.31, -0.5)).normalized()

    # Treat skin, eyeliner, cheek paint and lips as one surface. Looking
    # only at the hair keeps a decal from casting a shadow on its own face.
    hair_tree = BVHTree.FromPolygons(points, locks, all_triangles=True)
    head_frame = joints[head][0].matrix_world.to_3x3() @ C
    sky = [head_frame @ ray for ray in hemisphere(120)]

    def hair_light(p):
        covered = 0.0
        for ray in sky:
            distance = hair_tree.ray_cast(p, ray, 28)[3]
            if distance is not None:
                covered += 1 - distance / 28
        return 1 - covered / len(sky)

    # The makeup is lifted slightly off the skin. Project the same soft
    # shadow through it so the border of each patch disappears.
    face = next(ob for ob, j in parts if j == head and mats[0].name in ob.data.materials)
    skin = [v.co for v in face.data.vertices]
    facets = [tuple(t.vertices) for t in face.data.loop_triangles]
    surface = BVHTree.FromPolygons(skin, facets, all_triangles=True)
    values = [V((hair_light(face.matrix_world @ p / scale), 0, 0)) for p in skin]

    def makeup_light(p):
        point, _, index, _ = surface.find_nearest(p)
        i, j, k = facets[index]
        return barycentric_transform(point, skin[i], skin[j], skin[k], values[i], values[j], values[k]).x

    def sample(p, n):
        at = p + n * 0.52
        frame = Z.rotation_difference(n)
        covered = 0.0
        for ray in rays:
            distance = bvh.ray_cast(at, frame @ ray, 24)[3]
            if distance is not None:
                covered += 1 - distance / 24
        bright = bvh.ray_cast(at, sun, 98)[0] is None
        return 1 - covered / len(rays), float(bright)

    light = {}
    for ob, j in parts:
        basis = ob.matrix_world.to_3x3()
        material = paint_id[ob.data.materials[0]]
        for v in ob.data.vertices:
            if ob == face:
                light[ob, v.index] = (values[v.index].x, 1)
            elif material in (23, 24, 25, 26, 28, 29):
                light[ob, v.index] = (makeup_light(v.co), 1)
            elif material == 27:
                light[ob, v.index] = (hair_light(ob.matrix_world @ v.co / scale), 1)
            elif j in (bird, *wings) or v.normal.length < 0.05:
                light[ob, v.index] = (1, 1)
            else:
                light[ob, v.index] = sample(ob.matrix_world @ v.co / scale, (basis @ v.normal).normalized())
    return light


visibility = bake_visibility()

scene.frame_set(1)
geometry = yura_mesh.Geometry()
low_angle = {}
custom = {}
for ob, j in parts:
    me = ob.data
    normals = [(0, 0, 0)] * len(me.loops)
    widths = [0.0] * len(me.vertices)
    colours = [(1, 1, 1, 1)] * len(me.vertices)
    contour = me.attributes.get("Jaw contour")
    lip_arc = me.attributes.get("Lip arc")
    relief = [0.0] * len(me.loops) if contour or lip_arc or ob in blinks else None
    custom[ob] = normals, widths, colours, relief
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        mat = paint_id[me.materials[tri.material_index]]
        if tri.area < 1e-12:
            continue
        for loop_index in tri.loops:
            vert = me.vertices[me.loops[loop_index].vertex_index]
            pos = C.transposed() @ vert.co / scale
            bind = pos + joints[j][1]
            raw = C.transposed() @ tri.normal
            hull = C.transposed() @ vert.normal
            clean = hull.copy()
            portrait_ink = portrait_paint(mat)
            if portrait_ink:
                # Store both slopes at 16 bits. Interpolating rounded 8-bit normals
                # made the hard shadow wobble across the cheek in the close-up.
                cheek_normal = portrait_direction(bind)
                clean = cheek_normal.normalized()
            elif j in (head, fringe) and mat in (3, 4, 5, 16):
                cap = (bind - V((0, 681, 0))).normalized()
                clean = (cap * 0.79 + hull * 0.21).normalized()
            elif j in (tail, mane, lining):
                clean = (hull * 0.55 + V((0, 0.3, 0.5))).normalized()
            elif ob.name.startswith("Pressure suit"):
                # Flow over the chest as one broad plane, controlling
                # how quickly the shadow breaks around the side seam.
                plane = V(((bind.x - 38) * 0.011, (bind.y - 555) * 0.016, 1)).normalized()
                clean = (plane * 0.64 + hull * 0.36).normalized()
            elif j in (bird, *wings):
                clean = raw
            u, v = 0, 0
            if me.uv_layers.active:
                u, v = me.uv_layers.active.data[loop_index].uv
                v = 1 - v
            ambient, rim = visibility[ob, vert.index]
            weight = 1.0
            if mat in (13, 14, 15, 21, 36, 37):
                weight = 0.6
            if mat == 0:
                # The skin has no texture. Carry the signed distance from
                # Blender's jaw contour in its unused 16-bit U coordinate.
                u = 0.5 + contour.data[vert.index].value / 256
                weight = 0.27 if bind.z > 40 else 0.65
            if mat in (3, 5, 16):
                progress = vert.index / len(me.vertices)
                weight = 0.82 * min(1, (1 - progress) * 5.5)
                if ob.name.startswith(("Fine", "Cheek", "Loose", "Temple • tip")):
                    weight *= 0.53
            if j in (stream, ribbon):
                weight = 0.39
            if j in (bird, *wings):
                weight = 0.52
            if mat == 24:
                weight = 0.53
            elif 23 <= mat <= 29 or mat >= 50 or ob.name.startswith("Stitch"):
                weight = 0
            if relief is not None:
                strength = 0.0
                if mat == 0 and bind.z > 38:
                    # Fade out before the top edge of the moving lip patch.
                    strength = ease((6 - abs(bind.x)) / 3) * ease((13 - abs(bind.y - 662)) / 7)
                    strength *= ease((bind.y - 654) / 3)
                elif mat == 23:
                    strength = 0.42
                elif mat == 28:
                    strength = 0.78
                elif mat == 24:
                    rail = lip_arc.data[loop_index].value * 16
                    strength = ease(rail / 3) * ease((14 - rail) / 2) * ease((10 - abs(bind.x)) / 5)
                relief[loop_index] = strength
            normals[loop_index] = C @ clean
            widths[vert.index] = weight
            # The Blender preview stores the contact tint alongside the
            # hand-shaped lighting normals on the original editable mesh.
            if portrait_ink:
                cheek = math.exp(-(((abs(bind.x) - 18) / 16) ** 2) - ((bind.y - 666) / 9) ** 2)
                shadow = 1 - ambient
                shade = (
                    (1 - 0.61 * shadow) ** 2,
                    (1 - 0.83 * shadow) ** 2 * (1 - 0.21 * cheek),
                    (1 - 0.77 * shadow) ** 2 * (1 - 0.12 * cheek),
                    1,
                )
                if mat == 24:
                    rail = lip_arc.data[loop_index].value * 16
                    lip_tint = ease((5 - abs(bind.x)) / 3.8) * ease(1 - abs(rail - 14))
                    shade = (
                        shade[0] * (1 - 0.36 * lip_tint),
                        shade[1] * (1 - 0.69 * lip_tint),
                        shade[2] * (1 - 0.72 * lip_tint),
                        1,
                    )
            elif mat in (6, 15, 38) or ob.name.startswith("Stitch") or j in (bird, *wings, pad):
                shade = (1, 1, 1, 1)
            elif mat == 1 and j == rib and bind.y > 581:
                # Paint the transition into the jaw shadow on the neck.
                # The player moves the hard edge with the key light.
                cut = bind.y - 645.3 + 0.64 * (bind.x + 2.5) + 0.17 * (bind.z + 17)
                contact = ease((cut + 2.7) / 16)
                shade = (0.93 - 0.89 * contact, 0.78 - 0.76 * contact, 0.73 - 0.70 * contact, 1)
            else:
                r = min(1, max(0, (ambient - 0.06) / 0.91))
                t = r * r * (3 - 2 * r)
                shade = (0.09 + 0.98 * t, 0.055 + 0.98 * t, 0.11 + 0.94 * t, 1)
            colours[vert.index] = shade
            u, v = round(u * 65535), round(v * 65535)
            high, low = split(pos / (1200 if j == pad else 400))
            if ob in blinks:
                # The eyelids are rigid in head space. Three spare bytes
                # (tip index, weight and backlight) hold the blink delta.
                offset = C.transposed() @ (blinks[ob].data[vert.index].co - vert.co) / scale
                if max(map(abs, offset)) > 127 / 16:
                    raise ValueError(f"Blink offset outside its packed range at {ob.name}: {offset}")
                bend = tuple(round(128 + 16 * d) for d in offset.xy)
                rim = (128 + 16 * offset.z) / 255
            elif ob == lips:
                rail = lip_index.get(vert.index, 65535)
                bend = (rail % 256, rail // 256)
                # The lips have no sunset backlight. Carry the distance
                # along the cross-section for the gloss and contact shade.
                rim = lip_arc.data[loop_index].value
            else:
                bend = (tip.get(j, 0), unit(tip_weight(j, vert)))
            if portrait_ink:
                hi, lo = split(cheek_normal.xy)
                direction = (*hi, lo[0])
                extra = lo[1]  # unused fourth byte of the weight attribute
            else:
                direction, extra = pack(clean), 0
            index = geometry.add(
                bytes(
                    (
                        *high,
                        mat,
                        *low,
                        j,
                        *direction,
                        unit(ambient),
                        *pack(hull),
                        unit(rim),
                        u >> 8,
                        v >> 8,
                        u & 255,
                        v & 255,
                        unit(weight),
                        *bend,
                        extra,
                    )
                )
            )
            if ob in correctives and index not in low_angle:
                delta = correctives[ob].data[vert.index].co - vert.co
                low_angle[index] = C.transposed() @ delta / scale


# Four high bytes and four low bytes per transform column group,
# then the evaluated lips. The last 128 columns hold one corrective
# shared across all poses. A final row stores the palette.
corrective_start = W - 128
if (
    8 * len(joints) > yura_mesh.LIP_START
    or yura_mesh.LIP_START + 8 * math.ceil(len(lip_index) / 4) > corrective_start
    or max(low_angle) >= 64 * frames
):
    raise ValueError("Yura's transforms, lips or corrective exceed the animation texture")
rig = np.zeros((frames + 1, W, 3), dtype=np.uint8)


def put(x, y, b):
    rig[y, x] = tuple(b)


for i in range(frames):
    scene.frame_set(i * 3 + 1)
    for j, (ob, _, _) in enumerate(joints):
        world = ob.matrix_world
        basis = C.transposed() @ world.to_3x3() @ C
        offset = (C.transposed() @ world.translation / scale - V((0, 400 + floor_offset, 0))) / 400
        for k, col in enumerate([*basis.col, offset]):
            hi, lo = split(col)
            put(j * 8 + k, i, hi)
            put(j * 8 + k + 4, i, lo)
    evaluated = lips.evaluated_get(bpy.context.evaluated_depsgraph_get())
    for k, q in lip_index.items():
        vertex = evaluated.data.vertices[k]
        index = yura_mesh.LIP_START + q // 4 * 8 + q % 4
        hi, lo = split(C.transposed() @ vertex.co / scale / 400)
        put(index, i, hi)
        put(index + 4, i, lo)
# MODEL uses the same vertex index for colour and ink. Give this small
# displacement a range of ±8 sheet units, a hundredth of the pose range.
for index, offset in low_angle.items():
    if max(map(abs, offset)) > 8:
        raise ValueError("Low-angle shape exceeds the encoded displacement range")
    row, slot = divmod(index, 64)
    x = corrective_start + slot // 4 * 8 + slot % 4
    hi, lo = split(offset / 4)
    put(x, row, hi)
    put(x + 4, row, lo)
for i, (_, c) in paints.items():
    put(i, -1, bytes.fromhex(c))


geometry.export(root / "src/engine/art/meshes", rig, head, root / "src/demos/anime_3d.goose")


# Add the eyelid keys before the studio holds all channels on threes.
for key in blinks.values():
    for frame in range(frames + 1):
        key.value = yura_studio.blink(frame)
        key.keyframe_insert(data_path="value", frame=1 + frame * 3)

# Build the native preview only after exporting the original surfaces.
yura_studio.setup(
    scene, cam, mats, parts, custom, root / "public/art/bg/yura-city.webp", C, scale, floor_offset
)
# Match the nose accents that only exist in the Cycles preview.
for ob in groups[0].objects:
    if ob.name.startswith("Nose •"):
        correctives[ob] = low_angle_key(ob)
yura_studio.drive_portrait(joints[head][0], cam, correctives.values())
scene.frame_set(34)
bpy.ops.wm.save_as_mainfile(filepath=str(root / "art-source/yura/Yura.blend"), compress=True)
