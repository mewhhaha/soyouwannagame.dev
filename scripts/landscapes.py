"""Rebuild the two triangle atlases from the repository root with Python 3 and Pillow.

Each column of three texels holds the high and low bytes of XYZ and an sRGB
albedo. XZ are signed in 1/128 units, Y in 1/32 units with four material bits.
PNG is lossless and uses the same on-demand upload path as other lesson art.
"""

import re
from math import cos, hypot, pi, sin, sqrt, tau
from pathlib import Path
from random import Random

from PIL import Image

rng = Random()
u = rng.uniform
pick = rng.choice
vertices = []
origin = (0, 0, 0)
rotation = 0


def place(x=0, y=0, z=0, yaw=0):
    global origin, rotation
    origin, rotation = (x, y, z), yaw


def vertex(p, color, mat):
    x, y, z = p
    c, s = cos(rotation), sin(rotation)
    x, y, z = origin[0] + c * x - s * z, origin[1] + y, origin[2] + s * x + c * z
    assert -256 <= x < 256 and -32 <= y < 96 and -256 <= z < 256
    vertices.append(
        (round(x * 128) + 32768, round((y + 32) * 32) + mat * 4096, round(z * 128) + 32768, color)
    )


def tri(a, b, c, color, mat=0):
    for p in (a, b, c):
        vertex(p, color, mat)


def quad(a, b, c, d, color, mat=0):
    tri(a, b, c, color, mat)
    tri(a, c, d, color, mat)


def tint(color, scale):
    return tuple(min(255, int(k * scale)) for k in color)


def box(x, y, z, w, h, d, color, mat=0):
    """Prism with the origin at the centre of its base."""
    a, b = [], []
    for dx, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        a.append((x + w * dx / 2, y, z + d * dz / 2))
        b.append((x + w * dx / 2, y + h, z + d * dz / 2))
    for j in range(4):
        quad(a[j - 1], a[j], b[j], b[j - 1], color, mat)
    quad(*b, color, mat)
    quad(*a, color, mat)


def tube(a, b, r, color, mat=0, n=7, end=None, caps=True):
    """Tapered round stock, with optional caps."""
    x, y, z = (q - p for p, q in zip(a, b))
    l = sqrt(x * x + y * y + z * z)
    x, y, z = x / l, y / l, z / l
    h = hypot(x, z)
    i, k = (z / h, -x / h) if h else (1, 0)

    def ring(p, radius):
        for j in range(n):
            t = j * tau / n
            c, s = radius * cos(t), radius * sin(t)
            yield (p[0] + i * c + k * y * s, p[1] + h * s, p[2] + k * c - i * y * s)

    A, B = list(ring(a, r)), list(ring(b, r if end is None else end))
    for j in range(n):
        tri(A[j - 1], A[j], B[j], color, mat)
        if end != 0:
            tri(A[j - 1], B[j], B[j - 1], color, mat)
        if caps:
            tri(a, A[j - 1], A[j], color, mat)
            if end != 0:
                tri(b, B[j - 1], B[j], color, mat)


def cylinder(x, y, z, r, h, color, mat=0, n=12, end=None):
    tube((x, y, z), (x, y + h, z), r, color, mat, n, end)


def lump(x, y, z, w, h, d, color, mat=0, n=7, jitter=0.16):
    """Two offset rings and two poles. Angular chipped stone or foliage."""
    a, b = [], []
    for j in range(n):
        t = j * tau / n
        for ring, dy in ((a, -0.43), (b, 0.52)):
            t += 0.24
            r = u(0.76 - jitter, 0.89 + jitter)
            ring.append((x + w * r * cos(t), y + h * (dy + u(-jitter, jitter)), z + d * r * sin(t)))
    for j in range(n):
        tri((x, y - h, z), a[j - 1], a[j], color, mat)
        quad(a[j - 1], a[j], b[j], b[j - 1], color, mat)
        tri((x, y + h, z), b[j - 1], b[j], color, mat)


def write_mesh(name):
    height = (len(vertices) + 2047) // 2048
    stride = 2048 * height * 3
    data = bytearray(stride * 3)
    for i, (x, y, z, c) in enumerate(vertices):
        j = i * 3
        data[j : j + 3] = bytes((x >> 8, y >> 8, z >> 8))
        data[stride + j : stride + j + 3] = bytes((x & 255, y & 255, z & 255))
        data[2 * stride + j : 2 * stride + j + 3] = bytes(c)
    path = Path("public/art/meshes") / (name + ".png")
    Image.frombytes("RGB", (2048, height * 3), bytes(data)).save(path)
    print(name, len(vertices) // 3, "triangles", path.stat().st_size, "bytes")
    vertices.clear()
    place()
    return height


def save(name, demo, groups):
    groups["MESH_ROWS"] = write_mesh(name)
    source = Path("src/demos") / (demo + ".goose")
    text = source.read_text()
    for key, value in groups.items():
        text = re.sub(rf"let {key} = [0-9]+;", f"let {key} = {value};", text)
    source.write_text(text)


# Winter settlement. Material 1 emits light, 2 is the hot core, 3 is snow that
# builds up and melts, 4 is bare metal and 7 is ice. On a worker, 5/6 are the
# legs, 8/9 the arms, 10 the lantern, 11 the pack and 12 the dyed coat.
iron = (50, 52, 61)
dark = (28, 29, 36)
bronze = (150, 86, 50)
warm = (255, 157, 49)
snow = (216, 233, 246)
wood = (100, 70, 53)
HALLS = [0, 60, 120, 240, 300]  # degrees round the generator, 180 faces the camera
SITES = [30, 90, 150, 210, 270, 330]


def polar(r, a):
    return sin(a) * r, -cos(a) * r


def hoop(y, r, thick, color, mat=4, n=24):
    for j in range(n):
        (x0, z0), (x1, z1) = polar(r, j * tau / n), polar(r, (j + 1) * tau / n)
        tube((x0, y, z0), (x1, y, z1), thick, color, mat, 5, caps=False)


def furnace():
    # A boiler drum with fire doors, a caged glowing core, and an open crown.
    for y, h, r, top, color, mat in [
        (0, 0.7, 11, 10.7, dark, 4),
        (0.7, 0.7, 10, 9.7, iron, 4),
        (1.4, 7.4, 8, 7.2, iron, 4),
        (8.8, 0.7, 8.6, 8.6, bronze, 4),
        (9.5, 1.3, 6.2, 5.2, dark, 4),
        (10.8, 9.4, 3.7, 3.4, warm, 2),
        (20.2, 1.1, 4.6, 6, iron, 4),
        (21.3, 2.2, 6, 7.2, dark, 4),
        (23.5, 0.6, 7.6, 7.6, bronze, 4),
    ]:
        cylinder(0, y, 0, r, h, color, mat, 24, top)
    cylinder(0, 24.05, 0, 6.2, 0.12, warm, 2, 24)
    for y in (12.6, 15.4, 18.2):
        hoop(y, 4.9, 0.3, bronze)
    hoop(5.2, 7.85, 0.26, bronze)
    # The gantry: deck, rail and brackets.
    for j in range(24):
        a, b = j * tau / 24, (j + 1) * tau / 24
        (x0, z0), (x1, z1), (x2, z2), (x3, z3) = polar(8.4, a), polar(8.4, b), polar(10.6, b), polar(10.6, a)
        quad((x0, 9.45, z0), (x1, 9.45, z1), (x2, 9.45, z2), (x3, 9.45, z3), (72, 60, 54), 4)
        tube((x3, 9.4, z3), (x3, 11, z3), 0.09, iron, 4, 4, caps=False)
        tube((x3, 9.4, z3), (x0, 7.2, z0), 0.16, iron, 4, 4, caps=False)
    for y in (10.2, 11):
        hoop(y, 10.6, 0.09, iron)
    hoop(9.4, 10.6, 0.2, bronze)
    for i in range(24):
        a = i * tau / 24
        place(0, 0, 0, a)
        # Local -Z points outward.
        tube((0, 1.4, -8.2), (0, 8.8, -7.4), 0.33, dark, 4, 5)
        tube((0, 10.6, -5.3), (0, 20.6, -4.9), 0.24, iron, 4, 5)
        tube((0, 21.3, -6.2), (0, 25.4, -7.9), 0.3, iron, 4, 5, 0.12)
        if i % 3 == 0:
            place(0, 0, 0, a + tau / 48)
            box(0, 1.8, -7.95, 1.6, 2.5, 0.7, dark, 4)
            box(0, 2, -8.3, 1.05, 1.9, 0.2, warm, 2)
            box(0, 6, -7.6, 0.8, 1.2, 0.5, warm, 2)
        if i % 6 == 3:
            # Truss legs carry the crown. A flue runs up beside each one.
            for k in (-1, 1):
                tube((k * 1.7, 0, -14.5), (k * 0.8, 21, -6), 0.42, iron, 4, 6)
            for j in range(6):
                t, u1 = j / 6, (j + 1) / 6
                p = [(k * (1.7 - 0.9 * q), 21 * q, -14.5 + 8.5 * q) for k, q in ((-1, t), (1, u1), (1, t))]
                tube(p[0], p[1], 0.17, bronze, 4, 4, caps=False)
                tube(p[0], p[2], 0.17, bronze, 4, 4, caps=False)
            box(0, 0, -14.5, 5, 1, 2, dark, 4)
        if i % 6 == 0:
            h = 15 + 2 * (i % 4)
            cylinder(0, 0.7, -9.2, 1.15, h, iron, 4, 10, 0.9)
            for y in (4, 8, 12, h - 0.6):
                cylinder(0, y, -9.2, 1.3, 0.45, bronze, 4, 10)
            tube((0, 13, -9.2), (0, 13, -4.6), 0.6, iron, 4, 8)
        if i % 3 == 1:
            cylinder(0, 0, -17, 0.17, 4.6, iron, 4, 6)
            cylinder(0, 4.5, -17, 0.42, 1, warm, 1, 6)
            cylinder(0, 5.5, -17, 0.62, 0.6, dark, 4, 6, 0)
    place()


def roof(x, y, z, w, d, rise, col, mat=3):
    a, b = z + d / 2, z - d / 2
    for sign in (-1, 1):
        edge = x + sign * w / 2
        quad((edge, y, a), (edge, y, b), (x, y + rise, b), (x, y + rise, a), col, mat)
        # A thick white lip where the snow overhangs the gutter.
        out = edge + sign * 0.16
        quad((edge, y + 0.1, a), (edge, y + 0.1, b), (out, y - 0.42, b), (out, y - 0.42, a), col, mat)
        quad((out, y - 0.42, a), (out, y - 0.42, b), (x, y - 0.3, b), (x, y - 0.3, a), iron)
    for edge in (a, b):
        tri((x - w / 2, y, edge), (x + w / 2, y, edge), (x, y + rise, edge), wood)


def mill(w, h, detail, stacks):
    col = pick([wood, (87, 68, 60), (71, 69, 65), (80, 76, 77)])
    box(0, 0, 0, w, h, 9, col)
    box(0, h - 1, 0, w + 0.55, 0.6, 9.5, iron, 4)
    for i in (-1, 1):
        x = i * w * 0.25
        roof(x, h, 0, w * 0.53, 10.6, 3.8, snow)
        for side in (-1, 1):
            z = side * 4.6
            box(x, h + 0.16, z, 1.15, 1.55, 0.18, warm, 1)
            for dx in (-1, 0, 1):
                box(
                    x + dx * w * 0.135, h - 3.78, z, 1.14, 1.9, 0.25, warm if rng.random() < 0.68 else dark, 1
                )
            for j in (-1, 0, 1):
                box(
                    i * (w / 2 + 0.07),
                    h - 3.8,
                    j * 2.7,
                    0.21,
                    1.87,
                    1.1,
                    warm if rng.random() < 0.68 else dark,
                    1,
                )
        if stacks or i == 1:
            cylinder(x + 1.6, h - 1, -2, 0.87, 8, iron, 4, 8, 0.64)
            cylinder(x + 1.6, h + 6.2, -2, 0.98, 0.78, bronze, 4, 8)
        if detail:
            for j in (-1, 1):
                tube((x, h + 3.9, 5.32), (x + w * 0.26 * j, h, 5.32), 0.22, iron, 4, 5)
            for j in range(4):
                box(x + (j - 1.5) * w * 0.134, 1, 4.85, 0.32, h - 1.9, 0.45, iron, 4)
            box(x, h - 2.85, 4.87, w * 0.48, 0.18, 0.18, iron)
            box(x, h - 4.2, 4.87, w * 0.48, 0.42, 0.55, snow, 3)
            box(x, h + 0.65, 4.85, 1.3, 0.14, 0.12, iron)
            box(x, 2, 4.6, 2.8, 1.6, 0.3, warm, 1)
            box(x, 2, 4.8, 0.23, 1.65, 0.2, iron)
            for z in (-3.7, 3.7):
                cylinder(i * w * 0.51, 0, z, 0.42, h + 0.5, bronze, 4, 7)
        if not detail:
            for j in (-1, 1):
                tube((x, h + 3.89, j * 5.25), (x, h + 3.89, 0), 0.19, iron, 4, 4, caps=False)
                box(x, h - 2.85, j * 4.77, w * 0.5, 0.21, 0.23, iron)
                box(x, h - 4.25, j * 4.77, w * 0.49, 0.36, 0.53, snow, 3)
                for k in (-1, 1):
                    box(x + w * 0.244 * k, 1, j * 4.6, 0.38, h - 1, 0.38, dark)
            if rng.random() < 0.54:
                box(x, h + 1.6, 0, w * 0.26, 2.1, 4, iron)
                box(x, h + 3.7, 0, w * 0.28, 0.36, 4.5, snow, 3)
    box(0, 0, 4.7, 3.5, 5.4, 1.1, dark)
    box(0, 0.35, 5.3, 2.3, 4.35, 0.2, warm, 1)
    if detail:
        roof(0, 5.45, 5.65, 5, 3.1, 1.9, snow)
        for j in range(4):
            box(0, 0.28 * j, 7.4 - 0.55 * j, 4, 0.34, 0.68, iron, 4)
        for side in (-1, 1):
            box(1.74 * side, 0, 6.4, 0.26, 5.5, 0.26, bronze)
        box(0, 1, 5.46, 0.17, 3.86, 0.2, iron)


def camp():
    for side in (-1, 1):
        x = side * 6.55
        quad((0, 8, -4), (x, 2, -4), (x, 2, 4), (0, 8, 4), (184, 140, 96))
        tri((0, 8, -4), (x, 2, -4), (0, 2, -4), wood)
        quad((0, 8, 4), (side * 1, 1, 4), (x, 1, 4), (x, 2, 4), (210, 157, 87))
        for z in (-4, -1.5, 1.5, 4):
            tube((0, 8.2, z), (x * 1.14, 0.4, z), 0.14, iron, 0, 4)
        quad((0, 8.25, -4), (x * 0.67, 4.29, -4), (x * 0.67, 4.29, 4), (0, 8.25, 4), snow, 3)
        tube((x * 0.58, 4.5, 4), (x * 1.19, 1, 6), 0.065, iron, 0, 4)
    box(0, 0.2, 3.45, 2, 4.7, 0.4, warm, 1)
    cylinder(-2, 3, -0.67, 0.43, 6.5, iron, 4, 7)


def worker():
    # Facing +Z. The vertex shader bends the hips, knees, shoulders and back.
    coat, trim, skin = (200, 200, 200), (120, 104, 90), (150, 96, 66)
    for side in (-1, 1):
        kind = 5 if side < 0 else 6
        x = side * 0.36
        tube((x, 2.05, 0), (x, 1.05, 0.03), 0.36, dark, kind, 7, 0.3)
        tube((x, 1.05, 0.03), (x, 0.3, 0), 0.31, dark, kind, 7, 0.26)
        cylinder(x, 0.78, 0, 0.36, 0.2, trim, kind, 7)
        box(x, 0, 0.14, 0.5, 0.42, 0.92, (44, 34, 30), kind)
    # A long coat, belted, open enough at the hem to show the stride.
    tube((0, 1.32, -0.03), (0, 2.3, 0), 0.7, coat, 12, 10, 0.5, False)
    tube((0, 2.3, 0), (0, 3.2, 0.03), 0.5, coat, 12, 10, 0.66)
    tube((0, 3.2, 0.03), (0, 3.55, 0.06), 0.66, coat, 12, 10, 0.3)
    cylinder(0, 1.27, -0.03, 0.72, 0.13, trim, 0, 10)
    cylinder(0, 2.22, 0, 0.55, 0.17, dark, 0, 10)
    # Fur collar, scarf, hood and a face.
    lump(0, 3.52, 0.04, 0.5, 0.18, 0.46, trim, 0, 9, 0.06)
    tube((0, 3.45, 0.36), (0.14, 2.6, 0.62), 0.14, (190, 58, 30), 0, 5, 0.17)
    lump(0, 4.06, 0.02, 0.41, 0.5, 0.43, coat, 12, 10, 0.02)
    lump(0, 4.0, 0.24, 0.27, 0.34, 0.26, skin, 0, 8, 0.02)
    for side in (-1, 1):
        kind = 8 if side < 0 else 9
        tube((side * 0.6, 3.2, 0), (side * 0.86, 2.38, 0.06), 0.24, coat, kind, 7, 0.2)
        tube((side * 0.86, 2.38, 0.06), (side * 0.86, 1.75, 0.5), 0.2, coat, kind, 7, 0.17)
        lump(side * 0.86, 1.66, 0.58, 0.18, 0.18, 0.18, (44, 34, 30), kind, 6, 0.04)
    tube((0.92, 1.6, 0.62), (0.92, 1.3, 0.62), 0.05, dark, 10, 4)
    cylinder(0.92, 0.72, 0.62, 0.23, 0.5, warm, 10, 6)
    cylinder(0.92, 1.2, 0.62, 0.32, 0.16, dark, 10, 6, 0.1)
    cylinder(0.92, 0.62, 0.62, 0.3, 0.12, dark, 10, 6)
    # Everyone without a lantern carries a sack and a bedroll.
    lump(0, 2.8, -0.74, 0.52, 0.6, 0.4, (118, 92, 62), 11, 8, 0.06)
    tube((-0.6, 3.42, -0.64), (0.6, 3.42, -0.64), 0.22, (92, 74, 60), 11, 7)


def lamp_post(x, z, h=6):
    cylinder(x, 0, z, 0.16, h, iron, 4, 5)
    cylinder(x, h, z, 0.42, 0.95, warm, 1, 6)
    cylinder(x, h + 0.95, z, 0.7, 0.5, dark, 4, 6, 0)


def tree(x, z, h):
    lean = u(-1.2, 1.2), u(-1.2, 1.2)
    top = (x + lean[0], h, z + lean[1])
    tube((x, -0.5, z), top, 0.42, (62, 52, 50), 0, 6, 0.08)
    for j in range(9):
        t = u(0.3, 0.93)
        a = u(0, tau)
        r = (1.15 - t) * h * 0.36
        p = (x + lean[0] * t, h * t, z + lean[1] * t)
        q = (p[0] + cos(a) * r, p[1] + r * 0.45, p[2] + sin(a) * r)
        tube(p, q, 0.13, (70, 60, 58), 0, 4, 0.03, False)
        tube((p[0], p[1] + 0.13, p[2]), (q[0], q[1] + 0.12, q[2]), 0.12, snow, 3, 4, 0.03, False)


def site(kind):
    if kind == 0:
        # Coal, with a tripod hoist over the pit.
        for j in range(26):
            a, r = u(0, tau), 4.6 * sqrt(rng.random())
            size = u(0.8, 1.7)
            lump(r * cos(a), max(0.2, 3.4 - r * 0.7), r * sin(a) * 0.8, size, size * 0.8, size, (31, 32, 40), 4, 6, 0.2)
        for j in range(3):
            a = j * tau / 3 + 0.3
            tube((5.4 * cos(a), 0, 5.4 * sin(a)), (0, 12.6, 0), 0.32, wood, 0, 6)
        cylinder(0, 11.9, 0, 0.8, 0.9, iron, 4, 8)
        tube((0, 12, 0), (0, 5.6, 0), 0.07, dark, 0, 4)
        box(0, 4.4, 0, 1.7, 1.3, 1.7, bronze, 4)
    elif kind == 1:
        # Frozen wood: a stack of logs in front of dead trees.
        for row in range(3):
            for j in range(5 - row):
                y, z = 0.6 + row * 1.02, (j - (4 - row) / 2) * 1.2
                tube((-3.6 + u(-0.4, 0.4), y, z), (3.6 + u(-0.4, 0.4), y, z), 0.6, (112, 78, 58), 0, 7)
        box(0, 3.15, 0, 6.6, 0.3, 2.5, snow, 3)
        for j in range(9):
            a = pi * (0.08 + 0.105 * j)
            tree(u(6, 9) * cos(a), -u(4, 9) * sin(a) - 1, u(7, 13))
    else:
        # Steel, cut from the ribs of a wrecked ship.
        for j in range(6):
            z = (j - 2.5) * 1.75
            last = None
            for k in range(9):
                a = pi * (0.06 + 0.88 * k / 8)
                p = (cos(a) * 4.4 * (1 - 0.05 * j), sin(a) * (6.4 - 0.55 * j) - 0.4, z)
                if last and not (j > 3 and k > 5):
                    tube(last, p, 0.26, (108, 74, 60), 4, 5)
                    if j < 4 and k in (2, 3, 7):
                        q = (last[0], last[1], last[2] + 1.75)
                        quad(last, p, (p[0], p[1], p[2] + 1.75), q, (82, 66, 62), 4)
                last = p
        for j in range(5):
            box(u(-2.6, 2.6), 0.1 + 0.35 * j, u(-2, 2), 4, 0.3, 1, (90, 92, 104), 4)


def brazier():
    # An oil drum full of burning coal, with crates and a sledge pulled up beside it.
    cylinder(0, 0, 0, 1.15, 2.1, iron, 4, 12)
    for y in (0.3, 1.1, 1.8):
        cylinder(0, y, 0, 1.24, 0.16, bronze, 4, 12)
    cylinder(0, 2.02, 0, 0.98, 0.2, warm, 1, 12)
    for j in range(7):
        a = j * tau / 7
        lump(0.5 * cos(a), 2.3, 0.5 * sin(a), 0.34, 0.3, 0.34, warm if j % 2 else dark, 1, 6, 0.1)
        box(1.13 * cos(a), 0.65, 1.13 * sin(a), 0.24, 0.3, 0.24, warm, 1)
    box(-3.6, 0, 1.2, 1.7, 1.5, 1.7, wood)
    box(-3.6, 1.5, 1.2, 1.8, 0.25, 1.8, snow, 3)
    box(-3.1, 0, 2.9, 1.2, 1.1, 1.2, (118, 84, 60))
    for k in (-1, 1):
        tube((3 + k * 0.7, 0.9, -1.6), (3 + k * 0.7, 0.9, 2.2), 0.13, wood, 0, 5)
        tube((3 + k * 0.7, 0.9, 2.2), (3 + k * 0.7, 1.6, 3), 0.13, wood, 0, 5)
    for j in range(5):
        box(3, 1.05, -1.3 + j * 0.8, 1.9, 0.14, 0.5, (118, 84, 60))
    for j in range(4):
        lump(3 + u(-0.4, 0.4), 1.6, -1 + j * 0.8, 0.6, 0.5, 0.5, (31, 32, 40), 4, 6, 0.2)


def crater():
    # Broken ice cliffs. Ledges hold snow and the faces between them are bare.
    rows = [(78, -1), (80, 7), (86, 9), (88, 19), (95, 22), (97, 34), (107, 37), (110, 50), (128, 56)]
    n = 110
    grid = []
    for r, y in rows:
        ring = []
        for j in range(n):
            a = j * tau / n
            wave = 3.4 * sin(5 * a + 1) + 2.4 * sin(11 * a + r * 0.03)
            x, z = polar(r + wave + u(-1.5, 1.5), a + u(-0.012, 0.012))
            ring.append((x, y + (u(-1.6, 1.6) + 2 * sin(7 * a + 2) if y > 0 else 0), z))
        grid.append(ring)
    for i in range(len(rows) - 1):
        for j in range(n):
            a, b, c, d = grid[i][j - 1], grid[i][j], grid[i + 1][j], grid[i + 1][j - 1]
            if i % 2:
                quad(a, b, c, d, snow, 3)
            else:
                quad(a, b, c, d, tint((104, 140, 176), u(0.72, 1.08)), 7)
    # Icicle columns where the face has split.
    for j in range(70):
        a = u(0, tau)
        x, z = polar(u(78, 82), a)
        tube((x, -1, z), (x * 1.03, u(5, 13), z * 1.03), u(1, 2.4), tint((120, 158, 192), u(0.8, 1.1)), 7, 5, 0.4)


def winter():
    rng.seed(1886)
    furnace()
    tower = len(vertices)
    for i, degrees in enumerate(HALLS):
        a = degrees * tau / 360
        x, z = polar(31, a)
        place(x, 0, z, a)
        mill(17, 9, True, i % 2 == 0)
        # A steam pipe on trestles brings the heat over the workers' heads.
        for k in (-1, 1):
            tube((k * 5.6, 6.6, 4.5), (k * 1.3, 6.6, 22.6), 0.55, bronze, 4, 8)
            for t in (0.12, 0.4, 0.68, 0.94):
                px, pz = k * (5.6 - 4.3 * t), 4.5 + 18.1 * t
                tube((px, 6.6, pz), (px - k * 0.06, 6.6, pz + 0.4), 0.74, iron, 4, 8)
        for t in (0.35, 0.72):
            w, pz = 5.6 - 4.3 * t, 4.5 + 18.1 * t
            for k in (-1, 1):
                tube((k * (w + 0.9), 0, pz), (k * w, 6.3, pz), 0.2, iron, 4, 5)
            box(0, 5.8, pz, w * 2 + 1.4, 0.3, 0.3, iron, 4)
        x, z = polar(49, a)
        for k in (-1, 1):
            place(x + cos(a) * k * 6.2, 0, z + sin(a) * k * 6.2, a + pi + k * 0.25)
            camp()
    for i, degrees in enumerate(SITES):
        a = degrees * tau / 360
        x, z = polar(51, a)
        place(x, 0, z, a)
        site(i % 3)
        lamp_post(-6.4, 4.2)
        lamp_post(6.4, 4.2)
    place(0, 0.5, 36)
    brazier()
    for i in range(26):
        a = (i + 0.5) * tau / 26
        x, z = polar(70 + 2 * (i % 2), a)
        place(x, 0.8, z, a)
        mill(u(11, 14), u(6, 11), False, rng.random() < 0.4)
    place()
    crater()
    count = len(vertices)
    worker()
    save(
        "caldera",
        "snow_depth",
        {"TOWER_VERTS": tower, "CITY_VERTS": count, "WORKER_VERTS": len(vertices) - count},
    )


# The cove. Materials 1-3 are hull, canvas and pennant, 4 and 5 are
# fish and sea grass. Positive Z points out of the bay towards the eye.
sand = (249, 222, 165)
tile = (196, 72, 37)
ivory = (255, 247, 217)
blue = (27, 71, 100)
red = (240, 65, 21)
leaf = [(64, 123, 52), (102, 144, 46), (126, 156, 56), (44, 96, 55)]


def cutter():
    # Build transverse sections along the keel, with raised ends and a
    # narrow gold rubbing strake running the whole length of the hull.
    prev = None
    for i in range(25):
        t = i / 12 - 1
        x = t * 2.52
        rise = 0.22 * t * t + 0.06 * t
        width = 0.91 * (1 - 0.98 * t * t) ** 0.77
        section = [
            (x + dx * t, y + rise, width * w)
            for dx, y, w in [
                (-0.67, -0.56, 0),
                (-0.28, -0.18, 0.71),
                (-0.18, 0.14, 0.87),
                (-0.11, 0.22, 0.93),
                (-0.08, 0.46, 0.99),
                (-0.05, 0.54, 1),
                (0, 0.66, 1),
                (0.025, 0.75, 1.04),
            ]
        ]
        if prev:
            for side in (-1, 1):

                def reflect(p, side=side):
                    return (p[0], p[1], side * p[2])

                for j, col in enumerate((red, blue, ivory, blue, (252, 164, 45), blue, wood)):
                    quad(*map(reflect, [prev[j], prev[j + 1], section[j + 1], section[j]]), col, 1)
                quad(
                    reflect(prev[-1]),
                    reflect(section[-1]),
                    (x, 0.75 + rise, 0),
                    (prev[-1][0], prev[-1][1], 0),
                    wood,
                    1,
                )
        prev = section
    box(-0.63, 0.66, 0, 1.39, 0.54, 1.14, ivory, 1)
    box(-0.63, 1.2, 0, 1.54, 0.12, 1.28, wood, 1)
    for x in (-1, -0.62, -0.24):
        box(x, 0.89, 0, 0.24, 0.22, 1.2, blue, 1)
    cylinder(0.23, 0.71, 0, 0.075, 6.27, wood, 1, 9, 0.044)
    tube((-2.52, 1.45, 0.08), (0.29, 1.53, 0.08), 0.068, wood, 1)
    tube((1.45, 0.77, 0), (3.13, 1.23, 0), 0.062, wood, 1)
    for end in [(-2.39, 0.97, 0), (3.06, 1.22, 0), (0.04, 0.77, 0.88), (0.04, 0.77, -0.88)]:
        tube((0.23, 6.91, 0), end, 0.019, wood, 1, 4, caps=False)
    for side in (-1, 1):
        for j in range(16):

            def sail(i, y, side=side):
                a = y / 16
                x = i / 8
                w = (2.76 if side < 0 else 2.45) * (1 - a) ** 0.85
                return (
                    0.23 + side * (0.08 + w * x + 0.16 * a),
                    1.57 + 4.96 * a - (0.33 * x * (1 - a) if side > 0 else 0),
                    0.11 + 0.54 * sin(pi * x) * (1 - a) + x * (1 - a) * 0.31,
                )

            for i in range(8):
                col = ivory if side > 0 else (255, 101, 17)
                if j in (0, 1, 12) or i == 7:
                    col = red
                if side < 0 and j in (2, 3, 11):
                    col = ivory
                quad(
                    sail(i, j),
                    sail(i + 1, j),
                    sail(i + 1, j + 1),
                    sail(i, j + 1),
                    tint(col, 1 - 0.026 * (i % 2)),
                    2,
                )
    for i in range(12):

        def flag(j, t):
            return (0.23 - j * 0.112, 6.93 - 0.52 * t * (1 - j / 12), 0)

        quad(flag(i, 0), flag(i, 1), flag(i + 1, 1), flag(i + 1, 0), red, 3)


def villa(x, y, z, w):
    h = u(0.89, 1.36) * w
    wall = pick([ivory, (255, 208, 129), (249, 162, 94), (252, 228, 175)])
    box(x, y, z, w, h, w * 0.92, wall)
    for side in (-1, 1):
        a, b = x + side * w * 0.58, x - side * w * 0.58
        quad(
            (a, y + h, z + side * w * 0.54),
            (b, y + h, z + side * w * 0.54),
            (b, y + h + w * 0.32, z),
            (a, y + h + w * 0.32, z),
            tile,
        )
        tri((a, y + h, z - w * 0.54), (a, y + h, z + w * 0.54), (a, y + h + w * 0.32, z), tile)
        for k in (-1, 1):
            box(x + w * 0.24 * k, y + h * 0.51, z + side * 0.466 * w, w * 0.13, h * 0.27, 0.045, blue)
            box(x + side * 0.501 * w, y + h * 0.51, z + k * 0.27 * w, 0.045, h * 0.26, w * 0.15, blue)
    box(x, y, z + 0.462 * w, 0.22 * w, h * 0.41, 0.05, wood)


def coast():
    # A stone arch with a real opening. Vary the radial profile, and lay
    # ledges and shrubs on the upper surface.
    place(-15, 0, -21)
    prev = None
    for i in range(27):
        t = (i - 1) * pi / 24
        section = []
        for r, z in [
            (4.8, 1.56),
            (5.4, 2.4),
            (7.7, 2.38),
            (8.27, 1.39),
            (8.27, -1.7),
            (7.4, -2.36),
            (4.8, -1.6),
        ]:
            radius = r + u(-0.36, 0.3)
            section.append((radius * cos(t), 1.12 * radius * sin(t) - 0.39, z + u(-0.39, 0.31)))
        if prev:
            for j in range(len(section)):
                col = pick([(222, 177, 128), (249, 208, 161), (242, 221, 183), (204, 158, 113)])
                quad(prev[j - 1], prev[j], section[j], section[j - 1], col)
        if 4 < i < 23:
            x, y, z = section[3]
            lump(x, y - 0.05, z, u(0.54, 1.17), u(0.32, 0.68), 1.6, pick(leaf), 0, 6)
        prev = section
    place()
    for side in (-1, 1):
        cx, cz = (-30, -27) if side < 0 else (34, -36)
        for i in range(39):
            x, z = cx + u(-7, 7), cz + u(-8.5, 8.5)
            h = max(1.38, 11 - 0.2 * (z - cz) - 0.71 * abs(x - cx) + u(-2, 1.9))
            if side < 0 and x > -23:
                continue
            lump(
                x,
                h * 0.27 - 1.6,
                z,
                3.8,
                h * 0.8,
                4.1,
                pick([(229, 166, 108), (225, 186, 145), (244, 207, 166)]),
            )
            lump(x, h * 0.82, z, 3.4, h * 0.19, 3.4, pick(leaf))
            if i % 2 == 0:
                villa(x, h * 0.79, z, u(1.56, 2.47))
            for j in range(3):
                tx, tz = x + u(-2.3, 2.3), z + u(-2.3, 2.3)
                lump(tx, h * 0.96, tz, 0.62, u(1.46, 3.31), 0.71, pick(leaf), 0, 6)
        for i in range(44):
            a = u(0, tau)
            s = u(0.4, 2.5)
            x = cx + cos(a) * u(10, 14)
            if side > 0 or x < -20:
                lump(x, -0.15, cz + sin(a) * u(9, 14), s, s * u(0.54, 1.3), s, (191, 153, 129))
    # Whitewashed terraces step up behind the arch.
    for i in range(18):
        x, z = u(-27, -22), u(-32, -22)
        y = 6.55 + 0.28 * (-z - 22)
        lump(x, y * 0.39, z, 3.8, y * 0.65, 3.3, (189, 146, 101))
        lump(x, y, z, 3.3, 0.57, 3.22, pick(leaf))
        villa(x, y + 0.13, z, u(1.58, 2.4))
        lump(x + 1.6, y + 1, z, 0.35, u(1.54, 2.9), 0.48, pick(leaf))
    place(-21.7, 7.4, -29.4)
    cylinder(0, 0, 0, 1.39, 5.91, ivory, 0, 14, 0.91)
    cylinder(0, 4.2, 0, 1.12, 0.84, tile, 0, 14, 1.04)
    cylinder(0, 5.87, 0, 1.32, 0.37, blue, 0, 14)
    cylinder(0, 6.23, 0, 0.77, 1.48, (255, 180, 69), 0, 12)
    cylinder(0, 7.71, 0, 1.24, 1.09, tile, 0, 14, 0.04)
    cylinder(0, 8.74, 0, 0.085, 1.13, blue, 0, 6)
    for j in range(8):
        cylinder(0.78 * cos(j * tau / 8), 6.2, 0.78 * sin(j * tau / 8), 0.07, 1.54, blue, 0, 5)
    place()
    # Long broken ridges read in silhouette through the sea haze.
    for j in range(3):
        z = -78 - j * 34
        prev = None
        for i in range(101):
            x = (i - 50) * 3.3
            a = sin(i * 0.21 + j * 2) + 0.55 * cos(i * 0.53) + 0.22 * sin(i * 1.6)
            h = max(0.5, (8 + a * 4.8 + j * 2.7) * min(1, abs(x - 12) / 38) + u(-0.95, 1.3))
            section = [(x, h, z + u(-4, 4)), (x + u(-2, 2), h * 0.36, z + u(4, 17)), (x, -1, z + 18)]
            if prev:
                for k in (0, 1):
                    quad(
                        prev[k],
                        section[k],
                        section[k + 1],
                        prev[k + 1],
                        pick([(59, 99, 141), (63, 124, 145), (74, 114, 165)]),
                    )
            prev = section


def seabed(x, z):
    return (
        -1.11
        - min(12, max(0, 1 - z) ** 1.62 * 0.147)
        + 0.16 * sin(x * 1.52 + z * 0.87)
        + 0.09 * sin(z * 2.8 - x * 0.85)
    )


def reef():
    for x in range(-50, 50):
        for z in range(-22, 12):

            def bed(a, b):
                return (a, seabed(a, b), b)

            quad(bed(x, z), bed(x + 1, z), bed(x + 1, z + 1), bed(x, z + 1), sand, 6)
    for i in range(126):
        x, z = pick([-1, 1]) * u(1.85, 9.4), u(-5.4, 4.6)
        r = u(0.16, 0.88)
        y = seabed(x, z)
        lump(
            x,
            y + 0.07,
            z,
            r,
            r * u(0.51, 1.24),
            r,
            pick([(160, 122, 102), (185, 161, 136), (105, 156, 124), (99, 127, 116)]),
        )
        if i % 3 == 0:
            continue
        for n in range(9):
            a = u(0, tau)
            dx, dz = 0.42 * r * cos(a), 0.42 * r * sin(a)
            h = u(0.71, 1.34) * r
            start = (x + dx * 2, y, z + dz * 2)
            mid = (x + dx * 2, y + h * 0.61, z + dz * 2)
            end = (x + dx * 2.7, y + h, z + dz * 2.7)
            tube(start, mid, 0.054 * r, pick(leaf), 5, 4, 0.083 * r, False)
            tube(mid, end, 0.083 * r, pick(leaf), 5, 4, 0, False)
    for i in range(120):
        x, z = u(-5, 5), u(-3, 6)
        r = u(0.04, 0.17)
        lump(x, seabed(x, z) + 0.053, z, r, r * 0.75, r * 0.91, (167, 136, 112), 0, 5)
    for x, z in [(-1.6, 2.9), (1.6, 4.2), (-2.9, 0.65)]:
        y = seabed(x, z) + 0.175
        for i in range(5):
            a = i * tau / 5
            tube((x, y, z), (x + 0.36 * cos(a), y - 0.036, z + 0.36 * sin(a)), 0.105, red, 0, 5, 0)
    # Local meshes for the school, 24 triangles plus a tail per fish.
    # The vertex shader turns each body along its own curved trajectory.
    for i in range(14):
        col = pick([blue, (26, 100, 122), (249, 134, 41)])
        lump(0, 0, 0, 0.22, 0.105, 0.07, col, 4, 6, 0.046)
        tri((-0.12, 0, 0), (-0.29, -0.09, 0), (-0.29, 0.09, 0), col, 4)


def summer():
    rng.seed(473)
    coast()
    cutter()
    count = len(vertices)
    reef()
    save("cove", "water_shading", {"SHORE_VERTS": count, "ALL_VERTS": len(vertices)})


if __name__ == "__main__":
    winter()
    summer()
