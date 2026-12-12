"""Generate indexed WebGL scenery for interactive river studies. Run from repo root."""

import struct
from math import cos, sin, tau
from pathlib import Path
from random import choice, seed
from random import uniform as r

# A vertex packs position, material, base colour and an offset back to the
# root of the object. Roots follow the editable ground in the vertex shader.
vertices = bytearray()
indices = []
root = (0, 0)
kind = 0


def tone(c, value):
    return tuple(min(255, int(k * value)) for k in bytes.fromhex(c))


def point(x, y, z, c):
    k = len(vertices) // 12
    a, b, d = [round((u + 16) * 2048) for u in (x, y, z)]
    h, j = (round(128 + 32 * (u - v)) for u, v in zip(root, (x, z))) if kind in (2, 3, 4) else (128, 128)
    vertices.extend([a >> 8, b >> 8, d >> 8, kind, a & 255, b & 255, d & 255, h, *c, j])
    return k


def join(a, b, closed=True):
    for i in range(0 if closed else 1, len(a)):
        indices.extend([a[i - 1], b[i - 1], a[i], a[i], b[i - 1], b[i]])


def crown(ring, tip, closed=True):
    for i in range(0 if closed else 1, len(ring)):
        indices.extend([ring[i - 1], ring[i], tip])


def mound(x, y, z, w, h, d, c, n=7, rough=0.17, cap=None):
    start = r(0, tau)
    radii = [r(1 - rough, 1 + rough) for _ in range(n)]

    def ring(height, scale, col, light):
        return [
            point(
                x + w * scale * q * cos(i * tau / n + start),
                y + h * (height + r(-rough, rough) * 0.46),
                z + d * scale * q * sin(i * tau / n + start),
                tone(col, light * r(0.92, 1.08)),
            )
            for i, q in enumerate(radii)
        ]

    low = ring(-0.10, 1, c, 0.75)
    crown(low, point(x, y - h * 0.85, z, tone(c, 0.56)))
    top = ring(0.69, 0.73, cap or c, 1)
    join(low, top)
    crown(top, point(x - 0.19 * w, y + h, z, tone(cap or c, 1.13)))


def bank(x, z):
    return abs(x - 0.48 * sin(z * 0.83)) - 3.36 - 0.24 * cos(z * 1.67)


def floor_mesh():
    global kind
    kind = 1
    last = []
    for j in range(72):
        row = [point((i - 47.5) / 4, 0, (j - 35.5) / 4, (0, 0, 0)) for i in range(96)]
        if last:
            join(last, row, False)
        last = row


def grass(x, z, scale):
    global kind
    kind = 3
    for _ in range(9):
        a = r(0, tau)
        c = choice(["8db831", "6dad41", "ced952", "4c9355", "aed744"])
        h = scale * r(0.35, 1.15)
        dx, dz = cos(a) * h, sin(a) * h

        def at(q, u, v, k, dx=dx, dz=dz, h=h, c=c):
            return point(x + dx * q - dz * u, h * v, z + dz * q + dx * u, tone(c, k))

        l = at(0.08, -0.06, -0.12, 0.26)
        m = at(0.08, 0.06, -0.12, 0.3)
        p = at(0.39, -0.07, 0.59, 0.78)
        q = at(0.39, 0.07, 0.59, 0.76)
        indices.extend([l, m, p, m, p, q, p, q, at(0.91, 0, 0.79, 1.21)])


def pine(x, z, h):
    global kind
    kind = 2
    mound(x, 0.16 * h, z, h * 0.065, h * 0.52, h * 0.065, "5c3c39", 5)
    c = choice(["226053", "1c594e", "237666", "317663", "335854"])
    kind = 3
    for i in range(4):
        w = h * (0.24 - 0.037 * i)
        y = h * (0.23 + 0.151 * i)
        a = [
            point(
                x + w * cos(j * tau / 12),
                y + h * (j % 2 * 0.067 + r(-0.016, 0.016)),
                z + w * sin(j * tau / 12),
                tone(c, r(0.56, 0.85) + i * 0.09),
            )
            for j in range(12)
        ]
        crown(a, point(x, y + 0.35 * h, z, tone("7eb451", 1.15)))
        crown(a, point(x, y + 0.025 * h, z, tone(c, 0.47)))


def lily(x, z, w, bloom):
    global kind
    kind = 5
    a = r(0, tau)
    c = choice(["78ae40", "7baa34", "438442", "539d49"])
    y = r(0.02, 0.048)
    p = point(x, y, z, tone(c, 0.84))
    edge = []
    for j in range(17):
        b = a + j * 0.36
        edge.append(point(x + cos(b) * w, y + 0.019 * r(0, 1), z + sin(b) * w, tone(c, r(0.92, 1.24))))
    crown(edge, p, False)
    if not bloom:
        return
    for i in range(15):
        b = i * 2.4
        l = w * (0.62 - 0.019 * i)
        h = w * (0.22 + 0.019 * i)

        def petal(q, side, up, c, b=b, l=l, h=h):
            return point(
                x + l * (q * cos(b) - side * sin(b)),
                y + up * h,
                z + l * (q * sin(b) + side * cos(b)),
                tone(c, 1),
            )

        left = petal(0.55, -0.29, 0.35, "fa89ab")
        right = petal(0.55, 0.29, 0.35, "ffacc0")
        tip = petal(1, 0, 1, "fff8ee")
        middle = petal(0.1, 0, 0.17, "f54c77")
        indices.extend([left, middle, right, left, right, tip])
    mound(x, y + 0.08, z, 0.06, 0.044, 0.06, "ffbb20", 6)


def koi(i):
    global kind
    kind = 10 + i
    c = ["fff6d8", "ff8316", "fff8e3", "ffb218", "f55814", "ffeccd", "ff9231", "fff5cc"][i]
    last = []
    for x, w, h in [
        (-0.59, 0.027, 0.059),
        (-0.49, 0.045, 0.080),
        (-0.31, 0.092, 0.116),
        (-0.08, 0.14, 0.164),
        (0.14, 0.155, 0.164),
        (0.31, 0.135, 0.13),
        (0.44, 0.091, 0.092),
        (0.49, 0.046, 0.048),
    ]:
        row = [
            point(x, h * sin(j * tau / 12), w * cos(j * tau / 12), tone(c, 0.89 + 0.1 * sin(j * tau / 12)))
            for j in range(12)
        ]
        if last:
            join(last, row)
        else:
            crown(row, point(x - 0.02, 0, 0, tone(c, 1)))
        last = row
    crown(row, point(0.505, 0, 0, tone(c, 1)))
    kind = 20 + i
    for s in (-1, 1):
        for x, w in [(0.21, 0.32), (-0.22, 0.19)]:
            p = point(x, -0.018, 0.091 * s, tone(c, 0.69))
            fan = [
                point(
                    x - 0.24 + 0.13 * cos(j * 0.45),
                    -0.055 + 0.022 * sin(j * 0.8),
                    s * (w * 0.61 + w * 0.39 * sin(0.45 * j)),
                    tone("ffe6a5", r(0.77, 1.05)),
                )
                for j in range(8)
            ]
            crown(fan, p, False)
        p = point(-0.46, 0, 0, tone(c, 0.79))
        fan = [
            point(-0.73 - 0.11 * j / 6, s * 0.19 * j / 6, s * 0.096 * j / 6, tone(c, r(0.83, 1.21)))
            for j in range(7)
        ]
        crown(fan, p, False)
        mound(0.353, 0.052, 0.098 * s, 0.028, 0.03, 0.021, "191322", 6, 0.02)
        mound(0.362, 0.075, 0.106 * s, 0.012, 0.008, 0.009, "fffaf0", 4, 0)
    indices.extend(
        [
            point(-0.32, 0.095, 0, tone(c, 0.81)),
            point(-0.17, 0.23, 0, tone("ffe5a0", 1)),
            point(0.18, 0.15, 0, tone(c, 1)),
        ]
    )


def maple(x, y, z, w, c, angle):
    # Seven lobes and a folded centre vein.
    def at(u, v, h, k):
        return point(
            x + w * (u * cos(angle) - v * sin(angle)),
            y + w * h,
            z + w * (u * sin(angle) + v * cos(angle)),
            tone(c, k),
        )

    shape = [
        (-0.65, 0.095),
        (-0.74, 0.64),
        (-0.24, 0.39),
        (-0.1, 0.94),
        (0.17, 0.48),
        (0.61, 0.72),
        (0.48, 0.26),
        (1, 0.02),
    ]
    edge = [at(a, b, 0.2 * abs(b), r(0.85, 1.12)) for a, b in shape]
    edge.extend(at(a, -b, 0.19 * b, r(0.75, 0.92)) for a, b in reversed(shape[:-1]))
    crown(edge, at(-0.32, 0, -0.045, 1.13))
    indices.extend([at(-0.6, 0.083, 0, 0.7), at(-1.12, 0, 0.06, 0.65), at(-0.6, -0.083, 0, 0.7)])


def foliage(x, z, sign):
    global root, kind
    root = x, z
    kind = 2

    # A forked branch overhanging the bank.
    def branch(a, b, width):
        x1, y1, z1 = a
        x2, y2, z2 = b

        def rim(xx, yy, zz, w):
            return [
                point(
                    xx + w * cos(i * tau / 6),
                    yy - w * cos(i * tau / 6) * sign,
                    zz + w * sin(i * tau / 6),
                    tone("553028", 0.75 + 0.3 * sin(i * tau / 6)),
                )
                for i in range(6)
            ]

        join(rim(x1, y1, z1, width), rim(x2, y2, z2, width * 0.7))

    base = (x + sign * 0.61, 1.51, z + 0.21)
    branch((x, -0.3, z), base, 0.15)
    for i in range(4):
        a, b, d = x + sign * r(1.05, 1.79), r(2.03, 2.52), z + (i - 1.6) * 0.82
        branch(base, (a, b, d), 0.076)
        kind = 3
        c = choice(["f27514", "d84113", "ef4511", "f69619"])
        mound(a, b, d, 0.93, 0.49, 0.79, c, 8, 0.35, "ff9b24")
        for _ in range(40):
            angle = r(0, tau)
            u = r(0.15, 1.05)
            maple(
                a + u * cos(angle),
                b + 0.56 - 0.32 * u + r(-0.16, 0.19),
                d + u * sin(angle),
                r(0.16, 0.33),
                choice(["ff9b15", "fc6a10", "ffba28", "e4360b"]),
                angle,
            )


def plank(x, y, z, w, h, d, c, slant=0, tilt=0):
    def end(i):
        return [
            point(x + w * a, y + h * i + slant * a + tilt * b, z + d * b, tone(c, 0.87 + 0.19 * i))
            for a, b in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
        ]

    l = end(0)
    u = end(1)
    join(l, u)
    for row in [l, u]:
        a, b, c1, d1 = row
        indices.extend([a, b, c1, c1, d1, a])


def crossing():
    global kind, root
    kind = 7
    z = 1.14

    def path(t):
        return 2.45 + 0.37 * sin(t * tau * 0.5)

    for i in range(28):
        t = (i + 0.5) / 28
        x = 1.18 + 4.18 * t
        plank(
            x,
            path(t),
            z,
            0.145,
            0.083,
            r(0.61, 0.71),
            choice(["c68243", "b56b38", "d39051", "edb771"]),
            0.042 * cos(t * tau * 0.5),
        )
    for side in (-1, 1):
        for i in range(8):
            t = (i + 0.5) / 8
            x = 1.18 + 4.18 * t
            plank(
                x, path(t) - 0.143, z + side * 0.22, 0.54, 0.149, 0.106, "633729", 0.15 * cos(t * tau * 0.5)
            )
            plank(
                x, path(t) + 0.36, z + side * 0.277, 0.54, 0.052, 0.059, "ca6532", 0.15 * cos(t * tau * 0.5)
            )
        for i in range(9):
            t = i / 8
            x = 1.18 + 4.18 * t
            high = path(t)
            bottom = 1 if i in (0, 1, 7, 8) else high - 0.17
            plank(x, bottom, z + side * 0.277, 0.096, high - bottom + 0.46, 0.098, "803527")
            plank(x, high + 0.45, z + side * 0.277, 0.1, 0.047, 0.1, "ffc66e")
    # A ranger's cabin with a steep tiled roof.
    kind = 4
    x, z = 4.91, -1.45
    root = x, z
    plank(x, -0.64, z, 1.58, 0.81, 1.24, "7b6961")
    plank(x, 0.16, z, 1.44, 0.72, 1.1, "ede4b8")
    for s in (-1, 1):
        plank(x + s * 0.644, 0.13, z, 0.096, 0.76, 1.171, "643529")
        plank(x, 0.86, z + s * 0.55, 1.46, 0.125, 0.061, "79372e")
        for side in (-1, 1):
            plank(x + s * 0.444, 0.41, z + side * 0.56, 0.24, 0.31, 0.06, "634136")
            plank(x + s * 0.444, 0.45, z + side * 0.58, 0.163, 0.21, 0.05, "ffb127")
        for i in range(5):
            plank(x + s * 0.72, 0.86 + i * 0.114, z, 0.034, 0.116, 0.99 - i * 0.217, "ead4a6")
    plank(x, 0.16, z + 0.58, 0.32, 0.54, 0.09, "62392b")
    plank(x, 0.14, z + 0.73, 0.48, 0.082, 0.26, "b27242")
    for s in (-1, 1):
        for i in range(6):
            q = (i + 0.5) / 6
            # Tile courses run along the ridge.
            plank(
                x,
                1.53 - 0.75 * q,
                z + 0.615 * s * q,
                1.8,
                0.072,
                0.125,
                choice(["bc3924", "c8462a", "de582f"]),
                tilt=-0.13 * s,
            )
    plank(x, 1.55, z, 1.87, 0.08, 0.105, "8e291c")
    plank(x + 0.45, 1.2, z - 0.07, 0.19, 0.61, 0.17, "603c37")
    plank(x + 0.45, 1.81, z - 0.07, 0.23, 0.06, 0.22, "d4a47d")


def meadow():
    """A spring creek. Root offsets keep the plants on the sloping banks."""
    global kind, root

    def edge(x, z):
        return abs(z + 1.53 * sin(x * 0.58)) - 2.21 - 0.27 * cos(0.91 * x + 0.16)

    # Root each cluster in one spot. The shared wind bends only its tips.
    for _ in range(2850):
        x, z = r(-8.8, 8.8), r(-7.7, 7.7)
        shore = edge(x, z)
        if shore < 0.17:
            continue
        if shore > 1.92 and r(0, 1) < 0.47:
            continue
        kind = 3
        base = choice(["439145", "559f41", "73aa34", "91bd35", "b6c944"])
        h = r(0.16, 0.44) * (1.14 + 0.27 * sin(x * 3.0 + z))
        for _ in range(7):
            a, b = x + r(-0.18, 0.18), z + r(-0.19, 0.19)
            root = a, b
            height = h * r(0.58, 1.3)
            width = 0.019 + height * 0.065
            wind = r(-0.36, 0.71) * height
            indices.extend(
                [
                    point(a - width, -0.053, b, tone(base, 0.42)),
                    point(a + width, -0.025, b + 0.024, tone(base, 0.63)),
                    point(a + wind, height, b + r(-0.13, 0.14), tone(base, r(1.11, 1.56))),
                ]
            )

    stones = ["a99e84", "828181", "96978a", "747477", "9f998e"]
    for _ in range(530):
        x, z = r(-8.5, 8.5), r(-6.9, 6.9)
        shore = edge(x, z)
        if abs(shore) > 0.7 and r(0, 1) < 0.65:
            continue
        kind = 2
        root = x, z
        w = r(0.065, 0.24)
        if -0.5 < shore < 0.19 and r(0, 1) < 0.36:
            w *= 2.02
        mound(x, w * 0.16, z, w, w * r(0.34, 0.81), w * r(0.61, 1.18), choice(stones), 6, 0.22)

    # Gravel bars and higher worn blocks interrupt the shoreline.
    for j in range(49):
        x = r(-8, 8)
        side = choice([-1, 1])
        z = -1.53 * sin(x * 0.58) + side * (2.21 + 0.27 * cos(0.91 * x + 0.16) + r(-0.21, 0.57))
        root = x, z
        kind = 2
        w = r(0.20, 0.75)
        mound(
            x, 0.06, z, w, 0.73 * w, w * 0.84, choice(stones), 7, 0.22, choice(["789539", "96a84d", "879165"])
        )
        if j % 2 == 0:
            grass(x, z + 0.24, 0.73)
    # Buttercups, white daisies and the upright spires of lupines.
    for j in range(147):
        x, z = r(-8.3, 8.3), r(-6.5, 6.5)
        if edge(x, z) < 0.14:
            continue
        kind = 3
        c = choice(["ffe83e", "ffd425", "fffbea", "fffbea", "ff9620"])
        for _ in range(5):
            a, b = x + r(-0.31, 0.31), z + r(-0.31, 0.31)
            root = a, b
            h = r(0.17, 0.43)
            w = r(0.044, 0.094)
            indices.extend(
                [
                    point(a - 0.018, -0.015, b, tone("45712d", 0.6)),
                    point(a + 0.018, 0, b, tone("73861f", 0.88)),
                    point(a + 0.02, h, b, tone("799231", 1)),
                ]
            )
            if j % 4 == 0:
                h *= 1.28
                for i in range(4):
                    width = w * (1.16 - 0.17 * i)
                    mound(
                        a + 0.03 * i,
                        h + w * 1.1 * i,
                        b,
                        width,
                        width,
                        width,
                        ["5f44ad", "8760ec", "a776fe", "d5a3f6"][i],
                        4,
                        0.11,
                    )
            else:
                petals = [
                    point(
                        a + w * cos(i * tau / 10),
                        h + 0.024 * (i % 2),
                        b + w * sin(i * tau / 10),
                        tone(c, 1 if i % 2 else 0.82),
                    )
                    for i in range(10)
                ]
                crown(petals, point(a, h + 0.017, b, tone("ff9d02", 1)))

    # Three boulders use the same positions and radii as the vector field.
    kind = 60
    mound(0, -0.04, 0, 1.08, 0.87, 0.94, "786e61", 9, 0.14, "aca08c")
    mound(0.47, 0.02, -0.64, 0.52, 0.57, 0.56, "857966", 7, 0.14)
    mound(-0.28, 0.17, 0.56, 0.58, 0.43, 0.48, "665f60", 6, 0.21, "788b39")
    kind = 61
    mound(0, -0.09, 0, 1.04, 1.15, 0.96, "6a6661", 10, 0.13, "9d9786")
    mound(-0.25, 0.55, -0.11, 0.82, 0.62, 0.78, "71726c", 8, 0.13, "87953c")
    mound(0.51, 0.21, 0.26, 0.56, 0.47, 0.59, "73767c", 8, 0.18)
    for _ in range(22):
        a = r(0, tau)
        reach = r(0.1, 0.66)
        mound(
            -0.23 + reach * cos(a),
            1.13 - 0.27 * reach,
            -0.13 + 0.84 * reach * sin(a),
            0.16,
            0.11,
            0.14,
            choice(["88aa32", "6d9336", "91ad40"]),
            5,
            0.22,
        )
    kind = 62
    mound(0, -0.07, 0, 0.98, 0.79, 1.03, "62666c", 9, 0.18, "848273")
    mound(-0.43, 0.34, 0.19, 0.54, 0.60, 0.74, "636268", 7, 0.19, "909076")
    mound(0.27, 0.44, -0.25, 0.63, 1.05, 0.64, "6d7071", 7, 0.15, "939d54")
    mound(0.78, 0.03, 0.38, 0.54, 0.41, 0.62, "6b6870", 7, 0.18)

    # A stretch of split-rail fence running along the upper meadow.
    kind = 7
    for i in range(7):
        x = -7.55 + 1.14 * i
        z = -3.68 - 0.24 * x
        plank(x, 0.06, z, 0.167, r(1.38, 1.53), 0.168, "885332", 0.02)
        plank(x, 1.41, z, 0.171, 0.062, 0.17, "ca9552", 0.02)
        if i < 6:
            for h in (0.90, 1.25):

                def end(q, h=h, x=x, z=z):
                    return [
                        point(x + q, h + v, z - 0.24 * q + d, tone("b77b44", k))
                        for v, d, k in [
                            (0, -0.05, 0.65),
                            (0.124, -0.05, 1.07),
                            (0.124, 0.05, 1.14),
                            (0, 0.05, 0.79),
                        ]
                    ]

                join(end(0), end(1.14))


def scenery(scene):
    seed(781 + scene)
    vertices.clear()
    indices.clear()
    floor_mesh()
    if scene == 3:
        meadow()
    else:
        riverbank(scene)
    count = len(vertices) // 12
    assert count < 65536
    name = ["lotus", "rapids", "headwaters", "meadow"][scene]
    data = struct.pack("<I", count) + vertices + struct.pack(f"<{len(indices)}H", *indices)
    Path(f"src/engine/art/meshes/{name}.bin").write_bytes(data)
    print(name, count, len(indices) // 3, len(data))


def riverbank(scene):
    global root, kind
    stones = ["89766b", "676264", "59555a", "84928c", "7d7868", "8c8a83"]
    for _ in range(730 if scene < 2 else 510):
        x, z = r(-8, 8), r(-8, 8)
        wet = bank(x, z)
        if scene == 2:
            wet = abs(x) - 5 + 0.34 * z
            if wet < 0 and r(0, 1) < 0.7:
                continue
        root = x, z
        kind = 2
        w = r(0.06, 0.27)
        if wet > -0.54 and r(0, 1) < 0.6:
            w = r(0.24, 0.91)
        elif wet < -0.82:
            w *= 0.62
        if scene == 2:
            w *= 0.71
            if (4 < x < 6.5 and -2.45 < z < -0.5) or (1 < x < 6.12 and abs(z - 1.14) < 1):
                w *= 0.21
        mound(
            x,
            w * 0.17,
            z,
            w,
            r(0.38, 1.2) * w,
            r(0.58, 1.14) * w,
            choice(stones),
            6,
            0.22,
            choice(["719143", "78883a", "819a47"]) if wet > 0 and w > 0.35 else None,
        )
    for _ in range(345):
        x, z = r(-8, 8), r(-8, 8)
        wet = bank(x, z) if scene < 2 else abs(x) - 4 + 0.29 * z
        if wet < -0.16 or (scene == 2 and x > 0 and -3.2 < z < 4.2 and x < 6):
            continue
        root = x, z
        grass(x, z, r(0.25, 0.91) if scene < 2 else r(0.24, 0.51))
        if r(0, 1) < 0.34:
            kind = 3
            col = choice(["ffe947", "ffb736", "fdf5d9", "ff9383"])
            for _ in range(4):
                a, b = x + r(-0.16, 0.16), z + r(-0.16, 0.16)
                h = r(0.17, 0.43)
                mound(a, h, b, 0.069, 0.056, 0.069, col, 4)
    if scene == 2:
        crossing()
        for i in range(155):
            x, z = r(-10, 10), r(-8, 7)
            if abs(x) < 4.75 - 0.25 * z or (x > 0 and -3.2 < z < 4.2 and x < 6.9):
                continue
            root = x, z
            pine(x, z, r(0.83, 2.88))
    else:
        for s in (-1, 1):
            for _ in range(19):
                z = r(-7, 7)
                x = 0.48 * sin(z * 0.83) + s * (3.28 + 0.24 * cos(z * 1.67) + r(-0.2, 0.15))
                root = x, z
                kind = 3
                for _ in range(4):
                    a, b = x + r(-0.24, 0.24), z + r(-0.23, 0.23)
                    h = r(0.65, 1.22)
                    mound(a, 0.49 * h, b, 0.026, 0.72 * h, 0.021, "a0b838", 4)
                    mound(a, h, b, 0.052, 0.22, 0.052, "7c4124", 5, 0.06, "ba7235")
        if scene == 0:
            for x, z in [(-2.51, -1.7), (2.83, 1.87), (2.4, -3.96), (-2.86, 3.8)]:
                lily(x, z, 0.414, True)
                for j in range(8):
                    a = j * 2.41
                    d = r(0.39, 0.95)
                    lily(x + d * cos(a), z + d * sin(a), r(0.153, 0.32), j == 0)
            for i in range(8):
                koi(i)
        else:
            kind = 6
            mound(0, -0.038, 0, 1, 1.17, 1, "69605a", 12, 0.101, "899c49")
            mound(-0.28, 0.61, -0.3, 0.57, 0.53, 0.49, "777163", 8, 0.106, "97b04d")
            mound(0.42, 0.54, 0.31, 0.52, 0.45, 0.53, "67615a", 7, 0.13, "789432")
            for j in range(14):
                a = r(0, tau)
                mound(0.5 * cos(a), 0.89, 0.5 * sin(a), 0.16, 0.13, 0.14, "96b739", 5)
            for i in range(24):
                kind = 30 + i
                maple(0, 0, 0, r(0.105, 0.18), choice(["ffbc27", "ec4812", "ff7f0a", "ffca24"]), r(0, tau))
            for x, z in [(-6.43, 0.88), (6.27, -1.62), (4.83, 6.12), (-4.5, -5.7)]:
                foliage(x, z, 1 if x < 0 else -1)


for scene in range(4):
    scenery(scene)
