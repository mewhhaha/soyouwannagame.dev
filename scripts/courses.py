"""Generate the racing dioramas and the floating garden. Run from the repo root."""

import itertools
import re
from math import atan2, cos, hypot, pi, sin, tau
from pathlib import Path

from landscapes import (
    box,
    cylinder,
    lump,
    pick,
    place,
    quad,
    rng,
    tri,
    tube,
    u,
    vertices,
    write_mesh,
)

# Material slots shared with diorama.goose. Body paint is supplied per driver.
ROAD, GRASS, WATER, GLOW, FLAG, BLADES, PAINT, VISOR, WHEEL, DRIVER, LEG, ARM, EAR, PAD = range(1, 15)
navy = (29, 33, 56)
rubber = (25, 22, 32)
alloy = (167, 188, 207)
ivory = (255, 248, 213)
red = (236, 48, 53)
orange = (255, 151, 35)
teal = (10, 179, 174)
cobalt = (33, 86, 191)
timber = (132, 77, 43)
leaves = [(80, 165, 64), (151, 197, 47), (37, 147, 90), (63, 182, 89)]
blossom = [(255, 136, 157), (235, 78, 140), (255, 193, 172)]
paint = [red, orange, cobalt, teal]


def tree(x, z, h, spring=False):
    place(x, 0, z)
    cylinder(0, -0.4, 0, h * 0.066, h * 0.68, timber, 0, 6, h * 0.038)
    if spring:
        for i in range(4):
            a = i * tau / 3
            r = 0.22 * h if i < 3 else 0
            lump(
                r * cos(a),
                h * (0.69 if i < 3 else 0.89),
                r * sin(a),
                h * 0.293,
                h * 0.241,
                h * 0.31,
                pick(blossom),
                0,
                6,
            )
    else:
        for i in range(3):
            cylinder(
                0,
                h * (0.18 + i * 0.213),
                0,
                h * (0.34 - i * 0.054),
                h * 0.481,
                [(20, 108, 84), (30, 148, 77), (114, 186, 63)][i],
                0,
                8,
                0,
            )
    place()


def balloon(x, z, y):
    place(x, y, z)
    for i in range(16):
        a, b = i * tau / 16, (i + 1) * tau / 16
        profile = [(0, 1.3), (3.8, 4.7), (7, 5.6), (10, 4.6), (12, 2.4), (12.4, 0)]
        for (h, r), (H, R) in itertools.pairwise(profile):
            quad(
                (r * cos(a), h, r * sin(a)),
                (r * cos(b), h, r * sin(b)),
                (R * cos(b), H, R * sin(b)),
                (R * cos(a), H, R * sin(a)),
                red if i % 2 == 0 else ivory,
                FLAG,
            )
    box(0, -3, 0, 2.3, 1.6, 2.3, timber, FLAG)
    for side in (-1, 1):
        tube((side, -2, 0), (side, 0.2, 0), 0.09, navy, FLAG, 4)
    place()


def windmill(x, z):
    place(x, 0, z)
    cylinder(0, 0, 0, 5.3, 13, ivory, 0, 12, 3.8)
    cylinder(0, 13, 0, 5.1, 5.8, red, 0, 12, 0)
    cylinder(0, 6, 0, 5.5, 1.15, timber)
    box(0, 0, 5.12, 2.8, 4, 0.48, cobalt)
    for i in range(4):
        a = i * pi / 2
        place(x, 12, z + 5.25)

        def panel(lo, hi, w, col, offset, a=a):
            def v(d, s):
                return (cos(a) * d - sin(a) * s, sin(a) * d + cos(a) * s, offset)

            quad(v(lo, -w), v(lo, w), v(hi, w), v(hi, -w), col, BLADES)

        panel(0, 9, 0.26, timber, 0)
        panel(2, 8.9, 0.94, ivory, 0.1)
        panel(7.5, 9, 1, red, 0.2)
        panel(4, 4.4, 1, teal, 0.2)
    tube((0, 0, -1.8), (0, 0, 0.7), 0.68, orange)
    place()


def pavilion(x, z, yaw, col):
    place(x, 0, z, yaw)
    box(0, 0, 0, 14, 6, 8, ivory)
    for i in (-5.25, -1.75, 1.75, 5.25):
        box(i, 1, 4.04, 2.8, 3.7, 0.22, navy)
        box(i, 1, 4.24, 2.99, 0.5, 0.5, col)
    for j in range(8):
        x0 = -7.6 + j * 1.9
        for sign in (-1, 1):
            quad(
                (x0, 9, 0),
                (x0 + 1.9, 9, 0),
                (x0 + 1.9, 5.9, 5.45 * sign),
                (x0, 5.9, 5.45 * sign),
                col if j % 2 == 0 else ivory,
            )
    for side in (-1, 1):
        cylinder(6.7 * side, 0, 4.4, 0.28, 6, timber, 0, 5)
    place()


def stadium(t, straight, rad):
    s = t * (straight * 4 + tau * rad)
    for dx, sign in ((straight, 1), (-straight, -1)):
        if s < 2 * straight:
            return sign * (s - straight), -sign * rad
        s -= 2 * straight
        if s < pi * rad:
            return dx + sign * rad * sin(s / rad), -sign * rad * cos(s / rad)
        s -= pi * rad
    return -straight, -rad


def catmull(points, t):
    j = int(t * len(points))
    x = t * len(points) - j

    def at(a, b, c, d):
        return 0.5 * (
            2 * b + (c - a) * x + (2 * a - 5 * b + 4 * c - d) * x * x + (3 * b - a - 3 * c + d) * x**3
        )

    return tuple(at(*(v[k] for v in [points[(j + n) % len(points)] for n in (-1, 0, 1, 2)])) for k in (0, 1))


def kerbs(rows, half, night, arena):
    for i, (l, r) in enumerate(zip(rows, rows[1:] + rows[:1])):

        def strip(a, b, y, col, mat=0, l=l, r=r):
            def p(q, offset):
                x, z, nx, nz = q
                return (x + nx * offset, y, z + nz * offset)

            quad(p(l, a), p(l, b), p(r, b), p(r, a), col, mat)

        strip(-half, half, 0, (68, 72, 88) if not night else (60, 59, 86), ROAD)
        if i % 3 == 0 and not arena:
            strip(-0.18, 0.18, 0.0625, (184, 191, 191))
        for sign in (-1, 1):
            if arena and sign == -1:
                continue
            strip(sign * (half - 0.8), sign * (half - 0.43), 0.0625, ivory)
            strip(sign * half, sign * (half + 1.63), 0.094, ivory if i % 2 else red)
            strip(sign * (half + 1.63), sign * (half + 2.5), -0.031, teal)
            if night or (half == 13 and i % 10 < 7):
                x, z, nx, nz = l
                X, Z, NX, NZ = r
                d = sign * (half + 2.3)
                for y, col in ((0.6, navy), (1.6, teal if i % 4 < 2 else ivory)):
                    tube(
                        (x + d * nx, y, z + d * nz),
                        (X + d * NX, y, Z + d * NZ),
                        0.47,
                        col,
                        GLOW if y > 1 else 0,
                        5,
                        caps=False,
                    )
                if i % 2 == 0:
                    cylinder(x + d * nx, -0.25, z + d * nz, 0.4, 2.4, navy, 0, 5)


def grove():
    # Cookhouse and log cabins above a ribbon of winter firs.
    for x in (-22, 0, 22):
        place(x, 0, -1)
        box(0, 0, 0, 14, 6, 9, (122, 66, 45))
        for i in (-5, -2, 2, 5):
            box(i, 2, 4.52, 1.76, 2.4, 0.15, orange, GLOW)
        for side in (-1, 1):
            quad((-8, 5.6, 6 * side), (8, 5.6, 6 * side), (8, 10, 0), (-8, 10, 0), ivory)
            quad((8 * side, 6, -6), (8 * side, 6, 6), (8 * side, 10, 0), (8 * side, 10, 0), timber)
        box(4, 5, 2, 1.46, 6, 1.45, timber)
        box(4, 11, 2, 1.78, 0.44, 1.76, ivory)
    for i in range(25):
        x, z = u(-35, 35), pick([-9, 7]) + u(-2, 2)
        tree(x, z, u(3.5, 10))
    place()


def port():
    # An ornamental lake fills the centre of the time trial circuit.
    cylinder(0, -0.17, 0, 11, 0.2, (31, 123, 169), WATER, 28)
    box(0, -0.17, 0, 52, 0.2, 22, (31, 123, 169), WATER)
    for side in (-1, 1):
        cylinder(side * 24, -0.17, 0, 11, 0.2, (31, 123, 169), WATER, 28)
        for j in range(12):
            x, z = u(-31, 31), side * u(10.98, 12.6)
            lump(x, 0.31, z, u(1, 2), 1.1, 1.7, (116, 116, 137), 0, 5)
            if j % 3 == 0:
                tree(x, z, u(5, 9), True)
    for x, z, a in [(-18, 1, 0.43), (4, -3, -0.25), (18, 3, 0.6)]:
        place(x, 0, z, a)
        box(0, 0, 0, 8, 1.31, 3, navy)
        box(0, 1.22, 0, 8.52, 0.38, 3.55, ivory)
        cylinder(0, 1, 0, 0.15, 9, timber, 0, 6)
        for sign in (-1, 1):
            tri((0.25 * sign, 2, 0), (sign * 4.3, 1.95, 0), (0.25 * sign, 9, 0), ivory if sign > 0 else red)
    place()


def flowerbed(x, z, r):
    for i in range(9):
        a = i * tau / 9
        dx = x + r * cos(a)
        dz = z + r * 0.6 * sin(a)
        lump(dx, 0.83, dz, 1.86, 1.6, 1.53, pick(leaves), 0, 5)
        for j in range(2):
            lump(
                dx + u(-0.65, 0.65),
                2.18,
                dz + u(-0.54, 0.54),
                0.58,
                0.44,
                0.53,
                pick([red, ivory, orange]),
                0,
                4,
            )


def raceway(theme):
    # Local XZ coordinates. Roads are built from the same centre lines as
    # their simulations. Elliptical curbs interpolate two actual ellipses.
    garden = theme == "meadow"
    ghost = theme == "harbour"
    drift = theme == "orchard"
    night = theme == "quay"
    arena = night
    half = 13 if drift else 12 if ghost else 40 if night else 8 if garden else 10
    size = 143 if drift else 100
    if drift:
        s = Path("src/demos/drift_boost.goose").read_text().split("let CORNERS = [")[1].split("];")[0]
        v = [float(n) for n in s.split(",") if n.strip()]
        corners = [(x - 80, z - 120) for x, z in zip(v[::2], v[1::2])]
        points = [catmull(corners, j / size) for j in range(size)]
    elif ghost:
        points = [(54 * cos(j * tau / size), 28 * sin(j * tau / size)) for j in range(size)]
    else:
        straight, rad = (36, 28) if garden else (30, 40) if night else (28, 26)
        points = [stadium(j / size, straight, rad) for j in range(size)]
    rows = []
    for i, (x, z) in enumerate(points):
        dx, dz = (a - b for a, b in zip(points[(i + 1) % size], points[i - 1]))
        l = hypot(dx, dz)
        if ghost:
            nx, nz = 13 / 12 * cos(i * tau / size), sin(i * tau / size)
        else:
            nx, nz = dz / l, -dx / l
        rows.append((x, z, nx, nz))
    base = {
        "orchard": (110, 174, 52),
        "meadow": (121, 179, 77),
        "alpine": (176, 206, 227),
        "quay": (25, 66, 100),
        "harbour": (117, 169, 102),
    }[theme]
    quad(
        (-250, -0.19, -250),
        (250, -0.19, -250),
        (250, -0.19, 250),
        (-250, -0.19, 250),
        base,
        WATER if night else GRASS,
    )
    if arena:
        box(0, -0.13, 0, 60, 0.13, 80, (60, 59, 86), ROAD)
        for x in (-30, 30):
            cylinder(x, -0.13, 0, 40, 0.13, (60, 59, 86), ROAD, 64)
            for i in range(24):
                a, b = i * tau / 24, (i + 1) * tau / 24
                quad(
                    (x + 10.6 * cos(a), 0.09, 10.6 * sin(a)),
                    (x + 10.6 * cos(b), 0.09, 10.6 * sin(b)),
                    (x + 8.6 * cos(b), 0.09, 8.6 * sin(b)),
                    (x + 8.6 * cos(a), 0.09, 8.6 * sin(a)),
                    ivory if i % 2 else red,
                )
            cylinder(x, 0, 0, 8.6, 0.38, navy, 0, 24)
            for j in range(6):
                cylinder(
                    x,
                    0.38 + j * 1.04,
                    0,
                    3.2 - j * 0.43,
                    1.04,
                    orange if j % 2 == 0 else ivory,
                    0,
                    10,
                    2.77 - j * 0.43,
                )
        for i in range(70):

            def dash(a):
                return (56 * sin(a), 0.063, 60 * sin(a) * cos(a))

            tube(dash(i * tau / 70), dash((i + 0.48) * tau / 70), 0.245, (162, 175, 201), 0, 5, caps=False)
    kerbs(rows, half, night, arena)
    if night:
        # A floodlit practice apron and the container port across the bay.
        for j in range(47):
            x, z = u(-158, 158), u(-132, -68)
            place(x, 0, z)
            h = u(10, 52)
            box(0, 0, 0, 11, h, 12, pick([(25, 31, 68), (51, 40, 82), (69, 49, 94)]))
            neon = pick([(78, 223, 248), (255, 82, 117), (254, 168, 60)])
            for q in range(2, int(h) - 1, 4):
                box(0, q, 6.1, u(4, 9), 0.61, 0.3, neon, GLOW)
            box(0, h, 0, 11, 0.83, 12, neon, GLOW)
        for j in range(8):
            place(-65 + 19 * j, 0, -46)
            for k in range(2):
                box(0, k * 4, 0, 17, 3.94, 5, pick([red, cobalt, teal, orange]))
                for x in range(-8, 9, 2):
                    box(x, k * 4, 2.51, 0.22, 3.9, 0.15, navy)
            if j % 2:
                cylinder(0, 0, 0, 0.26, 16, alloy, 0, 6)
                box(0, 15, 0.3, 6, 1.1, 1, ivory, GLOW)
        place()
        return
    if drift:
        for i, (x, z, nx, nz) in enumerate(rows):
            if i % 11 == 0:
                flowerbed(x - 20 * nx, z - 20 * nz, 2.75)
            if i % 17 == 0:
                pavilion(x + nx * 29, z + nz * 29, atan2(nx, -nz), pick(paint))
        # Low chevron boards face approaching drivers at the outside of bends.
        for i, (x, z, nx, nz) in enumerate(rows):
            if i % 5:
                continue
            prev = rows[i - 3]
            after = rows[(i + 3) % size]
            bend = (after[2] - prev[2]) * (-nz) + (after[3] - prev[3]) * nx
            if abs(bend) < 0.19:
                continue
            sign = 1 if bend > 0 else -1
            place(x + nx * sign * 16, 0, z + nz * sign * 16, atan2(-nx * sign, nz * sign) + 0.42 * sign)
            for s in (-1, 1):
                box(s * 3, 0, 0, 0.32, 4, 0.4, navy)
            box(0, 2, 0, 9, 4, 0.42, red)
            for j in (-3, 0, 3):
                for s in (-1, 1):
                    tube((j + sign, 4 + s * 1.35, -0.28), (j - sign, 4, -0.28), 0.41, ivory, 0, 4)
        place()
        for j in range(14):
            a = j * tau / 14
            balloon(169 * sin(a), 162 * cos(a), u(16, 44))
    else:
        # Timing stripe and small starting grid painted on the track.
        z = 28 if ghost or garden else 26
        for j in range(2):
            for i in range(10):
                box(
                    j * 1.5,
                    0.04,
                    z + (i - 4.5) * (half - 1) * 0.2,
                    1.5,
                    0.06,
                    (half - 1) * 0.2,
                    navy if (i + j) % 2 else ivory,
                )
        for i in range(6):
            box(
                (6 + i * 4) * (-1 if garden else 1),
                0.04,
                z + (-1 if i % 2 else 1) * half * 0.47,
                0.35,
                0.04,
                4,
                ivory,
            )
        if ghost:
            port()
        elif garden:
            windmill(0, 0)
            for x in (-37, -9, 10, 37):
                flowerbed(x, 4, 3.6)
            for j in range(13):
                tree(u(-38, 38), u(-13, -7), u(4, 10), j % 3 == 0)
        else:
            grove()
        for x in [-24, 22] if garden else []:
            pavilion(x, 1, 0, pick(paint))
            for k in range(4):
                tree(x + u(-7, 7), -6, u(4, 7), ghost)
        for i in range(9):
            if theme == "alpine":
                for j in range(5):
                    tree(-72 + i * 18 + j * 4, u(-57, -45), u(8, 19))
            else:
                pavilion(-75 + i * 19, -51, 0, pick(paint))
                if i % 2 == 0:
                    flowerbed(-72 + i * 19, -42, 2.9)
        for i in range(3):
            balloon(i * 56 - 56, -81, 14 + 5 * i)
    for j in range(330 if drift else 106):
        x = u(-194, 194) if drift else u(-112, 112)
        z = u(-185, 185) if drift else u(-72, 72)
        if not drift and abs(x) < 69 and abs(z) < 44:
            continue
        if min(hypot(x - a, z - b) for a, b in points) > half + 7.5:
            tree(x, z, u(5, 15), ghost or drift and j % 5 == 1)
    for j in range(28):
        a = j * tau / 28
        x, z = 220 * sin(a), 220 * cos(a)
        h = u(24, 62)
        cylinder(x, -2, z, 32, h, pick([(50, 133, 132), (80, 151, 136), (97, 144, 151)]), 0, 8, 5)
        cylinder(x, h - 12, z, 5 + 27 * 10 / h, 11.8, ivory, 0, 8, 4.8)
    for i, (x, z, nx, nz) in enumerate(rows):
        if i % 5:
            continue
        place(x + (half + 3) * nx, 0, z + (half + 3) * nz)
        cylinder(0, 0, 0, 0.155, 7, alloy, 0, 5)
        quad((0, 7, 0), (3.45, 7, 0), (3.45, 4.82, 0), (0, 4.82, 0), pick(paint), FLAG)
    place()


def vehicle(kart):
    # The long axis is +X. The four rolling wheel centres are at (+/-3,1,+/-2.45).
    for x in (-3, 3):
        for side in (-1, 1):
            z = side * 2.45

            def axle(lo, hi, r, col, n=14, x=x, z=z, side=side):
                tube((x, 1, z + lo * side), (x, 1, z + hi * side), r, col, WHEEL, n)

            axle(-0.71, 0.71, 1.04, rubber)
            axle(0.71, 0.78, 0.7, alloy)
            axle(0.78, 0.81, 0.56, navy)
            axle(0.81, 0.88, 0.18, orange)
            for j in range(6):
                a = j * tau / 6
                tube(
                    (x, 1, z + 0.84 * side),
                    (x + 0.58 * cos(a), 1 + 0.58 * sin(a), z + 0.84 * side),
                    0.085,
                    ivory,
                    WHEEL,
                    4,
                    caps=False,
                )
    box(0, 0.46, 0, 8.61, 0.63, 4.7, navy)
    if kart:
        box(0.2, 0.82, 0, 8.6, 1.08, 4.05, ivory, PAINT)
        box(0, 1.04, 0, 3.2, 0.64, 5.72, ivory, PAINT)
        box(4.44, 0.55, 0, 0.65, 0.56, 5.96, ivory)
        box(-4.09, 0.71, 0, 0.65, 0.43, 5.9, navy)
        for s in (-1, 1):
            box(-3.55, 1.9, s * 1.39, 0.31, 1.64, 0.24, navy)
            box(-3.61, 3.18, s * 3.04, 1.38, 0.73, 0.19, ivory, PAINT)
            tube((-3.9, 1.43, s * 1.24), (-4.97, 1.6, s * 1.24), 0.4, alloy)
            tube((-4.94, 1.6, s * 1.24), (-5, 1.6, s * 1.24), 0.31, rubber)
            box(-4.145, 1.58, s * 1.72, 0.24, 0.46, 0.66, red, GLOW)
            tube((-0.52, 3.23, s * 0.9), (1.11, 2.61, s * 0.81), 0.4, ivory, DRIVER)
            lump(1.11, 2.62, s * 0.81, 0.38, 0.38, 0.38, navy, DRIVER)
        box(-3.56, 3.32, 0, 1.4, 0.32, 6, ivory, PAINT)
        box(-3.55, 3.65, 0, 1.18, 0.06, 1.1, ivory)
        box(2.94, 1.91, 0, 2.76, 0.11, 1.12, ivory)
        cylinder(-0.6, 1.8, 0, 1.42, 1.95, navy, DRIVER, 10, 0.99)
        cylinder(-0.63, 3.29, 0, 1.39, 0.42, orange, DRIVER)
        # Lacquered helmet with a wrap-around tinted visor and twin stripes.
        for y, r, h, R, col, m in [
            (3.54, 1.46, 0.52, 1.73, ivory, PAINT),
            (4.06, 1.76, 1.09, 1.72, navy, VISOR),
            (5.15, 1.75, 0.71, 1.38, ivory, PAINT),
            (5.86, 1.38, 0.38, 0.71, ivory, PAINT),
            (6.24, 0.71, 0.12, 0.02, ivory, PAINT),
        ]:
            cylinder(-0.57, y, 0, r, h, col, m, 18, R)
        for s in (-1, 1):
            tube((-0.57, 4.54, s * 1.67), (-0.57, 4.54, s * 1.86), 0.45, ivory)
            tube((-0.6, 4.4, s * 1.84), (-1.28, 5.72, s * 2.12), 0.23, orange)
    else:
        # A wedge-shaped rally coupe, inset glazing, flares and a high rear wing.
        box(0, 1.05, 0, 10.81, 1.33, 5.35, ivory, PAINT)
        box(-0.32, 2.38, 0, 9.97, 0.18, 5.11, ivory, PAINT)
        for s in (-1, 1):
            box(0, 1.15, s * 2.72, 9.82, 0.38, 0.14, ivory)
            box(-3.86, 2.5, s * 1.63, 0.43, 0.85, 0.23, navy)
            box(-5.43, 1.68, s * 1.55, 0.16, 0.51, 1.74, red, GLOW)
            box(5.43, 1.52, s * 1.66, 0.14, 0.56, 1.2, ivory, GLOW)
            box(-0.45, 2.84, s * 2.19, 0.28, 1.1, 0.3, navy)
            quad(
                (-3.48, 2.54, s * 2.48),
                (2.93, 2.54, s * 2.48),
                (1.02, 3.96, s * 2),
                (-2.01, 3.96, s * 2),
                navy,
                VISOR,
            )
            quad(
                (-0.42 + s * 3.46, 2.54, -2.46),
                (-0.42 + s * 3.46, 2.54, 2.46),
                (-0.42 + s * 1.51, 3.96, 2),
                (-0.42 + s * 1.51, 3.96, -2),
                navy,
                VISOR,
            )
            tube((-3.48, 2.54, s * 2.48), (-2.01, 3.96, s * 2), 0.15, ivory, PAINT)
            tube((2.96, 2.54, s * 2.48), (1.02, 3.96, s * 2), 0.15, ivory, PAINT)
        box(-0.49, 3.94, 0, 3.4, 0.22, 4.32, ivory, PAINT)
        box(-0.49, 4.17, 0, 3.43, 0.04, 0.68, ivory)
        box(-4.14, 3.33, 0, 1, 0.29, 5.9, navy)
        box(-5.47, 1.47, 0, 0.14, 0.48, 1.4, navy)
        box(3.83, 2.55, 0, 1.7, 0.08, 0.68, ivory)


def islands():
    # The ledge surfaces are exactly the squares tested by surface_below.
    quad((-240, 0, -240), (-240, 0, 240), (240, 0, 240), (240, 0, -240), (16, 116, 167), WATER)
    for x, z, h in [(-48, 8, 6), (0, 62, 24), (6, 14, 4), (48, 40, 14)]:
        place(x, 0, 32 - z)
        box(0, h - 4.8, 0, 19.5, 4, 19.5, timber)
        box(0, h - 5.3, 0, 18.3, 0.65, 18.3, orange)
        box(0, h - 1.6, 0, 20, 1.58, 20, (138, 212, 59), PAD)
        box(0, h - 3, 0, 20.2, 0.43, 20.2, ivory)
        for side in (-1, 1):
            for i in range(-9, 10, 3):
                lump(i, h - 1.7, side * 9.9, 1.68, u(0.64, 1.16), 0.81, pick(leaves), 0, 5)
                lump(side * 9.9, h - 1.7, i, 0.81, u(0.64, 1.24), 1.68, pick(leaves), 0, 5)
            for k in range(7):
                x0 = u(-9, 9)
                length = u(1.7, 5.4)
                tube((x0, h - 1.8, side * 10.24), (x0 - 0.42, h - length, side * 10.24), 0.23, leaves[2])
                lump(x0, h - length, side * 10.24, 0.8, 1, 0.48, pick(leaves), 0, 5)
            for j in range(8):
                x0, z0 = u(-9, 9), u(8.35, 9.42) * side
                cylinder(x0, h, z0, 0.12, 0.87, leaves[2], 0, 4)
                lump(x0, h + 0.89, z0, 0.55, 0.49, 0.59, pick([ivory, red, orange]), 0, 5)
    place()
    for i in range(32):
        a = tau * i / 32
        place()
        r = u(97, 155)
        x, z = sin(a) * r, cos(a) * r
        h = u(3, 29)
        cylinder(x, -1, z, 24, 1.6, (238, 194, 115), 0, 14, 20)
        cylinder(x, -2, z, 19, h, pick([(72, 108, 148), (146, 96, 74), (187, 112, 62)]), 0, 12, 14)
        cylinder(x, h - 2, z, 15, 2, pick(leaves), 0, 12, 14)
        place(x, h, z)
        for j in range(3):
            dx = u(-8, 8)
            for k in range(4):
                lump(dx + u(-3, 3), 0, u(-9, 9), u(3, 5), u(2, 5), u(2, 5), pick(leaves), 0, 6)
            tube((dx, 0, 0), (dx + 2, 9, 0), 0.7, timber)
            for k in range(7):
                b = k * tau / 7
                col = pick(leaves)
                tube((dx + 2, 9, 0), (dx + 2 + 4 * cos(b), 11, 4 * sin(b)), 1.24, col, 0, 5, 1.25)
                tube(
                    (dx + 2 + 4 * cos(b), 11, 4 * sin(b)),
                    (dx + 2 + 8 * cos(b), 7.6, 8 * sin(b)),
                    1.25,
                    col,
                    0,
                    5,
                    0,
                )
    place()
    for j in range(13):
        x, z = u(-90, 90), u(-86, -64)
        lump(x, 1, z, 5, u(2, 6), 4, (125, 98, 93))
        lump(x, 4, z, 6, 3, 5, pick(leaves))
    for i in range(5):
        balloon(45 * i - 90, -150, u(25, 57))


def hare():
    # A little sky courier with oversized flying goggles, ear tips, scarf and pack.
    cream = (255, 222, 168)
    jacket = (254, 94, 34)
    for s in (-1, 1):
        tube((0, 5, s * 1.2), (0, 1.4, s * 1.2), 1.06, navy, LEG, 9)
        box(0.57, 0.4, s * 1.2, 3.54, 1.5, 2.1, jacket, LEG)
        box(0.57, 0, s * 1.2, 3.6, 0.47, 2.19, ivory, LEG)
        tube((0, 6.6, s * 1.73), (1, 4.54, s * 2.83), 0.84, jacket, ARM, 9)
        lump(1, 4.5, s * 2.83, 1.12, 1.08, 1.2, cream, ARM)
        tube((-0.24, 11.38, s * 1.32), (-1.73, 15.92, s * 1.83), 0.8, cream, EAR, 9, 0.59)
        tube((-1.73, 15.92, s * 1.83), (-2.01, 16.75, s * 1.93), 0.59, navy, EAR, 9, 0.37)
        tube((-1.55, 14.55, s * 2.17), (-0.31, 11.98, s * 1.85), 0.42, red, EAR)
    cylinder(0, 3.55, 0, 2.57, 3.97, jacket, 0, 12, 1.94)
    box(-2.48, 4.39, 0, 1.88, 3.48, 3.24, timber)
    box(-2.91, 6.14, 0, 1.46, 1.45, 3.44, orange)
    cylinder(0, 7.36, 0, 2.56, 1, teal)
    lump(0.1, 10.15, 0, 3.44, 3.46, 3.62, cream, 0, 12, 0.015)
    lump(2.51, 9.28, 0, 1.36, 1.47, 2.3, ivory)
    lump(3.82, 9.6, 0, 0.62, 0.48, 0.56, navy)
    cylinder(0, 10.38, 0, 3.45, 1.22, navy)
    for s in (-1, 1):
        tube((2.35, 10.88, s * 1.42), (3.25, 10.88, s * 2.12), 1.47, orange, 0, 14)
        tube((3.25, 10.88, s * 2.12), (3.55, 10.88, s * 2.28), 1.17, navy, VISOR, 14)
    tube((-1, 7.98, 0), (-6, 7.03, 1), 0.64, teal, EAR, 6, 0.41)


if __name__ == "__main__":
    path = Path("src/demos/diorama.goose")
    text = path.read_text()
    for i, name in enumerate(("meadow", "harbour", "orchard", "quay", "alpine", "garden")):
        rng.seed(i + 313)
        if name == "garden":
            islands()
        else:
            raceway(name)
        static = len(vertices)
        if name == "garden":
            hare()
        else:
            vehicle(i < 3)
        count = len(vertices) - static
        rows = write_mesh(name)
        text = re.sub(
            rf"let {name.upper()} = Set .*?;",
            f"let {name.upper()} = Set {{ {static}, {count}, {rows}, {i} }};",
            text,
        )
    path.write_text(text)
