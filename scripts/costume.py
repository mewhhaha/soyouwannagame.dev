"""Extend the rigged fighter's vertex stream with fitted clothing and shoes."""

import re
from math import ceil, cos, hypot, pi, sin
from pathlib import Path

from PIL import Image

# Seven RGB bands store positions, three sets of normals, two bone weights and material/UV.
base = Image.open("art-source/meshes/fighter-base.png")
columns = [[base.getpixel((i % 512, i // 512 + j * 50))[:3] for j in range(7)] for i in range(25476)]


def sub(a, b):
    return [u - v for u, v in zip(a, b)]


def normal(v):
    return tuple(round(127.5 * (1 + x / max(1e-8, hypot(*v)))) for x in v)


def face(a, b, c, mat, bone):
    x, y, z = sub(b, a)
    i, j, k = sub(c, a)
    n = normal((y * k - z * j, z * i - x * k, x * j - y * i))
    for p in (a, b, c):
        q = [round((u + 3) * 65535 / 6) for u in p]
        columns.append([[v // 256 for v in q], [v % 256 for v in q], n, n, n, (bone, bone, 255), (mat, 0, 0)])


def quad(a, b, c, d, mat, bone):
    face(a, b, c, mat, bone)
    face(a, c, d, mat, bone)


def lathe(path, bone, steps=12):
    # Horizontal sections in bind space. Wind outwards from ankle to cuff.
    prev = None
    for x, y, z, w, d, mat in path:
        row = [(x + w * cos(j * 2 * pi / steps), y, z + d * sin(j * 2 * pi / steps)) for j in range(steps)]
        if prev:
            for j in range(steps):
                quad(prev[j - 1], row[j - 1], row[j], prev[j], mat, bone)
        prev = row


for s, b in [(-1, 12), (1, 13)]:
    lathe(
        [
            (s * 0.42, -1.15, 0.06, 0.001, 0.001, 3),
            (s * 0.42, -1.15, 0.06, 0.146, 0.204, 3),
            (s * 0.42, -1.105, 0.06, 0.149, 0.206, 3),
            (s * 0.42, -1.088, 0.06, 0.151, 0.208, 8),
            (s * 0.418, -1.04, 0.063, 0.144, 0.202, 10),
            (s * 0.38, -0.992, 0.025, 0.129, 0.15, 5),
            (s * 0.36, -0.94, 0.0, 0.118, 0.123, 10),
            (s * 0.35, -0.92, 0.0, 0.12, 0.124, 8),
            (s * 0.34, -0.88, 0, 0.115, 0.118, 5),
            (s * 0.30, -0.69, 0.035, 0.126, 0.133, 5),
            (s * 0.30, -0.66, 0.035, 0.141, 0.15, 8),
            (s * 0.29, -0.62, 0.035, 0.14, 0.151, 5),
            (s * 0.29, -0.60, 0.035, 0.085, 0.081, 3),
        ],
        b,
    )
    lathe(
        [
            (s * 0.27, -0.55, 0.14, 0.024, 0.016, 8),
            (s * 0.27, -0.49, 0.14, 0.114, 0.068, 8),
            (s * 0.27, -0.40, 0.14, 0.092, 0.058, 5),
            (s * 0.27, -0.366, 0.14, 0.02, 0.02, 5),
        ],
        b,
        6,
    )
    # Layered sleeves at the shoulder and wrist.
    for joint, rows in [
        (
            8 if s > 0 else 10,
            [
                (0.49, 0.08, 5),
                (0.53, 0.135, 8),
                (0.55, 0.135, 3),
                (0.64, 0.153, 2),
                (0.68, 0.162, 8),
                (0.75, 0.153, 2),
                (0.82, 0.10, 2),
                (0.84, 0.01, 8),
            ],
        ),
        (
            9 if s > 0 else 11,
            [
                (-0.095, 0.035, 3),
                (-0.068, 0.096, 3),
                (-0.01, 0.103, 10),
                (0.036, 0.105, 3),
                (0.066, 0.099, 8),
                (0.10, 0.09, 5),
            ],
        ),
    ]:
        lathe([(s * 0.34, y, 0, r, r, m) for y, r, m in rows], joint)

    # Broad split coat panels, with a raised facing, hem and gold border.
    def panel(u, v, s=s):
        return (
            s * (0.12 + 0.128 * u + v * (0.18 + 0.31 * u)),
            0.12 - v * (0.95 - 0.17 * u),
            -0.087 - 0.29 * v + 0.13 * u + 0.058 * sin(pi * u),
        )

    for y, Y, mat in [(0, 0.72, 2), (0.72, 0.74, 8), (0.74, 0.87, 2), (0.87, 0.94, 8), (0.94, 1, 3)]:
        for x, X in [(0, 0.16), (0.16, 0.54), (0.54, 0.91), (0.91, 1)]:
            p = [panel(x, y), panel(X, y), panel(X, Y), panel(x, Y)]
            for q in [p, p[::-1]]:
                quad(*q, 8 if x == 0.91 else mat, 6 if s < 0 else 7)
    # Swept temple locks sit alongside the cheeks.
    for k in range(3):
        lathe(
            [
                (s * (0.205 + 0.047 * k), 0.86 + 0.069 * k, -0.05 * k, 0.002, 0.001, 1),
                (s * (0.166 + 0.024 * k), 1.037, -0.054 * k + 0.04, 0.05, 0.058, 1),
                (s * 0.13, 1.215, -0.04 * k + 0.05, 0.084, 0.093, 1),
                (s * 0.04, 1.32, -0.04 * k, 0.026, 0.016, 1),
            ],
            2,
            6,
        )
lathe(
    [
        (0, 0.724, 0, 0.206, 0.164, 9),
        (0, 0.81, 0.005, 0.235, 0.19, 9),
        (0, 0.832, 0.01, 0.238, 0.19, 8),
        (0, 0.87, 0, 0.223, 0.182, 9),
        (0, 0.88, 0, 0.135, 0.12, 9),
    ],
    1,
)
for x in (-0.128, 0.128):
    for y in (0.22, 0.32, 0.42):
        lathe(
            [
                (x, y, 0.176, 0.01, 0.012, 8),
                (x, y + 0.016, 0.182, 0.025, 0.027, 8),
                (x, y + 0.04, 0.178, 0.007, 0.01, 8),
            ],
            1,
            6,
        )
rows = ceil(len(columns) / 512)
out = Image.new("RGB", (512, rows * 7))
for i, v in enumerate(columns):
    for j, c in enumerate(v):
        out.putpixel((i % 512, i // 512 + j * rows), tuple(c))
out.save("public/art/blender/anime-fighter-mesh.png")
source = Path("src/demos/anime_3d.goose")
code = source.read_text()
for key, value in [("MESH_H", rows * 7), ("NUM_VERTS", len(columns))]:
    code = re.sub(rf"let {key} = \d+;", f"let {key} = {value};", code)
source.write_text(code)
print(len(columns) // 3, "triangles")
