"""Bake the meadow, old gatehouse and woodland around the formation lesson."""

import struct
from math import cos, sin, tau
from pathlib import Path
from random import Random, choice, seed, uniform

import numpy as np
from PIL import Image, ImageDraw

DEST = Path("src/engine/art/meshes")
seed(272)
vertices = bytearray()
indices = []


def road(z):
    return 80 + 14 * np.sin(0.052 * z + 1.15) - 6 * np.cos(z * 0.096)


def detail():
    # In the smoke shader, moving one slice forward shifts XY by (37,17).
    rng = np.random.default_rng(116)
    grain = rng.integers(0, 256, (256, 256), dtype=np.uint8)
    next_slice = np.roll(grain, (-17, -37), axis=(0, 1))
    # The blue channel doubles as a tileable field of fine stones and grit.
    stone = Image.fromarray(np.uint8(98 + 0.24 * grain))
    draw = ImageDraw.Draw(stone)
    for x, y, size in rng.integers([0, 0, 1], [256, 256, 5], (2200, 3)):
        for i in [0, -256] if x > 248 else [0]:
            for j in [0, -256] if y > 248 else [0]:
                a, b = int(x + i), int(y + j)
                draw.ellipse(
                    (a, b, a + size, b + 0.72 * size), int(40 + grain[y, x] * 0.32)
                )
                draw.line((a, b, a + size * 0.7, b), int(145 + grain[y, x] * 0.34))
    Image.fromarray(np.stack([grain, next_slice, stone], axis=-1)).save(
        DEST / "march-noise.png"
    )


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
    # Stone fragments catch the light along the compacted edges of the track.
    for _ in range(2700):
        j = int(uniform(0, size))
        shoulder = choice([-1, 1]) * uniform(2, 8)
        i = int(4 * (road(j / 4 - 72) + 48 + shoulder))
        if dust[j, i] < 0.34:
            continue
        w = choice([1, 1, 1, 2, 2, 3])
        draw.ellipse(
            (i, j, i + w, j + w * 0.7),
            choice([(109, 83, 56), (146, 106, 65), (166, 123, 75)]),
        )
        draw.line((i, j, i + w * 0.66, j), choice([(214, 165, 116), (232, 193, 137)]))
    img.quantize(128).save(DEST / "marchfield.png", optimize=True)


def height(x, z):
    edge = max(0, abs(x - 80) - 106, abs(z - 54) - 65)
    return min(edge / 68, 1) * (
        20 + 9 * sin(x * 0.057) + 12 * cos(z * 0.083) + 6 * sin(x * 0.08 + z * 0.06)
    )


def point(x, y, z, color, light=1, material=0, uv=(0, 0)):
    index = len(vertices) // 12
    a, b, c = (round((q + 256) * 100) for q in (x, y, z))
    rgb = [min(255, round(k * light)) for k in bytes.fromhex(color)]
    vertices.extend(
        [
            a >> 8,
            b >> 8,
            c >> 8,
            material,
            a & 255,
            b & 255,
            c & 255,
            round(uv[0] * 255),
            *rgb,
            round(uv[1] * 255),
        ]
    )
    return index


def join(a, b, start=0):
    for i in range(start, len(a)):
        indices.extend([a[i - 1], a[i], b[i], a[i - 1], b[i], b[i - 1]])


def tower(x, y, z, w, h, d, color, n=4, taper=1, rough=0, material=0):
    bottom, top = [], []
    for i in range(n):
        a = (i + 0.5) * tau / n
        s = 1 + uniform(-rough, rough)
        dx, dz = w * cos(a) * s, d * sin(a) * s
        bottom.append(point(x + dx, y, z + dz, color, 0.68, material))
        top.append(
            point(
                x + dx * taper,
                y + h * (1 + uniform(-rough, rough) * 0.6),
                z + dz * taper,
                color,
                1,
                material,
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


def foliage_atlas():
    """Four branch and tuft silhouettes, with separate cutout and light masks."""
    rand = Random(914)
    r = rand.uniform
    atlas = Image.new("RGB", (512, 512))
    for tile in range(4):
        image = Image.new("RGB", (256, 256))
        draw = ImageDraw.Draw(image)

        def ink(value, flower=0):
            return (max(1, min(255, round(value))), 255, flower)

        def leaf(x, y, angle, size, wide, light, draw=draw):
            dx, dy = cos(angle) * size, sin(angle) * size
            tip = (x + dx, y + dy)
            for sign in (-1, 1):
                side = wide * sign
                draw.polygon(
                    [
                        (x, y),
                        (x + 0.35 * dx - side * dy, y + 0.35 * dy + side * dx),
                        tip,
                    ],
                    ink(light + 16 * sign),
                )

        if tile == 0:
            # Big sprays of pointed oak leaves with warm highlights at their tips.
            for j in range(23):
                angle = tau * j / 23
                radius = r(30, 71)
                x, y = 128 + cos(angle) * radius, 130 + sin(angle) * radius * 0.89
                draw.line((128, 195, x, y), ink(42), 4)
                draw.ellipse((x - 23, y - 20, x + 23, y + 20), ink(r(61, 108)))
            for layer in range(3):
                for j in range(55):
                    a = r(0, tau)
                    radius = r(6, 91 - layer * 8)
                    x, y = (
                        128 + cos(a) * radius,
                        144 + sin(a) * radius * 0.83 - 17 * layer,
                    )
                    tone = 88 + layer * 39 + r(-40, 25)
                    for k in range(10):
                        angle = r(0, tau)
                        leaf(
                            x + r(-11, 11),
                            y + r(-9, 9),
                            angle,
                            r(16, 31),
                            r(0.23, 0.44),
                            tone + r(-24, 29),
                        )
        elif tile == 1:
            # The root is at the bottom, as for the blades below.
            draw.line((128, 254, 128, 20), ink(55), 5)
            for j in range(22):
                y = 218 - j * 9
                for sign in (-1, 1):
                    reach = (14 + y * 0.36) * r(0.74, 1.14)
                    dy = -r(16, 42)
                    draw.line((128, y, 128 + sign * reach, y + dy), ink(71), 5)
                    for k in range(34):
                        u = k / 34
                        x = 128 + sign * reach * u
                        leaf(
                            x,
                            y + dy * u,
                            -1.57 + sign * r(-0.34, 1.46),
                            r(15, 35),
                            0.2,
                            77 + u * 89 + (1 - y / 218) * 39 + r(-31, 28),
                        )
        else:
            for j in range(35):
                x = r(49, 204)
                tip = x + (x - 128) * 0.42 + r(-32, 32)
                h = r(62, 229) * (1 - abs(x - 128) * 0.003)
                bend = x + 0.26 * (tip - x)
                w = r(5, 13)
                value = r(92, 201)
                draw.polygon(
                    [
                        (x - w, 255),
                        (bend - w * 0.72, 255 - h * 0.6),
                        (tip, 255 - h),
                        (bend + w * 0.7, 255 - h * 0.6),
                        (x + w, 255),
                    ],
                    ink(value),
                )
                draw.line((bend, 255 - h * 0.6, tip, 255 - h), ink(value + 51), 2)
            if tile == 3:
                for j in range(7):
                    x, y = r(36, 212), r(23, 121)
                    draw.line((128, 255, x, y), ink(128), 3)
                    for k in range(5):
                        a = k * tau / 5
                        u, v = x + 7 * cos(a), y + 7 * sin(a)
                        draw.ellipse((u - 6, v - 6, u + 6, v + 6), ink(232, 255))
                    draw.ellipse((x - 5, y - 5, x + 5, y + 5), ink(188, 135))
        atlas.paste(image, (tile % 2 * 256, tile // 2 * 256))
    atlas.save(DEST / "march-leaves.png", optimize=True)


def spray(x, y, z, angle, width, length, tilt, color, tile, light=1):
    """Tilted foliage surfaces grow out from a branch or a grass root."""
    dx, dz = cos(angle), sin(angle)
    start = len(vertices) // 12
    for u, v in [(0, 0), (1, 0), (0, 1), (1, 1)]:
        side = (u - 0.5) * width
        out = tilt * v * length
        point(
            x + dx * out - dz * side,
            y + v * length,
            z + dz * out + dx * side,
            color,
            light * (0.67 + 0.33 * v),
            tile + 2,
            (u, 1 - v),
        )
    if tile < 2 and -16 < z < 133 and -9 < x < 169:
        # Bow the nearby sprays outward so they have depth even edge-on.
        out = tilt * length * 0.5 + width * 0.22
        middle = point(
            x + dx * out,
            y + length * 0.56,
            z + dz * out,
            color,
            light,
            tile + 2,
            (0.5, 0.5),
        )
        for a, b in [(0, 1), (1, 3), (3, 2), (2, 0)]:
            indices.extend([start + a, start + b, middle])
    else:
        indices.extend([start, start + 1, start + 2, start + 2, start + 1, start + 3])


twigs = Random(556).uniform


def tree(x, z, h, oak=None):
    y = height(x, z) - 0.7
    tower(x, y - 1, z, h * 0.045, h * 0.74, h * 0.045, "795336", 5, 0.47, material=6)
    if not oak and uniform(0, 1) < 0.45:
        color = choice(["387959", "447f47", "35725d", "2a654e"])
        for layer in range(5):
            for i in range(5):
                a = tau * i / 5 + layer * 2.4
                size = h * (0.37 - 0.034 * layer)
                radius = size * (0.61 - 0.105 * layer)
                spray(
                    x + radius * cos(a),
                    y + h * (0.17 + 0.16 * layer),
                    z + radius * sin(a),
                    a,
                    size * 1.17,
                    size,
                    -radius / size,
                    color,
                    1,
                    0.91 + 0.045 * layer,
                )
    else:
        color = oak or choice(
            ["d37619", "e89c27", "739332", "709835", "437c37", "9aad39"]
        )
        for layer in range(3):
            for j in range(6):
                a = tau * j / 6 + layer * 2.4
                offset = h * uniform(0.05, 0.18) * (1 - layer * 0.3)
                size = h * uniform(0.38, 0.57)
                spray(
                    x + offset * cos(a),
                    y + h * (0.22 + 0.165 * layer),
                    z + offset * sin(a),
                    a,
                    size,
                    size * 0.86,
                    twigs(-0.15, 0.42),
                    color,
                    0,
                    0.85 + 0.14 * layer,
                )
        # Scatter smaller sprays over the outer dome instead of capping it
        # with a single horizontal layer.
        for j in range(20):
            a = j * 2.4
            layer = twigs(0.03, 1.0)
            offset = h * 0.32 * cos(layer * 1.57)
            size = h * twigs(0.18, 0.36)
            spray(
                x + offset * cos(a),
                y + h * (0.38 + 0.43 * layer),
                z + offset * sin(a),
                a + twigs(-0.5, 0.5),
                size,
                size * 0.72,
                twigs(-0.7, 0.67),
                color,
                0,
                0.89 + 0.35 * layer,
            )


def scene():
    last = []
    for z in range(-202, 315, 6):
        row = [
            point(x, height(x, z), z, "ffffff", material=1) for x in range(-176, 340, 6)
        ]
        if last:
            join(last, row, 1)
        last = row
    gate()
    for _ in range(320):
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
        for i in range(7):
            x = 80 + side * uniform(57, 84)
            z = uniform(-11, 3) if i < 5 else uniform(117, 129)
            tree(x, z, uniform(14, 23))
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
    for _ in range(2680):
        x, z = uniform(-4, 164), uniform(-10, 120)
        if abs(x - road(z)) < 7:
            continue
        color = choice(["85aa38", "a2b743", "c4b954", "7a9e33", "638b34"])
        h = uniform(0.64, 1.62)
        a = uniform(0, tau)
        flowers = uniform(0, 1) < 0.145
        for i in range(2):
            spray(
                x,
                -0.06,
                z,
                a + i * tau / 4,
                2.3 * h,
                h,
                0.18,
                color,
                3 if flowers and i == 0 else 2,
            )
    # Stone coping and buttresses on the approach to the gate.
    for sign in (-1, 1):
        cx = float(road(-21))
        tower(cx + sign * 40, 9.7, -21, 33, 0.85, 4.7, "ebc699")
        for i in range(5):
            x = cx + sign * (24 + i * 9)
            tower(x, -1, -18, 2, 10.5, 2, "bca68d", taper=0.75)
            tower(x, 8.6, -18, 1.9, 1, 1.9, "edcd9c")
    tree(42, 117, 23, "94ab36")
    tree(119, 118, 21, "dc861e")
    n = len(vertices) // 12
    print(n, "vertices")
    (DEST / "marchfield.bin").write_bytes(
        struct.pack("<I", n) + vertices + struct.pack(f"<{len(indices)}H", *indices)
    )


if __name__ == "__main__":
    foliage_atlas()
    detail()
    scene()
    meadow()
