"""Bake the meadow, old gatehouse and woodland around the formation lesson."""

import struct
from math import cos, sin, tau
from pathlib import Path
from random import choice, seed, uniform

import numpy as np
from PIL import Image, ImageDraw

DEST = Path("src/engine/art/meshes")
seed(272)
vertices = bytearray()
indices = []


def road(z):
    return 80 + 14 * np.sin(0.052 * z + 1.15) - 6 * np.cos(z * 0.096)


def meadow():
    # Break the two wheel tracks up at several scales, down to individual stones.
    rng = np.random.default_rng(42)
    size = 1024

    def noise(n):
        grain = rng.standard_normal((n, n), dtype=np.float32)
        return np.asarray(
            Image.fromarray(grain).resize((size, size), Image.Resampling.BICUBIC)
        )

    z, x = np.mgrid[:size, :size] / 4.0
    z -= 72
    x -= 48
    fine = noise(800)
    broad = noise(14)
    flecks = noise(155)
    turf = 0.55 + 0.23 * broad + 0.13 * noise(37) + 0.07 * flecks + 0.043 * fine
    grass = np.array([52, 94, 67]) + np.clip(turf, 0, 1.3)[..., None] * [122, 83, 4]
    dx = abs(x - road(z) + 1.4 * noise(16) + 0.42 * flecks + 0.2 * fine)
    wheel = np.exp(-((dx - 3) ** 2) * 0.75)
    dust = np.clip(
        2.4
        - dx * 0.29
        + wheel * 0.7
        + 0.4 * flecks
        + 0.17 * fine
        - 0.37 * np.maximum(0, 2 - dx),
        0,
        1,
    )
    gravel = (
        np.array([192, 145, 86])
        + (9 * broad + 7 * flecks + 6 * fine - 15 * wheel)[..., None]
    )
    mix = grass + (gravel - grass) * dust[..., None]
    pixels = (np.clip(mix, 0, 255) // 6 * 6).astype("uint8")
    img = Image.fromarray(pixels)
    draw = ImageDraw.Draw(img)
    for _ in range(16500):
        i, j = int(uniform(0, size)), int(uniform(0, size))
        tint = choice([0.77, 1.16, 1.21, 0.88])
        col = tuple(min(255, int(v * tint)) for v in pixels[j, i])
        draw.line((i, j, i + choice([1, 2, 3]), j + choice([0, 1, -1])), col)
    img.quantize(128).save(DEST / "marchfield.png", optimize=True)


def height(x, z):
    edge = max(0, abs(x - 80) - 106, abs(z - 54) - 65)
    return min(edge / 68, 1) * (
        20 + 9 * sin(x * 0.057) + 12 * cos(z * 0.083) + 6 * sin(x * 0.08 + z * 0.06)
    )


def point(x, y, z, color, light=1):
    index = len(vertices) // 12
    a, b, c = (round((q + 256) * 100) for q in (x, y, z))
    rgb = [min(255, round(k * light)) for k in bytes.fromhex(color)]
    vertices.extend(
        [
            a >> 8,
            b >> 8,
            c >> 8,
            int(color == "ffffff"),
            a & 255,
            b & 255,
            c & 255,
            0,
            *rgb,
            0,
        ]
    )
    return index


def join(a, b, start=0):
    for i in range(start, len(a)):
        indices.extend([a[i - 1], a[i], b[i], a[i - 1], b[i], b[i - 1]])


def tower(x, y, z, w, h, d, color, n=4, taper=1, rough=0):
    bottom, top = [], []
    for i in range(n):
        a = (i + 0.5) * tau / n
        s = 1 + uniform(-rough, rough)
        dx, dz = w * cos(a) * s, d * sin(a) * s
        bottom.append(point(x + dx, y, z + dz, color, 0.68))
        top.append(
            point(
                x + dx * taper,
                y + h * (1 + uniform(-rough, rough) * 0.6),
                z + dz * taper,
                color,
            )
        )
    join(bottom, top)
    for i in range(2, n):
        indices.extend([top[0], top[i - 1], top[i]])


def gate():
    z = -21
    x = float(road(z))
    stone = "b69b80"
    for side in (-1, 1):
        cx = x + side * 13
        tower(cx, -4, z, 8, 24, 8, stone, 10)
        for y in (4, 16, 19):
            tower(cx, y, z, 8.7, 1.2, 8.7, "d2b88e", 10)
        tower(cx, 20, z, 9, 10, 9, "394469", 10, 0.06)
        tower(cx, 29, z, 0.34, 5, 0.34, "f8c679")
        tower(cx + 2.6, 32, z, 3.8, 2, 0.4, "c33136")
        for a in range(10):
            t = a * tau / 10
            tower(cx + 7.7 * cos(t), 10, z + 7.7 * sin(t), 0.7, 3.5, 0.7, "302d45")
        tower(x + side * 40, -4, z, 33, 14, 4, stone)
        for j in range(12):
            tower(x + side * (21 + j * 3.7), 10, z, 1.5, 2, 4, stone)
        for j in range(4):
            tower(x + side * (5 - j * 0.6), 6 + j, z, 1.6, 1.1, 4, stone)
    tower(x, 10, z, 11, 5, 4, stone)
    for j in range(5):
        tower(x + 3.1 * (j - 2), 15, z, 1.3, 1.7, 4, "d6bd94")


def tree(x, z, h):
    y = height(x, z) - 1
    tower(x, y - 1, z, h * 0.058, h * 0.67, h * 0.058, "5c3a3b", 5, 0.53)
    if uniform(0, 1) < 0.57:
        color = choice(["245847", "286354", "366f4e", "184746"])
        for j in range(4):
            w = h * (0.27 - j * 0.044)
            tower(x, y + h * (0.2 + 0.15 * j), z, w, 0.39 * h, w, color, 7, 0.035, 0.23)
    else:
        color = choice(["e4771a", "cb5414", "eda422", "89a231", "82a239"])
        for j in range(6):
            a = tau * j / 5
            size = h * uniform(0.15, 0.23)
            offset = h * 0.20 if j < 5 else 0
            u, v = x + cos(a) * offset, z + sin(a) * offset
            base = y + h * (uniform(0.3, 0.48) if j < 5 else 0.57)
            tower(u, base, v, size, size * 1.3, size, color, 6, 1.15, 0.24)
            tower(
                u, base + size, v, size * 1.19, size, size * 1.19, color, 6, 0.45, 0.21
            )


def scene():
    last = []
    for z in range(-202, 315, 6):
        row = [point(x, height(x, z), z, "ffffff") for x in range(-176, 340, 6)]
        if last:
            join(last, row, 1)
        last = row
    gate()
    for _ in range(395):
        x, z = uniform(-99, 259), uniform(-111, 210)
        if (
            abs(x - 80) < 83
            and -4 < z < 114
            or abs(x - road(z)) < 17
            or abs(z + 21) < 13
            and abs(x - 80) < 64
        ):
            continue
        # Leave room for the eight-file wheel at each edge of the field.
        if -4 < z < 114:
            x = max(x, 201) if x > 80 else min(x, -41)
        if abs(x - 80) < 103 and z >= 114:
            z = max(z, 139)
        tree(x, z, uniform(13, 37))
    for side in (-1, 1):
        for i in range(5):
            x = 80 + side * uniform(67, 78)
            z = uniform(-5, 5) if i < 3 else uniform(119, 127)
            tree(x, z, uniform(11, 21))
        # Remnants of the roadside wall and tumbled stone.
        for j in range(10):
            x = 80 + side * (33 + 4 * j)
            z = 2 + j * 0.7
            for k in range(choice([0, 1, 1, 2, 3])):
                tower(x - k * 0.5, k * 1.9, z, 2.77, 1.9, 2.1, "918375")
        for j in range(75):
            x = 80 + side * uniform(27, 95)
            z = choice([uniform(-5, 11), uniform(100, 124)])
            size = uniform(0.6, 3)
            tower(
                x,
                height(x, z) - 0.35,
                z,
                size,
                size * 0.8,
                size * 0.8,
                choice(["767070", "736258", "898062"]),
                6,
                0.65,
                0.29,
            )
    for _ in range(1480):
        x, z = uniform(-4, 164), uniform(-10, 120)
        if abs(x - road(z)) < 7:
            continue
        color = choice(["89ad41", "bfd04a", "d6c44b", "819332", "72982a"])
        h = uniform(0.45, 1.6)
        for i in range(4):
            u, v = x + uniform(-1, 1), z + uniform(-1, 1)
            indices.extend(
                [
                    point(u - 0.27, 0, v, color, 0.47),
                    point(u + 0.27, 0, v + 0.22, color, 0.48),
                    point(
                        u + uniform(-0.65, 0.65), h * uniform(0.5, 1.5), v, color, 1.25
                    ),
                ]
            )
        if uniform(0, 1) < 0.15:
            tower(
                x, h * 0.6, z, 0.43, 0.45, 0.5, choice(["ffbc24", "fff6cd", "fa6730"])
            )
    # Stone coping and buttresses on the approach to the gate.
    for sign in (-1, 1):
        cx = float(road(-21))
        tower(cx + sign * 40, 9.7, -21, 33, 0.85, 4.7, "ebc699")
        for i in range(5):
            x = cx + sign * (24 + i * 9)
            tower(x, -1, -18, 2, 10.5, 2, "bca68d", taper=0.75)
            tower(x, 8.6, -18, 1.9, 1, 1.9, "edcd9c")
    n = len(vertices) // 12
    print(n, "vertices")
    (DEST / "marchfield.bin").write_bytes(
        struct.pack("<I", n) + vertices + struct.pack(f"<{len(indices)}H", *indices)
    )


if __name__ == "__main__":
    scene()
    meadow()
