"""Generate a mirrorless camera in its assembled pose. Material bits identify moving assemblies."""

import re
from math import cos, pi, sin, tau
from pathlib import Path
from random import Random

from landscapes import box, quad, vertices, write_mesh

black = (28, 30, 39)
ebony = (13, 14, 21)
wrap = (65, 48, 44)
silver = (186, 188, 192)
brass = (224, 148, 60)
titanium = (92, 98, 110)
white = (239, 236, 215)
red = (215, 34, 21)
glass = (14, 126, 207)
board = (12, 87, 72)
sensor = (20, 210, 182)
led = (118, 238, 165)
rng = Random(72)


# All profiles face the lens axis (+Z) unless mounted on the top plate.
def profile(x, y, z, levels, c, group, top=False, facets=80, rect=False):
    prev = None
    for depth, w, h, r in levels:
        pts = []
        for i in range(facets):
            a = tau * i / facets
            if rect:
                corner = i // (facets // 4)
                a = (corner + (i % (facets // 4)) / (facets // 4 - 1)) * pi / 2
                u = (w - r) * (1 if corner in [0, 3] else -1) + r * cos(a)
                v = (h - r) * (1 if corner < 2 else -1) + r * sin(a)
            else:
                u, v = w * cos(a), h * sin(a)
            pts.append((x + u, y + depth, z - v) if top else (x + u, y + v, z + depth))
        if prev:
            for i in range(facets):
                quad(prev[i - 1], prev[i], pts[i], pts[i - 1], c, group)
        prev = pts


def block(x, y, z, w, h, d, c, group, r=0.22):
    if min(w, h, d) < 0.61:
        box(x, y - h / 2, z, w, h, d, c, group)
        return
    r = min(w * 0.45, h * 0.45, r)
    edge = min(0.28, r * 0.6, d * 0.24)
    levels = [
        (-d / 2, 0.001, 0.001, 0),
        (-d / 2, w / 2 - edge, h / 2 - edge, r - edge),
        (-d / 2 + edge, w / 2, h / 2, r),
        (d / 2 - edge, w / 2, h / 2, r),
        (d / 2, w / 2 - edge, h / 2 - edge, r - edge),
        (d / 2, 0.001, 0.001, 0),
    ]
    profile(x, y, z, levels, c, group, facets=20 if r > 0.5 else 8, rect=True)


def ring(z, r, width, c, group, hole=0, x=0, y=0, top=False):
    bevel = min(0.32, width * 0.24, (r - hole) * 0.33)
    outer = [
        (-width / 2, hole),
        (-width / 2, r - bevel),
        (-width / 2 + bevel, r),
        (width / 2 - bevel, r),
        (width / 2, r - bevel),
        (width / 2, hole),
    ]
    if hole:
        outer.append((-width / 2, hole))
    profile(x, y, z, [(d, a, a, 0) for d, a in outer], c, group, top, 80 if r > 5 else 24 if r > 1 else 10)


def screw(x, y, z, g):
    ring(z, 0.68, 0.38, silver, g, x=x, y=y)
    block(x, y, z + 0.2, 0.88, 0.17, 0.1, ebony, g)
    block(x, y, z + 0.2, 0.17, 0.88, 0.1, ebony, g)


def dial(x, z, y, r, h, g):
    ring(z, r, h, black, g, x=x, y=y, top=True)
    ring(z, r - 0.34, 0.38, silver, g, x=x, y=y + h / 2, top=True)
    for i in range(40):
        a = tau * i / 40
        block(x + r * cos(a), y, z + r * sin(a), 0.25, h * 0.8, 0.25, titanium, g)
        if i % 4 == 0:
            ring(
                z + (r - 1) * sin(a),
                0.27,
                0.1,
                black,
                g,
                x=x + (r - 1) * cos(a),
                y=y + h / 2 + 0.24,
                top=True,
            )


def body():
    # A hollow chassis leaves an uninterrupted optical path to the sensor.
    for sign in (-1, 1):
        block(22.5 * sign, -1, 0, 20, 34, 15, black, 0, 2)
        block(22.5 * sign, -1, 7.46, 19, 30, 1.3, wrap, 0, 1.2)
        block(0, -1 + 14 * sign, 0, 27, 6, 15, black, 0)
        block(0, -1 + 14 * sign, 7.48, 27, 6, 1.15, wrap, 0)
        ring(1, 1.9, 1.5, silver, 0, 0.94, sign * 33, 11)
        screw(sign * 29, 12, 8.2, 0)
    block(-25, -1, 9, 13, 31, 9, black, 0, 3.8)
    block(-25, -1, 12.8, 11, 29, 2.4, wrap, 0, 2.5)
    block(0, -17.5, 0, 65, 3, 15.2, silver, 0, 1.42)
    block(0, -15.8, 0, 64.7, 0.55, 15.3, titanium, 0)
    ring(8.42, 1.36, 0.62, red, 0, x=19, y=10)
    ring(8.65, 2.25, 1.4, titanium, 0, x=20, y=-7)
    ring(9.4, 1.75, 0.48, black, 0, x=20, y=-7)
    ring(8.3, 16.3, 2, black, 0, 13.8)
    ring(9.1, 14.2, 1.8, silver, 1, 11.9)
    ring(10, 12.25, 0.78, brass, 1, 11.4)
    for i in range(6):
        screw(13.13 * cos(tau * i / 6), 13.13 * sin(tau * i / 6), 10, 1)
    for i in range(9):
        a = i * 0.102 - 1.98
        ring(10.47, 0.40, 0.39, brass, 1, x=11.4 * cos(a), y=11.4 * sin(a))


def top_plate():
    block(0, 17.8, 0, 64.6, 5.6, 15.55, silver, 2, 1.1)
    block(0, 15, 0, 64.5, 0.4, 15.65, black, 2)
    block(0, 21, 0, 22, 6, 15.6, titanium, 2, 2)
    block(0, 22, 0, 20.8, 6, 15.8, silver, 2, 2)
    block(0, 25.3, 0, 10, 0.88, 9, black, 2)
    for s in (-1, 1):
        block(s * 4.6, 25.8, 0, 1.1, 1, 9, silver, 2)
    block(0, 21, -8.6, 14, 8, 2.8, black, 2, 2.1)
    block(0, 21, -10.2, 10, 5.5, 0.9, glass, 2, 1)
    dial(21, 0, 22.2, 5.6, 3.4, 2)
    dial(-14, -2, 21.8, 3.5, 2.6, 2)
    ring(2.4, 3.45, 1.75, titanium, 2, x=-25, y=21.5, top=True)
    ring(2.4, 2.45, 1.4, red, 2, x=-25, y=22.5, top=True)
    for i in range(3):
        block(-21 + i * 2, 18, 7.8, 1, 1, 0.6, black, 2)
    for s in (-1, 1):
        ring(1, 0.63, 7.5, silver, 3, x=29 * s, y=17.4, top=True)
        ring(1, 1.32, 0.56, titanium, 3, x=29 * s, y=21.15, top=True)
    # Raised enamel wordmark.
    letters = [(4, 4, 4, 4, 7), (5, 5, 5, 5, 7), (17, 27, 21, 17, 17), (7, 4, 6, 4, 7), (9, 13, 11, 9, 9)]
    x = -7.0
    for char in letters:
        cols = max(char).bit_length()
        for row, v in enumerate(char):
            for col in range(cols):
                if (v >> (cols - 1 - col)) & 1:
                    block(x + col * 0.62, 23 - row * 0.69, 7.98, 0.59, 0.65, 0.25, ebony, 2)
        x += (cols + 1) * 0.62


def electronics():
    # Sensor, flex, populated PCB, then display and rear controls.
    block(0, 0, -6, 32, 23, 2, black, 4, 1)
    block(0, 0, -4.8, 27, 19, 0.68, brass, 4)
    block(0, 0, -4.34, 25, 17, 0.4, ebony, 4)
    block(0, 0, -4, 23.5, 15.5, 0.48, sensor, 4)
    for x in (-14.6, 14.6):
        for y in (-10, 10):
            screw(x, y, -4.9, 4)
    block(0, -0.8, -7.7, 60, 30, 1.1, board, 5, 1.45)
    for j in range(29):
        y = j - 15
        block(0, y, -7.08, rng.uniform(30, 58), 0.13, 0.08, (46, 136, 92), 5)
    for j in range(4):
        for i in range(7):
            x = -24 + i * 8
            y = -11 + j * 7
            for k in range(6):
                block(x - 2 + k * 0.8, y, -6.8, 0.4, 5.9, 0.45, brass, 5)
            block(x, y, -6.35, rng.uniform(3.2, 6.1), 4.4, 1.2, black, 5)
            block(x - 1, y + 1, -5.7, 0.52, 0.52, 0.14, white, 5)
    block(-12, 10, -6, 7, 9, 0.5, (212, 99, 29), 5)
    for i in range(7):
        block(-15 + i, 11, -5.7, 0.33, 6, 0.1, brass, 5)
    block(0, -1, -10, 64, 33, 3.7, black, 6, 1.9)
    block(6, -1, -12, 45, 29, 1.25, titanium, 6, 1.7)
    block(6, -1, -12.84, 42, 26, 0.7, ebony, 6, 1.2)
    block(6, -1, -13.21, 39, 23, 0.4, (16, 41, 71), 6, 1.2)
    ring(-12.2, 5, 1.4, titanium, 6, x=-24, y=-3)
    ring(-13, 3, 1.4, black, 6, x=-24, y=-3)
    for j in range(3):
        ring(-12, 1.7, 1.5, red if not j else silver, 6, x=-28 + 5 * j, y=9)
    for s in (-1, 1):
        screw(27 * s, 12, -7.92, 6)


def lens():
    ring(11.25, 13, 2.0, titanium, 7, 10)
    ring(14, 15.3, 4, black, 7, 10.8)
    ring(14, 15.55, 0.59, brass, 7, 13.1)
    ring(17.2, 14.1, 2.6, ebony, 8, 9.3)
    ring(17.6, 10.3, 2.1, glass, 8)
    ring(19.2, 14.5, 1.1, titanium, 9, 11.3)
    for i in range(9):
        a = i * tau / 9

        def blade(da, r, a=a):
            return (r * cos(a + da), r * sin(a + da), 19.6)

        quad(blade(0, 12), blade(0.71, 12), blade(1.11, 4.7), blade(0.4, 4.7), black, 9)
        quad(blade(0, 12), blade(0.04, 12), blade(0.44, 4.7), blade(0.4, 4.7), titanium, 9)
    ring(24.2, 16, 8.6, black, 10, 12.9)
    ring(27.5, 16.41, 0.84, silver, 10, 14.6)
    for i in range(100):
        a = tau * i / 100
        block(16 * cos(a), 16 * sin(a), 23.65, 0.42, 0.42, 5.8, titanium, 10)
    ring(30, 15.75, 2.8, ebony, 11, 11.4)
    ring(31.3, 14.7, 0.39, titanium, 11, 14.35)
    ring(31.4, 12.7, 0.37, brass, 11, 12.1)
    ring(30.1, 11.99, 2.4, glass, 11)
    for j in range(48):
        a = tau * j / 48
        if j % 12 > 6:
            continue
        ring(31.5, 0.26, 0.24, white, 11, x=13.54 * cos(a), y=13.54 * sin(a))


if __name__ == "__main__":
    body()
    top_plate()
    electronics()
    lens()
    # Local bounds for fitting all twelve groups in the viewport at any rotation.
    bounds = []
    for group in range(12):
        points = [
            (x / 128 - 256, (y % 4096) / 32 - 32, z / 128 - 256)
            for x, y, z, _ in vertices
            if y // 4096 == group
        ]
        bounds.append([round(v, 2) for axis in zip(*points) for v in (min(axis), max(axis))])
    count = len(vertices)
    rows = write_mesh("lumen")
    file = Path("src/demos/exploded_view.goose")
    s = file.read_text()
    for key, value in [("COUNT", count), ("ROWS", rows)]:
        s = re.sub(rf"let {key} = \d+;", f"let {key} = {value};", s)
    data = ",\n    ".join("Bounds { " + ", ".join(map(str, row)) + " }" for row in bounds)
    s = re.sub(r"let BOUNDS = \[.*?\];", "let BOUNDS = [\n    " + data + ",\n];", s, flags=re.DOTALL)
    file.write_text(s)
