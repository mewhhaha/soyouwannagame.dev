"""Model the Lumen camera in its assembled pose. Dimensions are half millimetres."""

import re
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

from landscapes import box, quad, vertex, vertices, write_mesh
from PIL import Image, ImageDraw, ImageFont


# Red selects the finish in FINISH. Green and blue carry octahedral normals.
# Reserve (0, 0) for small flat faces that can use the triangle normal.
def finish(index):
    return index, 0, 0


(
    black,
    ebony,
    wrap,
    silver,
    brass,
    titanium,
    white,
    red,
    glass,
    board,
    sensor,
    copper,
    scale,
    screen,
    rubber,
    steel,
    print_ring,
    dial_face,
    brand,
    drum,
    flint,
    iris,
    chip,
    backglass,
    mode,
    pcb_back,
) = map(finish, range(1, 27))
rng = Random(72)


def normal(c, x, y, z):
    length = abs(x) + abs(y) + abs(z)
    if not length:
        return c
    x, y = x / length, y / length
    if z < 0:
        x, y = (
            (1 - abs(y)) * (1 if x >= 0 else -1),
            (1 - abs(x)) * (1 if y >= 0 else -1),
        )
    return c[0], round(128 + 127 * x), round(128 + 127 * y)


# Sweep a section along a circle or rounded rectangle. Smooth around the
# perimeter but preserve the normal breaks at every machined shoulder.
def profile(x, y, z, levels, c, group, top=False, facets=80, rect=False):
    prev = None
    last_d = last_w = 0
    for depth, w, h, radius in levels:
        pts = []
        for i in range(facets):
            a = tau * i / facets
            if rect:
                k, t = divmod(i, facets // 4)
                a = (k + t / (facets // 4 - 1)) * pi / 2
                u = (w - radius) * (1 if k in [0, 3] else -1) + radius * cos(a)
                v = (h - radius) * (1 if k < 2 else -1) + radius * sin(a)
            else:
                u, v = w * cos(a), h * sin(a)
            p = (x + u, y + depth, z - v) if top else (x + u, y + v, z + depth)
            pts.append((p, cos(a), sin(a)))
        if prev:
            dz, dr = depth - last_d, w - last_w

            def shade(point, dz=dz, dr=dr):
                p, dx, dy = point
                n = (dz * dx, -dr, -dz * dy) if top else (dz * dx, dz * dy, -dr)
                return p, normal(c, *n)

            for i in range(facets):
                a, b, d, e = map(shade, (prev[i - 1], prev[i], pts[i], pts[i - 1]))
                # End caps converge on a single point in the packed grid.
                if a[0] != b[0]:
                    for point, attrs in (a, b, d):
                        vertex(point, attrs, group)
                if d[0] != e[0]:
                    for point, attrs in (a, d, e):
                        vertex(point, attrs, group)
        prev = pts
        last_d, last_w = depth, w


def block(x, y, z, w, h, d, c, group, r=0.22, top=False):
    if min(w, h, d) < 0.91 and r < 0.5:
        box(x, y - h / 2, z, w, h, d, c, group)
        return
    if top:
        h, d = d, h
    r = min(w * 0.45, h * 0.45, r)
    edge = min(0.34, r * 0.6, d * 0.24)
    levels = [(-d / 2, 0, 0, 0)]
    for s in (-1, 1):
        for f, inset in (
            ((0, 1), (0.26, 0.36), (1, 0))
            if s == -1
            else ((1, 0), (0.26, 0.36), (0, 1))
        ):
            cut = edge * inset
            levels.append((s * (d / 2 - edge * f), w / 2 - cut, h / 2 - cut, r - cut))
    levels.append((d / 2, 0, 0, 0))
    profile(x, y, z, levels, c, group, top, facets=36 if r > 1 else 12, rect=True)


def ring(z, r, width, c, group, hole=0, x=0, y=0, top=False):
    bevel = min(0.26, width * 0.24, (r - hole) * 0.33)
    outer = [
        (-width / 2, hole),
        (-width / 2, r - bevel),
        (-width / 2 + bevel, r),
        (width / 2 - bevel, r),
        (width / 2, r - bevel),
        (width / 2, hole),
    ]
    if r < 1.6:
        outer = [outer[0], (-width / 2, r), (width / 2, r), outer[-1]]
    if hole:
        outer.append((-width / 2, hole))
    profile(
        x,
        y,
        z,
        [(d, a, a, 0) for d, a in outer],
        c,
        group,
        top,
        96 if r > 8 else 44 if r > 2 else 12 if r > 0.59 else 8,
    )


def screw(x, y, z, g, top=False, size=0.64):
    def disc(offset, r, w, c):
        ring(
            z if top else z + offset,
            r,
            w,
            c,
            g,
            x=x,
            y=y + offset if top else y,
            top=top,
        )

    disc(0, size * 1.22, 0.16, ebony)
    disc(0.08, size, 0.19, steel)
    for w, h in ((0.22, 1.42), (1.42, 0.22)):
        if top:
            block(x, y + 0.176, z, size * w, 0.046, size * h, ebony, g)
        else:
            block(x, y, z + 0.176, size * w, size * h, 0.046, ebony, g)


def dial(x, z, y, r, h, g):
    ring(z, r + 0.22, 0.47, ebony, g, x=x, y=y - h / 2, top=True)
    ring(z, r, h, black, g, x=x, y=y, top=True)
    ring(z, r - 0.09, 0.36, steel, g, x=x, y=y + h / 2 - 0.16, top=True)
    ring(
        z,
        r - 0.31,
        0.22,
        dial_face if x > 0 else mode,
        g,
        x=x,
        y=y + h / 2 + 0.03,
        top=True,
    )
    for i in range(56):
        a = tau * i / 56
        block(x + r * cos(a), y, z + r * sin(a), 0.21, h * 0.72, 0.21, titanium, g)


def body():
    # The upper and lower rails join the two cheeks behind a continuous
    # leatherette skin. Keep a clear opening through to the sensor.
    for sign in (-1, 1):
        block(22.55 * sign, -1, 2.45, 20, 33.4, 11.1, black, 0, 3.2, True)
        block(0, sign * 13.9 - 0.7, 2.45, 27, 5.9, 11.1, black, 0, 0.32, True)
        block(25 * sign, -1, 2.45, 15.46, 30.8, 11.56, wrap, 0, 3.12, True)
        # Return the side skins around the sensor and board cavity.
        block(31.51 * sign, -1, -4.13, 2.44, 30.74, 8.2, wrap, 0, 0.81, True)
        block(31.51 * sign, 15.15, -3.6, 2.44, 1.08, 9, black, 0, 0.36, True)
        block(0, 14.91 if sign > 0 else -16.38, -5.56, 62, 1.22, 5.67, black, 0, 0.28)
        block(32.75 * sign, 10, 0, 1.3, 3.7, 4.7, titanium, 0, 0.52)
        ring(0, 1.72, 1.45, steel, 0, 0.76, sign * 33.8, 10)
        screw(sign * 29, 13.2, 8.25, 0)
        screw(sign * 24, 15.6, -4, 0, True)
        block(sign * 23, 15.73, 1, 7.8, 0.22, 4.8, ebony, 0)
        for k in range(6):
            block(sign * 23 + k - 0.25 * 10, 15.88, 1, 0.55, 0.16, 3, brass, 0)
    # Front face with an opening cut around the lens.
    for i in range(128):

        def edge(j):
            a = tau * j / 128
            x, y = cos(a), sin(a)
            r = min(28 / abs(x or 0.001), (14.4 if y > 0 else 16.4) / abs(y or 0.001))
            return (x * r, y * r, 8.24), (x * 14.1, y * 14.1, 8.24)

        a, b = edge(i)
        d, e = edge(i + 1)
        quad(a, b, e, d, wrap, 0)
    block(-25, -1, 9.3, 14, 30.8, 10.6, rubber, 0, 4.65, True)
    block(-25, -1, 10.1, 13.95, 29.3, 10.3, wrap, 0, 4.55, True)
    block(-25, 13.7, 10.1, 13.9, 2, 10.3, black, 0, 4.55, True)
    block(0, -17.45, 0, 65.35, 2.95, 16.15, silver, 0, 3.25, True)
    block(0, -16, 0, 65.46, 0.56, 16.38, ebony, 0, 3.3, True)
    block(-22, -18.96, 0, 14, 0.14, 10, titanium, 0)
    ring(0, 2.73, 0.26, steel, 0, 1.46, 0, -18.97, True)
    ring(8.36, 1.53, 0.39, ebony, 0, x=19, y=10)
    ring(8.62, 1.22, 0.35, red, 0, x=19, y=10)
    ring(8.65, 2.3, 1.4, steel, 0, x=19, y=-7)
    ring(9.4, 1.74, 0.44, black, 0, x=19, y=-7)
    ring(8.28, 16.1, 2.14, black, 0, 13.8)
    ring(9.24, 15.5, 0.32, titanium, 0, 14.4)
    ring(9.48, 14.26, 1.66, silver, 1, 11.9)
    ring(10.24, 12.25, 0.51, brass, 1, 11.4)
    for i in range(6):
        screw(13.13 * cos(tau * i / 6), 13.13 * sin(tau * i / 6), 10.32, 1)
    for i in range(9):
        a = i * 0.102 - 1.98
        ring(10.47, 0.40, 0.39, brass, 1, x=11.4 * cos(a), y=11.4 * sin(a))


def top_plate():
    block(0, 17.92, 0, 65.4, 5, 16.4, silver, 2, 3.26, True)
    block(0, 15.35, 0, 65.46, 0.6, 16.46, ebony, 2, 3.31, True)
    # Rounded shoulders of the finder above the machined top plate.
    block(0, 20.78, 0.41, 23.4, 6.6, 15.75, brand, 2, 2.64)
    block(0, 23.13, 0, 20.5, 3.14, 15.66, silver, 2, 1.55)
    block(0, 24.8, 0, 10.4, 0.62, 9.8, ebony, 2, 0.48)
    for s in (-1, 1):
        block(s * 4.85, 25.35, 0, 1.4, 1.07, 9.8, steel, 2)
        block(s * 4.46, 25.98, 0, 2.08, 0.38, 9.8, steel, 2)
        screw(s * 8, 24.74, 2, 2, True, 0.48)
    for i in range(5):
        ring(-2, 0.35, 0.17, brass, 2, x=(i - 2) * 1.24, y=25.14, top=True)
    ring(1.25, 1.13, 0.14, steel, 2, x=0, y=25.14, top=True)
    block(0, 21, -8.6, 14.5, 8, 2.8, rubber, 2, 2.1)
    block(0, 21, -10.05, 10.8, 6, 0.86, black, 2, 1.4)
    block(0, 21, -10.48, 9.5, 5, 0.28, backglass, 2, 1)
    dial(21, 0, 22.26, 5.7, 3.46, 2)
    dial(-15, -1.7, 21.93, 3.74, 2.75, 2)
    ring(2.4, 3.65, 1.66, titanium, 2, x=-25, y=21.14, top=True)
    ring(2.4, 3.42, 0.64, steel, 2, x=-25, y=21.77, top=True)
    ring(2.4, 2.78, 0.48, ebony, 2, x=-25, y=22, top=True)
    ring(2.4, 2.45, 0.95, red, 2, x=-25, y=22.5, top=True)
    ring(2.4, 0.93, 0.12, black, 2, x=-25, y=22.98, top=True)
    ring(8.24, 1.52, 0.25, titanium, 2, x=-16, y=18)
    ring(8.41, 1.12, 0.22, backglass, 2, x=-16, y=18)
    for i in range(6):
        block(13.54 + i * 0.8, 18, 8.21, 0.34, 1.4, 0.08, ebony, 2)
    for s in (-1, 1):
        screw(s * 29, 20.5, -4, 2, True, 0.52)
        ring(1, 0.63, 7.5, steel, 3, x=29 * s, y=17.4, top=True)
        ring(1, 1.32, 0.56, titanium, 3, x=29 * s, y=21.15, top=True)
        for k in range(9):
            ring(1, 0.72, 0.16, titanium, 3, x=29 * s, y=14 + k * 0.47, top=True)
        screw(s * 29, 21.42, 1, 3, True, 0.84)


def electronics():
    block(0, 0, -6, 32, 23, 2, titanium, 4, 1.4)
    block(0, 0, -4.88, 28, 20, 0.78, ebony, 4, 0.9)
    block(0, 0, -4.5, 26.8, 18.75, 0.45, brass, 4)
    block(0, 0, -4.25, 25, 17, 0.4, black, 4)
    block(0, 0, -3.96, 23.5, 15.5, 0.36, sensor, 4)
    block(0, 0, -7.07, 24, 16, 0.22, chip, 4)
    for s in (-1, 1):
        for i in range(34):
            block(-11.55 + i * 0.7, s * 9.1, -4.25, 0.4, 0.7, 0.14, steel, 4)
        for t in (-1, 1):
            screw(14.98 * s, 10 * t, -4.96, 4, size=0.77)
        block(12.54 * s, 0, -7.13, 3, 13, 0.4, copper, 4)
        for i in range(16):
            block(12.54 * s, i * 0.72 - 5.4, -7.38, 2, 0.34, 0.15, brass, 4)
    block(0, -0.8, -7.9, 60, 30, 1.08, board, 5, 1.45)
    block(0, -0.8, -8.46, 59, 28.92, 0.1, pcb_back, 5, 0.95)
    # Processor, memory, regulators and the pads along each package.
    for x, y, w, h in [
        (-8, 1, 13, 13),
        (4, 4, 6, 9),
        (12, 4, 6, 9),
        (19, -7, 7, 8),
        (-19, 6, 4, 5),
        (-18, -6, 6, 8),
        (2, -6, 5, 5),
        (11, -6, 4, 4),
        (-8, -10, 8, 4),
    ]:
        block(x, y, -7.27, w + 0.8, h + 0.8, 0.21, ebony, 5)
        for s in (-1, 1):
            for i in range(int(h)):
                block(
                    x + s * (w / 2 + 0.24),
                    y + i - h / 2 + 0.46,
                    -7.01,
                    1.23,
                    0.43,
                    0.45,
                    steel,
                    5,
                )
        block(x, y, -6.69, w, h, 1.24, chip, 5, 0.45)
        ring(-6.02, 0.37, 0.11, titanium, 5, x=x - w * 0.5 + 1, y=y + h * 0.5 - 1)
        for j in range(3):
            block(
                x, y + 0.51 * j, -6.04, w * (0.45 - 0.05 * j), 0.18, 0.09, titanium, 5
            )
    for x, y, w, h in [(-1, 11, 16, 5.6), (24, 5, 6, 10), (-25, -4, 4, 12)]:
        block(x, y, -7, w, h, 0.64, copper, 5)
        for i in range(int(w)):
            block(x - w / 2 + 0.5 + i, y, -6.6, 0.41, h - 0.3, 0.2, brass, 5)
        block(x, y - h / 2, -6.18, w + 0.7, 1.6, 1.4, black, 5)
        block(x, y - h / 2, -5.43, w - 0.7, 0.68, 0.18, white, 5)
    for x, y in [(-26, 9), (-21, -13), (17, 11), (26, -13)]:
        ring(-7.3, 1.5, 0.28, brass, 5, x=x, y=y)
        screw(x, y, -7.14, 5, size=0.89)
        ring(-8.57, 1.55, 0.18, brass, 5, 0.87, x, y)
    for x, y, n in [
        (-17, 11, 8),
        (-22, 2, 4),
        (-3, -13, 13),
        (18, -1, 6),
        (15, 8, 4),
        (12, 11, 3),
    ]:
        for i in range(n):
            block(x + i * 1.25, y, -7, 0.74, 1.76, 0.7, steel, 5)
            block(x + i * 1.25, y, -6.89, 0.8, 1, 0.76, rng.choice([black, flint]), 5)
    block(0, -1, -10.65, 64.9, 33, 3.8, black, 6, 2.4)
    block(0, -1, -8.71, 60, 29, 0.46, titanium, 6, 1.55)
    block(5, -1, -8.42, 43, 26, 0.36, ebony, 6, 1)
    block(5, -1, -8.24, 41, 24, 0.24, flint, 6, 1)
    block(-19, 3, -8.29, 9, 10, 0.5, copper, 6)
    for j in range(9):
        block(-23 + j, 3, -7.98, 0.4, 9, 0.16, brass, 6)
    for y in [-9, 2, 9]:
        screw(-28, y, -8.43, 6)
    # Steel LCD shield with pressed ribs and a ribbon connector.
    for sign in (-1, 1):
        for i in range(4):
            block(-8 + i * 8.6, -1 + sign * 9.5, -8.07, 6.8, 0.5, 0.18, titanium, 6)
        for t in (-1, 1):
            screw(5 + sign * 19, t * 10 - 1, -8.08, 6, size=0.48)
    block(-19, -6.8, -8.24, 9.4, 6.2, 0.39, chip, 6)
    for i in range(8):
        block(-22.5 + i, -6.8, -7.95, 0.49, 4.7, 0.26, steel, 6)
    block(-19, -6.8, -7.78, 8.8, 2, 0.29, ebony, 6)
    for side in (-1, 1):
        block(side * 31.38, -1, -6.81, 2.1, 32, 4.88, black, 6, 0.98, True)
        block(0, -0.96 + side * 15.86, -6.81, 61.65, 1.35, 4.88, black, 6, 0.41)
    block(6, -1, -12.8, 45, 29, 1.25, titanium, 6, 1.7)
    block(6, -1, -13.6, 44, 28, 0.74, ebony, 6, 1.2)
    block(6, -1, -13.98, 41, 25, 0.32, screen, 6, 1.2)
    ring(-13, 5.48, 1.47, titanium, 6, x=-24, y=-3)
    ring(-13.68, 5.12, 0.84, rubber, 6, 2.52, -24, -3)
    ring(-14, 2.36, 0.74, steel, 6, x=-24, y=-3)
    ring(-14.35, 1.98, 0.33, black, 6, x=-24, y=-3)
    for j in range(4):
        a = tau * j / 4
        ring(-14.12, 0.32, 0.13, white, 6, x=-24 + 3.9 * cos(a), y=-3 + 3.9 * sin(a))
    for j in range(3):
        ring(-12.9, 2.03, 1.3, titanium, 6, x=-28 + 5 * j, y=9)
        ring(-13.49, 1.62, 0.83, red if not j else black, 6, x=-28 + 5 * j, y=9)
    for x in (-27, -21):
        ring(-12.97, 1.92, 1.3, titanium, 6, x=x, y=-12.4)
        ring(-13.58, 1.62, 0.65, black, 6, x=x, y=-12.4)
    for i in range(6):
        block(-30 + i * 1.12, 4.3, -12.58, 0.5, 1.68, 0.22, ebony, 6)
    for s in (-1, 1):
        screw(28 * s, 12, -8.38, 6)


def optic(z, radius, sag, g):
    # Convex glass visible from both sides of each floating cell.
    section = []
    for j in range(-10, 11):
        t = 1 - abs(j) / 10
        r = t * radius
        d = z + (-1 if j < 0 else 1) * sag * (1 - t * t)
        section.append((d, r, r, 0))
    profile(0, 0, 0, section, glass, g, facets=96)


def lens():
    ring(11.25, 13, 2, steel, 7, 10)
    ring(14, 15.3, 4, scale, 7, 10.8)
    ring(12.54, 15.55, 0.65, brass, 7, 13.1)
    ring(15.71, 15.4, 0.53, titanium, 7, 14)
    ring(16, 12.7, 0.34, steel, 7, 11.67)
    for i in range(5):
        screw(13.7 * cos(tau * i / 5), 13.7 * sin(tau * i / 5), 16, 7, size=0.49)
    ring(17.2, 14.1, 2.6, ebony, 8, 9.3)
    ring(18.34, 13, 0.52, titanium, 8, 11.7)
    ring(18.47, 10.3, 0.29, steel, 8, 9.58)
    ring(19.2, 14.5, 1.1, titanium, 9, 11.3)
    ring(19.72, 14.2, 0.23, black, 9, 13.8)
    for i in range(9):
        a = i * tau / 9

        def blade(da, r, a=a):
            return (r * cos(a + da), r * sin(a + da), 19.6)

        quad(
            blade(0, 12),
            blade(tau / 9, 12),
            blade(tau / 9 + 0.45, 4.7),
            blade(0.45, 4.7),
            iris,
            9,
        )
        ring(19.83, 0.48, 0.21, brass, 9, x=12.49 * cos(a), y=12.49 * sin(a))
    ring(24.2, 16, 8.6, black, 10, 12.9)
    ring(27.5, 16.33, 0.58, steel, 10, 14.6)
    ring(23.62, 16.23, 5.97, drum, 10, 15.71)
    for j in range(6):
        ring(20.8 + j * 1.25, 13.2, 0.38, ebony, 10, 12.48)
    ring(30, 15.75, 2.8, ebony, 11, 10.78)
    ring(31.3, 15.54, 0.38, steel, 11, 15.28)
    ring(31.35, 14.96, 0.38, print_ring, 11, 11.58)
    ring(31.4, 11.64, 0.24, titanium, 11, 11.3)
    for j in range(3):
        ring(30.45 + j * 0.24, 11.4, 0.14, black, 11, 10.74 + j * 0.15)


def markings():
    """Pad-printing unwrapped into horizontal strips for cylindrical and flat surfaces."""
    image = Image.new("L", (2048, 640))
    draw = ImageDraw.Draw(image)

    def line(y, text, size, spacing):
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", size)
        widths = [font.getlength(ch) for ch in text]
        x = 1024 - (sum(widths) + spacing * (len(text) - 1)) / 2
        for ch, w in zip(text, widths):
            draw.text((x, y), ch, font=font, fill=255, anchor="lm")
            x += w + spacing

    line(48, "LUMEN", 104, 12)
    line(
        141,
        "L U M E N    O P T I C S        •        1 : 1 . 8    /    3 5   m m",
        51,
        1,
    )
    line(220, "A S P H .        •        Ø 5 2        •        N º  0 2 6 3 8 1", 49, 1)
    line(
        302,
        "B   1   2   4   8   15   30   60   125   250   500   1K   2K   4K   A",
        48,
        7,
    )
    line(389, "P    S    A    M    C1    C2    C3    AUTO", 52, 16)
    line(464, "M  –  3 5", 64, 8)
    line(565, "1.8     2.8     4     5.6     8     11     16     22     A", 65, 7)
    image.save("public/art/meshes/lumen-print.png")


if __name__ == "__main__":
    markings()
    body()
    top_plate()
    start = len(vertices)
    electronics()
    # Stack the populated board behind the sensor package and the LCD
    # behind both. The lip on the back panel closes around their edges.
    for i in range(start, len(vertices)):
        x, y, z, c = vertices[i]
        recess = {4: 0, 5: 2.4, 6: 3.58}[y // 4096]
        vertices[i] = (x, y, z - round(128 * recess), c)
    lens()
    # The two glass cells are composited last, farthest first.
    opaque = len(vertices)
    optic(17.42, 10.3, 1.07, 8)
    optic(29.96, 11.99, 2.44, 11)
    # Local bounds for fitting all twelve groups in the viewport at any rotation.
    bounds = []
    for group in range(12):
        points = [
            (x / 128 - 256, (y % 4096) / 32 - 32, z / 128 - 256)
            for x, y, z, _ in vertices
            if y // 4096 == group
        ]
        bounds.append(
            [round(v, 2) for axis in zip(*points) for v in (min(axis), max(axis))]
        )
    count = len(vertices)
    rows = write_mesh("lumen")
    file = Path("src/demos/exploded_view.goose")
    s = file.read_text()
    for key, value in [
        ("OPAQUE", opaque),
        ("CELL", (count - opaque) // 2),
        ("ROWS", rows),
    ]:
        s = re.sub(rf"let {key} = \d+;", f"let {key} = {value};", s)
    data = ",\n    ".join(
        "Bounds { " + ", ".join(map(str, row)) + " }" for row in bounds
    )
    s = re.sub(
        r"let BOUNDS = \[.*?\];",
        "let BOUNDS = [\n    " + data + ",\n];",
        s,
        flags=re.DOTALL,
    )
    file.write_text(s)
