"""Animate two original arcade fighters. Bake the GIF exposures and glove positions together."""

import argparse
from math import cos, hypot, pi, sin
from pathlib import Path

from motion import INK, MILK, SOURCE, Cel
from PIL import Image, ImageDraw

OUT = Path("public/art/motion")
W, H = 208, 160
ROOT, FLOOR = 88, 154
# 8 breathing poses, a 7-frame wind-up, contact, return to guard and a stagger.
FIST = [
    32,
    33,
    33,
    32,
    31,
    30,
    30,
    31,
    29,
    24,
    21,
    22,
    32,
    48,
    69,
    84,
    85,
    85,
    84,
    74,
    60,
    45,
    36,
    32,
    31,
    31,
    23,
    18,
    8,
    -4,
    -10,
    -11,
    -7,
    -2,
    7,
    16,
    24,
    28,
    30,
    31,
]
EXT = (
    [0] * 8
    + [
        -0.12,
        -0.26,
        -0.37,
        -0.43,
        -0.29,
        0.17,
        0.64,
        1,
        1.04,
        1.03,
        1,
        0.92,
        0.72,
        0.48,
        0.28,
        0.16,
        0.08,
        0.03,
    ]
    + [0] * 14
)
STUN = [0] * 26 + [0.15, 0.42, 0.8, 1, 1.04, 0.97, 0.86, 0.75, 0.61, 0.45, 0.28, 0.14, 0.05, 0]
GOLD = ("#692336", "#bd4921", "#ff9819", "#ffed68")
TEAL = ("#152246", "#105265", "#03989c", "#4ee5ce")
RED = ("#491737", "#8f173b", "#e62645", "#ff7971")
STEEL = ("#171331", "#30274d", "#55436a", "#917398")
BONE = ("#4c3153", "#906381", "#dfbac1", "#ffeed0")


class Fighter(Cel):
    def __init__(self, right):
        super().__init__()
        self.right = right
        self.skin = (
            ("#582035", "#aa4640", "#ed8051", "#ffca7f")
            if right
            else ("#3d1a32", "#782c2b", "#bb5431", "#f39955")
        )
        self.cloth = RED if right else TEAL
        self.glove = STEEL if right else GOLD
        self.im = Image.new("P", (W, H))
        self.pen = ImageDraw.Draw(self.im)

    def form(self, a, b, r, s, ramp, near=True):
        # Taper the shapes along the limb axis and step the lighting across it.
        x, y = a
        u, v = b
        length = max(hypot(v - y, u - x), 1)
        nx, ny = (v - y) / length, (x - u) / length
        if ny > 0:
            nx, ny = -nx, -ny

        def at(t, k):
            w = (r + (s - r) * t) * k
            return (x + t * (u - x) + w * nx, y + t * (v - y) + w * ny)

        d, p = self.dot, self.polygon
        d(x, y, r, r, ramp[0], 2)
        d(u, v, s, s, ramp[0], 2)
        p(ramp[0], at(0, -1), at(0.38, -1.13), at(1, -1), at(1, 1), at(0.33, 1.15), at(0, 1))
        self.stroke(INK, 1, at(0, -1), at(0.38, -1.13), at(1, -1))
        self.stroke(INK, 1, at(0, 1), at(0.33, 1.15), at(1, 1))
        d(x, y - 1, r - 1, r - 1, ramp[1])
        d(u, v - 1, s - 1, s - 1, ramp[1])
        p(ramp[1], at(0, -0.8), at(0.38, -0.9), at(1, -0.8), at(1, 0.9), at(0.33, 1.05), at(0, 0.92))
        if near:
            p(
                ramp[2],
                at(-0.52 * r / length, 0.28),
                at(0, 0.85),
                at(0.33, 0.99),
                at(0.94, 0.78),
                at(1, -0.24),
                at(0.68, -0.08),
                at(0.56, -0.52),
                at(0.24, -0.64),
                at(0.35, -0.3),
                at(0, -0.5),
            )
            p(
                ramp[3],
                at(-0.41 * r / length, 0.44),
                at(0, 0.91),
                at(0.31, 0.99),
                at(0.7, 0.74),
                at(0.26, 0.65),
                at(0.12, 0.37),
            )

    def boot(self, x, y, front, lift):
        _d, p = self.dot, self.polygon
        q = BONE if self.right else STEEL
        p(
            q[1],
            (x - 8, y - 15),
            (x + 6, y - 16),
            (x + 10, y - 9),
            (x + 20, y - 5),
            (x + 21, y),
            (x - 10, y - lift),
            edge=2,
        )
        p(
            q[2],
            (x - 7, y - 14),
            (x + 5, y - 14),
            (x + 9, y - 8),
            (x + 17, y - 5),
            (x + 19, y - 3),
            (x + 4, y - 4),
            (x - 3, y - 9),
            (x - 8, y - 7 - lift),
        )
        p(q[3], (x + 10, y - 7), (x + 17, y - 5), (x + 19, y - 3), (x + 12, y - 4))
        self.stroke(INK, 1, (x - 8, y - 2 - lift), (x + 5, y - 2), (x + 20, y - 2))
        self.stroke(
            RED[2] if self.right else GOLD[2], 1, (x - 5, y - 7 - lift), (x + 1, y - 12), (x + 5, y - 11)
        )
        for j in range(3):
            self.stroke(q[3], 1, (x + 4 + j * 2, y - 13 + j * 2), (x + 1 + j * 2, y - 12 + j * 2))

    def leg(self, x, y, front, ext, stun):
        # Weight moves to the forward knee. The rear heel comes off the floor.
        f = ROOT + (25 if front else -36)
        lift = 0 if front else round(max(0, ext) * 5)
        k = (ROOT + ((31 + 7 * ext) if front else (-14 + 8 * ext)), 115 + 3 * ext - 5 * stun)
        hip = (x + (8 if front else -8), y)
        ankle = (f, FLOOR - 13 - lift)
        q = RED if self.right else STEEL
        self.form(k, ankle, 9, 7, q if self.right else self.skin, front)
        self.form(hip, k, 13, 9, q, front)
        if self.right:
            self.stroke(RED[0], 2, (hip[0] - 5, y), (k[0] - 5, k[1]), (f - 4, 139))
            self.stroke(BONE[3] if front else BONE[2], 1, (hip[0] - 5, y), (k[0] - 5, k[1]), (f - 4, 139))
            self.polygon(RED[2], (f - 9, 137), (f - 4, 132), (f + 9, 134), (f + 7, 141), (f - 9, 142), edge=1)
        else:
            self.form(hip, (k[0], k[1] - 5), 14, 12, STEEL, front)
            self.stroke(GOLD[2], 1, (k[0] - 10, k[1] - 3), (k[0] + 2, k[1] - 7), (k[0] + 10, k[1] - 6))
            self.stroke(TEAL[3], 1, (hip[0] - 4, y), (k[0] - 8, k[1] - 7))
            self.form((f, 135 - lift), ankle, 7, 7, STEEL)
        self.boot(f, FLOOR, front, lift)

    def fist(self, x, y, far):
        d, p = self.dot, self.polygon
        q = self.glove
        d(x, y, 10, 10, q[0], 2)
        d(x + 1, y - 1, 9, 9, q[1])
        p(
            q[2],
            (x - 7, y - 5),
            (x - 3, y - 9),
            (x + 5, y - 9),
            (x + 9, y - 5),
            (x + 9, y + 2),
            (x + 3, y + 6),
            (x - 1, y + 1),
            (x - 7, y + 2),
        )
        p(
            q[3],
            (x - 6, y - 4),
            (x - 2, y - 9),
            (x + 5, y - 8),
            (x + 7, y - 5),
            (x + 2, y - 6),
            (x + 1, y - 3),
        )
        self.stroke(q[0], 1, (x + 6, y - 1), (x + 6, y + 3), (x + 3, y + 5))
        d(x - 4, y + 4, 5, 4, q[1], 1)
        d(x - 4, y + 2, 4, 2, q[2])
        if self.right:
            self.stroke(RED[2], 1, (x - 7, y - 3), (x - 1, y), (x + 3, y - 4))
            d(x + 2, y - 5, 2, 1, MILK)
        else:
            d(x + 2, y - 7, 2, 1, MILK)

    def arm(self, a, b, c, near):
        q = RED if self.right else self.skin
        self.form(a, b, 10 if not self.right else 9, 7, q, near)
        self.form(b, c, 8, 6, q, near)
        if self.right:
            self.stroke(
                BONE[3] if near else BONE[2],
                1,
                (a[0] - 3, a[1] - 5),
                (b[0] - 3, b[1] - 5),
                (c[0] - 2, c[1] - 5),
            )
        else:
            self.dot(a[0], a[1], 10, 10, q[1], 1)
            self.dot(a[0] + 2, a[1] - 2, 8, 7, q[2])
            self.dot(a[0] + 3, a[1] - 6, 5, 2, q[3])
        wrist = (c[0] * 0.63 + b[0] * 0.37, c[1] * 0.63 + b[1] * 0.37)
        self.form(wrist, c, 7, 7, BONE if not self.right else RED, True)
        self.fist(*c, not near)

    def torso(self, x, y, sx, sy):
        d, p = self.dot, self.polygon
        q = self.cloth
        self.form((x, y), (sx, sy), 12, 19, q)
        d(sx + 7, sy, 12, 12, q[1], 1)
        d(sx + 10, sy - 2, 9, 8, q[2])
        p(q[3], (sx + 4, sy - 4), (sx + 9, sy - 9), (sx + 15, sy - 7), (sx + 18, sy - 3), (sx + 10, sy - 5))
        p(q[0], (x - 12, y - 6), (x + 9, y - 17), (x + 2, y - 11), (x + 12, y - 13), (x + 13, y), (x - 10, y))
        p(q[2], (x - 9, y - 6), (x + 10, y - 10), (x + 5, y - 7), (x + 10, y - 5), (x - 10, y - 1))
        self.stroke(INK, 4, (x - 12, y), (x + 10, y))
        self.stroke(q[1], 2, (x - 12, y - 1), (x + 10, y - 1))
        d(x + 8, y, 4, 3, GOLD[2], 1)
        d(x + 9, y, 2, 2, INK)
        self.stroke(
            BONE[3] if self.right else GOLD[2], 1, (sx + 14, sy - 9), (sx + 15, sy + 3), (x + 7, y - 4)
        )
        if not self.right:
            self.stroke(TEAL[0], 2, (sx - 15, sy - 4), (sx - 4, sy + 6), (x - 6, y - 5))
            self.stroke(TEAL[3], 1, (sx - 13, sy - 5), (sx - 2, sy + 6), (x - 5, y - 8))

    def face(self, x, y, stun, t):
        d, p = self.dot, self.polygon
        q = self.skin
        p(
            q[1],
            (x - 9, y - 4),
            (x + 8, y - 10),
            (x + 11, y - 1),
            (x + 15, y + 3),
            (x + 12, y + 4),
            (x + 10, y + 12),
            (x + 4, y + 13),
            (x - 9, y + 5),
            edge=2,
        )
        p(
            q[2],
            (x - 4, y - 6),
            (x + 8, y - 9),
            (x + 10, y),
            (x + 14, y + 3),
            (x + 10, y + 4),
            (x + 9, y + 10),
            (x + 5, y + 11),
            (x + 2, y + 5),
            (x - 5, y + 2),
        )
        p(q[3], (x + 7, y - 4), (x + 9, y - 3), (x + 14, y + 3), (x + 10, y + 2))
        if stun < 0.35:
            p(MILK, (x + 1, y - 2), (x + 10, y), (x + 8, y + 3), (x + 4, y + 2))
            d(x + 8, y + 1, 1, 2, INK)
            self.stroke(INK, 1, (x + 1, y - 4), (x + 9, y - 1))
            self.stroke(INK, 0, (x + 6, y + 7), (x + 11, y + 6))
        else:
            self.stroke(INK, 1, (x + 1, y - 1), (x + 7, y - 2))
            d(x + 8, y + 7, 3, 2, INK)
            d(x + 9, y + 6, 2, 1, MILK)
        if not self.right:
            p(
                INK,
                (x - 6, y + 3),
                (x + 2, y + 8),
                (x + 9, y + 10),
                (x + 11, y + 7),
                (x + 10, y + 14),
                (x + 6, y + 16),
                (x - 4, y + 11),
            )
            self.stroke(STEEL[2], 1, (x + 1, y + 11), (x + 6, y + 13))
        hair = STEEL if self.right else BONE
        d(x - 3, y - 6, 13, 11, hair[1], 2)
        p(
            hair[0],
            (x - 15, y - 4),
            (x - 2, y - 13),
            (x + 8, y - 10),
            (x + 14, y - 3),
            (x + 5, y - 6),
            (x, y + 1),
            (x - 1, y - 4),
            (x - 7, y + 6),
            (x - 15, y + 2),
        )
        if self.right:
            for j in range(4):
                a = x - 17 + j * 4
                p(hair[2], (a, y - 9), (a + 7, y - 16), (a + 14, y - 15), (a + 6, y - 11), (a - 2, y + 1))
            p(hair[0], (x + 3, y - 15), (x + 11, y - 10), (x + 14, y - 3), (x + 8, y - 8), (x - 1, y - 3))
            self.stroke(RED[3], 1, (x - 12, y - 7), (x - 5, y - 14), (x + 1, y - 15))
        else:
            for j in range(6):
                a = x - 15 + 4 * j
                b = y - 13 + abs(j - 3)
                tip = a - 8 - 4 * sin(t + j * 0.3)
                self.stroke(INK, 3, (a + 5, b), (a, b - 3), (tip, b + 5))
                self.stroke(BONE[2], 2, (a + 5, b), (a, b - 3), (tip, b + 5))
                self.stroke(BONE[3], 1, (a + 4, b - 2), (a, b - 4), (a - 4, b - 1))
            self.stroke(GOLD[2], 1, (x - 13, y - 4), (x - 6, y - 6))
        if stun < 0.35:
            p(MILK, (x + 2, y - 2), (x + 10, y - 1), (x + 8, y + 2), (x + 5, y + 2))
            d(x + 8, y, 1, 1, INK)
            self.stroke(INK, 0, (x + 1, y - 4), (x + 8, y - 2), (x + 11, y - 3))
        d(x - 6, y + 1, 3, 4, q[2], 1)
        d(x - 6, y + 5, 2, 2, GOLD[3], 1)

    def pose(self, i):
        e, r = EXT[i], STUN[i]
        t = 2 * pi * i / 8
        bob = sin(t) * 2
        x = ROOT + round(10 * e - 6 * r)
        y = 89 + round(bob + 4 * e - 6 * r)
        sx = x + 6 + round(6 * e - 23 * r)
        sy = y - 30 + round(2 * e)
        hx = sx + 6 + round(e - 7 * r)
        hy = sy - 19 - round(r * 6)
        d, p = self.dot, self.polygon
        if self.right:
            # Follow-through in the ponytail is delayed behind the head.
            a = hx - 15
            b = hy - 12
            lift = sin(t - 0.6) * 5 + 20 * e - 7 * r
            p(
                INK,
                (a + 2, b),
                (a - 9, b - 11),
                (a - 20, b - 9),
                (a - 28, b + 3 - lift * 0.35),
                (a - 37, b + 31 - lift),
                (a - 43, b + 33 - lift),
                (a - 31, b + 33 - lift),
                (a - 20, b + 24 - lift),
                (a - 14, b + 8),
                (a - 10, b + 17),
                (a - 9, b + 3),
                (a, b + 4),
                edge=1,
            )
            p(
                STEEL[1],
                (a, b),
                (a - 12, b - 9),
                (a - 22, b - 4),
                (a - 35, b + 29 - lift),
                (a - 20, b + 12 - lift),
                (a - 12, b + 2),
            )
            self.stroke(STEEL[2], 1, (a - 5, b - 3), (a - 14, b - 6), (a - 20, b))
            d(a, b, 4, 6, RED[2], 1)
        self.leg(x, y, False, e, r)
        fist = (ROOT + FIST[i] + 24 * r, 60 if 14 <= i <= 20 else sy - 8 + round(8 * r + 4 * sin(t)))
        elbow = ((sx + fist[0]) / 2 + 7 * (1 - e), sy + 22 * (1 - e) + 9 * r)
        self.arm((sx + 8, sy), elbow, fist, True)
        self.leg(x, y, True, e, r)
        self.torso(x, y, sx, sy)
        self.stroke(INK, 9, (sx, sy - 7), (hx - 3, hy + 5))
        self.stroke(self.skin[1], 7, (sx, sy - 7), (hx - 3, hy + 5))
        self.stroke(self.cloth[0], 4, (sx - 9, sy - 10), (sx + 5, sy - 5))
        self.stroke(self.cloth[2], 2, (sx - 9, sy - 12), (sx + 5, sy - 7))
        self.face(hx, hy, r, t)
        # Rear guard stays tight as the lead arm unfolds.
        a = (sx - 12, sy)
        b = (sx - 17 - 8 * e - 12 * r, sy + 19 - 4 * e)
        c = (sx + 1 - 4 * e - 21 * r, sy - 2 + 3 * e + 8 * r + bob)
        self.arm(a, b, c, True)
        return self.finish()


def impact(i):
    frame = Cel()
    p = frame.polygon

    def point(a, r):
        return 56 + cos(a) * r, 56 + sin(a) * r * 0.87

    f = i / 8
    for j in range(17):
        a = j * 2 * pi / 17 + sin(j * 3) * 0.12
        r = 48 if j % 3 == 0 else 31 + sin(7 * j) * 9
        tip = r * (0.72 + 0.35 * f)
        tail = tip * f
        base = tail + (tip - tail) * 0.29
        for width, ink in [(0.22, "#f53332"), (0.14, "#ffb11b"), (0.08, "#fff7c0")]:
            w = width * (1 - f)
            p(ink, point(a, tail), point(a - w, base), point(a, tip), point(a + w, base))
    for j in range(9):
        a = j * 2 * pi / 9 + 0.34
        r = 20 + 30 * f
        frame.stroke(MILK if j % 2 else GOLD[3], 1, point(a, r), point(a, r - 7 * (1 - f)))
    return frame.finish()


def bake(name, frames, cols, split_only):
    path = SOURCE / f"{name}.gif"
    if not split_only:
        cells = [*frames]
        cells[0].save(
            path,
            save_all=True,
            append_images=cells[1:],
            transparency=0,
            disposal=2,
            duration=50,
            optimize=False,
            loop=0,
        )
    with Image.open(path) as gif:
        w, h = gif.size
        assert gif.n_frames % cols == 0
        sheet = Image.new("RGBA", (w * cols, h * (gif.n_frames // cols)))
        for i in range(gif.n_frames):
            gif.seek(i)
            image = gif.convert("RGBA")
            bounds = image.getbbox()
            assert min(bounds[:2]) > 0 and bounds[2] < w and bounds[3] < h, (name, i, bounds)
            sheet.paste(image, (i % cols * w, i // cols * h))
        sheet.save(OUT / f"{name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--split-only", action="store_true")
    args = parser.parse_args()
    bake("impact", (impact(i) for i in range(8)), 8, args.split_only)
    for right, name in enumerate(("rook", "sable")):
        bake(name, (Fighter(right).pose(i) for i in range(40)), 8, args.split_only)
