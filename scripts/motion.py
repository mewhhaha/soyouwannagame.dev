"""Draw the side-view cast as animated GIFs, then pack the decoded exposures for stage.goose."""

import argparse
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw

S = 112
SOURCE = Path("art-source/motion")
DEST = Path("src/engine/art")
HEROES = ("climber", "wisp", "courier-tail", "rogue", "pilot", "acrobat")
# The vault plays in movement order. Stage addresses these poses by semantic ID.
VAULT = ("stand", "brace", "dash", "reach", "ascend", "tuck", "descend", "land")
ACTIONS = ("stand", "ascend", "tuck", "descend", "brace", "dash", "reach", "land")
# Heel, knee and toe keyed in pairs, from contact to the passing pose and flight.
# Feet travel back at a steady rate while planted. The other leg is half a cycle out.
LEGS = [
    (72, 80, 74, 101, 11, -4),
    (68, 80, 61, 102, 12, 0),
    (59, 82, 48, 102, 12, 0),
    (48, 82, 34, 98, 10, 5),
    (43, 83, 27, 90, 6, 9),
    (50, 84, 32, 82, 3, 11),
    (64, 78, 44, 88, 5, 10),
    (73, 74, 62, 92, 9, 6),
]
ARMS = [
    (43, 55, 33, 66),
    (45, 56, 35, 68),
    (49, 60, 48, 69),
    (56, 62, 66, 65),
    (68, 60, 80, 51),
    (67, 59, 80, 50),
    (66, 60, 77, 54),
    (53, 61, 60, 69),
]
# Hip offset, forward lean, far and near leg, far and near elbow and fist.
KEYS = {
    "stand": (0, 0, (63, 84, 63, 102, 11, 0), (48, 85, 47, 102, 12, 0), (69, 57, 72, 70), (44, 58, 46, 71)),
    "brace": (5, 4, (71, 86, 71, 102, 11, 0), (48, 89, 40, 102, 11, 0), (72, 56, 81, 48), (54, 64, 69, 56)),
    "dash": (4, 17, (46, 83, 27, 92, 9, 6), (72, 80, 60, 92, 7, 9), (80, 65, 98, 60), (50, 60, 35, 53)),
    "reach": (-2, 9, (67, 81, 60, 94, 8, 7), (41, 80, 33, 92, 5, 10), (77, 40, 87, 25), (52, 58, 38, 61)),
    "ascend": (-2, 5, (73, 66, 76, 82, 10, 4), (43, 81, 34, 92, 5, 10), (71, 43, 83, 35), (42, 55, 31, 67)),
    "tuck": (-1, 7, (75, 72, 64, 87, 11, 3), (58, 81, 40, 84, 4, 10), (76, 54, 85, 47), (45, 57, 43, 69)),
    "descend": (0, 1, (68, 82, 69, 97, 11, -3), (45, 82, 33, 95, 7, 8), (74, 48, 87, 42), (38, 45, 25, 38)),
    "land": (11, 9, (76, 89, 69, 102, 12, 0), (48, 91, 36, 101, 12, 1), (82, 64, 88, 79), (53, 80, 63, 94)),
}
INK = "#20152f"
PLUM = "#492539"
HONEY = "#f59a38"
LIGHT = "#ffe89b"
MILK = "#fff7e2"
RED = "#db3632"
MINT = "#5dfff1"


class Cel:
    """Hard-edged ramps and a shared two-pixel ink silhouette at game resolution."""

    def __init__(self):
        self.palette = ["#000000"]
        self.im = Image.new("P", (S, S))
        self.pen = ImageDraw.Draw(self.im)

    def paint(self, c):
        if c not in self.palette:
            self.palette.append(c)
        return self.palette.index(c)

    def polygon(self, c, *ps, edge=0):
        points = [(round(x), round(y)) for x, y in ps]
        if edge:
            self.pen.line(points + [points[0]], self.paint(INK), 2 * edge + 1, joint="curve")
        self.pen.polygon(points, self.paint(c))

    def dot(self, x, y, r, h, c, edge=0):
        if edge:
            self.dot(x, y, r + edge, h + edge, INK)
        self.pen.ellipse((round(x - r), round(y - h), round(x + r), round(y + h)), self.paint(c))

    def stroke(self, c, w, *points):
        for x, y in points:
            self.dot(x, y, w, w, c)
        self.pen.line([(round(x), round(y)) for x, y in points], self.paint(c), 2 * w + 1, joint="curve")

    def finish(self):
        self.im.putpalette(b"".join(bytes.fromhex(c[1:]) for c in self.palette))
        self.im.info["transparency"] = 0
        return self.im

    def limb(self, parts, light, base, shade, r):
        a, b, c = parts
        self.stroke(INK, r + 2, a, b, c)
        self.stroke(shade, r, a, b, c)
        self.stroke(base, r - 1, (a[0] + 1, a[1]), (b[0] + 1, b[1] - 1), (c[0] + 1, c[1] - 1))
        self.stroke(light, 1, (a[0] + r - 2, a[1] - 2), (b[0] + r - 2, b[1] - 3))

    def leg(self, hip, v, near):
        k, l, x, y, dx, dy = v
        dark = "#27213e"
        self.limb(
            (hip, (k, l), (x, y)), *(("#807393", "#493e65", dark) if near else ("#473855", "#362748", INK)), 5
        )
        self.stroke(INK, 7, (x, y - 6), (x, y))
        self.stroke(PLUM, 6, (x, y - 5), (x, y))
        self.stroke(INK, 6, (x, y + 1), (x + dx, y + dy + 1))
        self.stroke("#932d36" if near else "#632036", 5, (x, y - 1), (x + dx, y + dy - 1))
        self.stroke(
            "#ff7650" if near else "#a44a42", 2, (x + dx * 0.6 + 1, y + dy * 0.6 - 3), (x + dx, y + dy - 3)
        )
        self.stroke("#462739", 1, (x, y + 4), (x + dx, y + dy + 4))
        self.stroke(LIGHT if near else "#bb7960", 1, (x - 4, y - 8), (x + 4, y - 8))
        self.dot(x + 1, y - 4, 2, 1, HONEY)

    def arm(self, shoulder, v, near, ramp):
        k, l, x, y = v
        self.limb((shoulder, (k, l), (x, y)), *ramp, 5)
        self.dot(0.4 * k + 0.6 * x, 0.4 * l + 0.6 * y, 7, 6, LIGHT if near else HONEY, 1)
        self.dot(x, y, 7, 7, PLUM, 2)
        self.dot(x + 1, y - 2, 5, 4, "#a3503b" if near else "#783044")
        self.dot(x + 2, y - 4, 2, 1, "#ffb25d")
        self.dot(x - 4, y + 1, 3, 3, "#74393b", 1)

    def ribbon(self, x, y, phase, lift, ramp, width=1):
        for branch in (1, 0):
            top = []
            bottom = []
            for i in range(19):
                t = i / 18
                wave = sin(phase - 6 * t + branch) * 5 * t
                a = x - t * (x - 5 - branch * 7)
                b = y + wave + t * (lift + branch * 13)
                top.append((a, b))
                bottom.append((a, b + (5 + 4 * t) * width - branch * 2))
            self.polygon(ramp[2], *top, *reversed(bottom), edge=2)
            self.polygon(ramp[1], *top, *reversed([(a, b - 3) for a, b in bottom]))
            self.stroke(ramp[0], 1, *top[2:-2])
            self.stroke(ramp[2], 1, top[-1], bottom[-1])

    def climber(self, x, y):
        # The fur ruff follows the face. The copper goggles sit above the hairline.
        d, p = self.dot, self.polygon
        p(
            "#942241",
            (x - 28, y + 9),
            (x - 25, y - 3),
            (x - 13, y - 17),
            (x + 1, y - 20),
            (x + 8, y + 12),
            (x - 10, y + 16),
            edge=2,
        )
        d(x - 7, y, 19, 20, "#c5302c", 2)
        d(x - 6, y - 3, 18, 17, "#fc5d21")
        p("#ff9d23", (x - 23, y), (x - 18, y - 12), (x - 8, y - 18), (x + 4, y - 16), (x - 9, y - 12))
        for i in range(9):
            a = 1.85 + i * 0.49
            a, b = x + 5 + 16 * cos(a), y + 17 * sin(a)
            d(a, b, 6, 6, "#d58c60", 2)
            d(a + 1, b - 2, 5, 5, "#ffde9e")
            d(a + 2, b - 4, 3, 2, MILK)
        d(x + 7, y + 1, 14, 16, PLUM, 2)
        d(x + 11, y + 4, 11, 12, "#ba5140")
        d(x + 14, y + 3, 9, 10, "#f59657")
        p(
            INK,
            (x - 6, y - 8),
            (x + 8, y - 15),
            (x + 20, y - 9),
            (x + 24, y - 3),
            (x + 16, y - 5),
            (x + 7, y + 3),
            (x + 7, y - 3),
            (x, y + 8),
        )
        p("#744238", (x - 4, y - 7), (x + 8, y - 12), (x + 18, y - 8), (x + 5, y - 7), (x + 3, y - 2))
        d(x + 15, y + 4, 4, 6, MILK)
        d(x + 17, y + 4, 3, 6, INK)
        d(x + 17, y + 1, 1, 1, MILK)
        self.stroke(INK, 1, (x + 11, y - 3), (x + 19, y - 1))
        self.stroke("#e45539", 1, (x + 7, y + 8), (x + 10, y + 8))
        for i in [17, 3]:
            d(x + i, y - 13, 8, 7, HONEY, 2)
            d(x + i, y - 14, 6, 5, "#16405a", 1)
            d(x + i + 1, y - 16, 5, 3, "#16b6bf")
            self.stroke(MILK, 1, (x + i - 2, y - 15), (x + i, y - 17))

    def courier(self, x, y):
        d, p = self.dot, self.polygon
        fur = "#c44127"
        for a, b in [(-11, -11), (9, -9)]:
            p(
                fur,
                (x + a - 6, y + b + 4),
                (x + a - 12, y + b - 13),
                (x + a - 4, y + b - 9),
                (x + a - 6, y + b - 13),
                (x + a + 7, y + b - 5),
                (x + a + 8, y + b + 5),
                edge=2,
            )
            p(LIGHT, (x + a - 4, y + b + 1), (x + a - 8, y + b - 9), (x + a + 4, y + b))
        d(x, y, 21, 17, fur, 2)
        d(x + 4, y, 17, 16, "#fc8137")
        d(x + 10, y + 6, 15, 10, "#ffecb6", 2)
        d(x + 8, y, 9, 12, "#ffecb6")
        p(
            "#ffecb6",
            (x + 5, y + 5),
            (x - 16, y + 5),
            (x - 9, y + 8),
            (x - 13, y + 10),
            (x, y + 13),
            (x + 9, y + 15),
        )
        d(x + 11, y - 1, 4, 8, INK)
        d(x + 12, y - 4, 1, 2, MILK)
        d(x + 23, y + 3, 4, 3, INK)
        d(x + 23, y + 2, 1, 1, "#baa4bb")
        self.stroke(PLUM, 1, (x + 18, y + 9), (x + 12, y + 10), (x + 9, y + 8))
        self.stroke(INK, 3, (x - 19, y), (x - 4, y - 8))
        self.stroke("#894044", 1, (x - 19, y), (x - 4, y - 8))
        for a in [13, -2]:
            d(x + a, y - 12, 8, 7, HONEY, 2)
            d(x + a, y - 12, 6, 5, "#5f3141", 1)
            self.stroke(LIGHT, 1, (x + a - 3, y - 14), (x + a + 1, y - 10))
        d(x - 14, y + 3, 4, 5, fur, 1)
        d(x - 14, y + 2, 2, 2, "#ffbb6e")

    def tail(self, y, phase, lift):
        # The tip lags the base by a quarter turn.
        x = 27 + 3 * sin(phase)
        a = y - 23 + 4 * cos(phase) + lift * 0.46
        d = self.dot
        dark = "#9e3030"
        orange = "#ec5428"
        cream = "#ffe09c"
        self.stroke(INK, 10, (49, y), (33, y + 1), (21, y - 8), (x - 4, a))
        d(x, a, 20, 20, dark, 2)
        self.stroke(dark, 8, (49, y), (32, y + 1), (21, y - 8), (x - 4, a))
        d(x - 1, a - 3, 18, 16, orange)
        d(x - 2, a - 7, 14, 10, "#ff8537")
        self.polygon(orange, (x - 17, a - 10), (x - 8, a - 21), (x - 9, a - 12), (x + 4, a - 17))
        d(x + 2, a + 3, 13, 12, cream)
        d(x - 1, a + 6, 9, 8, "#ffb161")
        d(x - 1, a + 9, 6, 7, dark)
        self.stroke("#ffbe63", 3, (x - 13, a - 7), (x - 7, a - 12), (x - 3, a - 12))
        self.stroke("#ff9341", 3, (18, y - 16), (23, y - 6), (31, y - 3))

    def hood(self, x, y, spirit):
        # A feathered cowl and a gilded owl mask for the underground cast.
        d, p = self.dot, self.polygon
        dark, mid, high = ("#351f59", "#713d97", "#bf7be3") if spirit else ("#731439", "#be1535", "#ff533a")
        p(
            dark,
            (x - 15, y + 12),
            (x - 30, y - 5),
            (x - 35, y - 3),
            (x - 20, y - 16),
            (x - 3, y - 20),
            (x + 13, y - 14),
            (x + 19, y + 4),
            edge=2,
        )
        d(x - 4, y, 20, 19, mid, 2)
        p(high, (x - 24, y - 6), (x - 14, y - 16), (x - 2, y - 19), (x + 11, y - 15), (x - 8, y - 13))
        p(dark, (x - 25, y + 1), (x - 10, y - 7), (x - 15, y + 2), (x + 3, y + 10), (x - 10, y + 15))
        if spirit:
            p(
                "#c29195",
                (x - 7, y - 14),
                (x + 4, y - 12),
                (x + 17, y - 18),
                (x + 24, y + 1),
                (x + 11, y + 20),
                (x - 3, y + 13),
                edge=2,
            )
            p(
                MILK,
                (x - 13, y - 20),
                (x + 8, y - 12),
                (x + 17, y - 17),
                (x + 23, y),
                (x + 13, y + 15),
                (x + 1, y + 9),
            )
            d(x + 11, y, 7, 9, INK, 1)
            d(x + 13, y, 3, 6, "#ef8845")
            d(x + 14, y - 1, 2, 4, LIGHT)
            p(
                "#eda23b",
                (x + 19, y + 2),
                (x + 29, y + 7),
                (x + 21, y + 12),
                (x + 22, y + 8),
                (x + 16, y + 6),
                edge=1,
            )
            p("#c698bd", (x - 10, y - 17), (x + 9, y - 9), (x + 2, y - 9), (x + 1, y - 5))
            d(x - 6, y + 5, 3, 3, HONEY, 1)
        else:
            p(INK, (x - 8, y + 10), (x + 6, y - 9), (x + 21, y - 8), (x + 18, y + 13), (x + 6, y + 17))
            p(high, (x - 11, y + 8), (x + 3, y - 10), (x + 15, y - 14), (x + 24, y - 7), (x + 9, y - 8))
            p(HONEY, (x + 5, y - 1), (x + 15, y + 2), (x + 12, y + 7), (x + 8, y + 6))
            d(x + 11, y + 3, 1, 2, LIGHT)
            p("#521738", (x - 4, y + 11), (x + 17, y + 8), (x + 15, y + 15), (x + 1, y + 20))

    def cloak(self, x, y, phase, spirit):
        colours = (
            ("#3c255f", "#7346a6", "#a26be2", "#deb5fb")
            if spirit
            else ("#6a1734", "#af1833", "#ed3438", "#ff8a45")
        )
        for i in range(3):
            a = 5 + i * 14
            b = y + 4 + 7 * sin(phase - i) + i * 4
            p = self.polygon
            p(
                colours[0],
                (x, y - 27),
                (x + 9, y),
                (a + 19, b - 4),
                (a + 4, b + 5),
                (a + 6, b - 4),
                (a, b),
                (a + 7, b - 14),
                edge=2,
            )
            p(colours[1], (x, y - 27), (x + 2, y - 10), (a + 6, b - 7), (a, b), (a + 7, b - 14))
            p(colours[2], (x, y - 27), (a + 7, b - 9), (a, b), (a + 7, b - 14))
            p(colours[3], (x - 8, y - 24), (a + 7, b - 13), (a, b), (a + 9, b - 11))

    def satchel(self, x, y):
        self.stroke(INK, 3, (x + 7, y - 20), (43, y - 3))
        self.stroke(HONEY, 1, (x + 7, y - 20), (43, y - 3))
        self.polygon("#af4824", (32, y - 9), (49, y - 5), (47, y + 7), (29, y + 4), edge=2)
        self.polygon("#ffe6a1", (32, y - 9), (49, y - 5), (39, y), (34, y - 5))
        self.dot(39, y - 2, 2, 2, RED, 1)

    def pilot(self, x, y):
        d, p = self.dot, self.polygon
        d(x, y, 24, 21, "#8e8092", 2)
        d(x + 1, y - 4, 23, 17, "#ffe2b8")
        d(x + 2, y - 6, 21, 15, MILK)
        d(x + 10, y - 2, 18, 14, "#142444", 2)
        d(x + 11, y - 4, 16, 11, "#126184")
        d(x + 10, y - 7, 14, 7, "#02b0c2")
        p(MINT, (x - 1, y - 7), (x + 3, y - 12), (x + 12, y - 13), (x + 21, y - 10), (x + 10, y - 9))
        d(x + 6, y - 8, 3, 2, MILK)
        self.stroke("#28fedd", 1, (x + 17, y + 5), (x + 22, y + 3))
        self.stroke("#f48c20", 2, (x - 15, y - 4), (x - 10, y - 15), (x - 4, y - 19))
        d(x - 12, y + 1, 10, 11, "#e3681e", 2)
        d(x - 12, y - 1, 8, 8, "#ffb541")
        d(x - 12, y, 5, 5, "#155073", 1)
        d(x - 11, y - 1, 3, 3, MINT)
        self.stroke("#fff7e2", 1, (x + 7, y + 14), (x + 16, y + 12))
        self.stroke("#bf6529", 1, (x + 4, y + 11), (x + 4, y + 15))

    def acrobat(self, x, y):
        d, p = self.dot, self.polygon
        d(x, y + 3, 16, 16, "#7f3332", 2)
        d(x + 5, y + 4, 12, 14, "#ce703d")
        d(x + 10, y + 3, 8, 10, "#f8a351")
        d(x + 13, y + 3, 3, 5, INK)
        d(x + 14, y + 1, 1, 1, MILK)
        self.stroke(INK, 1, (x + 7, y - 3), (x + 16, y - 1))
        d(x - 4, y + 3, 4, 5, "#cc6439", 1)
        d(x - 4, y + 9, 3, 3, HONEY, 1)
        d(x - 3, y + 8, 1, 1, MILK)
        p(
            INK,
            (x - 16, y - 6),
            (x + 11, y - 13),
            (x + 19, y - 5),
            (x + 8, y - 7),
            (x, y + 3),
            (x - 2, y - 2),
            (x - 9, y + 8),
        )
        d(x - 4, y - 10, 20, 13, "#c47b58", 2)
        d(x - 4, y - 12, 20, 11, "#ffd9a3")
        p(
            MILK,
            (x - 22, y - 12),
            (x - 14, y - 20),
            (x + 10, y - 19),
            (x - 10, y - 15),
            (x + 5, y - 16),
            (x - 17, y - 8),
        )
        p(
            "#edaf6c",
            (x - 16, y - 8),
            (x + 12, y - 18),
            (x + 17, y - 9),
            (x + 4, y - 8),
            (x - 14, y + 1),
            edge=1,
        )
        p(MILK, (x - 16, y - 8), (x + 10, y - 17), (x + 17, y - 12), (x + 2, y - 11), (x - 12, y - 3))
        d(x + 8, y - 11, 4, 5, HONEY, 1)
        d(x + 8, y - 12, 2, 3, "#e93735")
        d(x + 9, y - 13, 1, 1, MILK)

    def coin(self, i):
        # The edge stays visible when the face turns away from the light.
        a = pi * i / 8
        w = 34 * abs(cos(a))
        x = 56 + 5 * sin(2 * a)
        d = self.dot
        d(56, 56, w + 6, 44, "#9b3429", 5)
        for k in range(-30, 31, 10):
            self.stroke(HONEY, 2, (56 - w * 0.6, 56 + k), (56 + w * 0.6, 56 + k))
        d(x, 56, w + 1, 43, "#ee6b15")
        d(x, 51, w, 39, "#ffec67")
        if w > 8:
            d(x, 55, w * 0.76, 32, "#bc4a16")
            d(x, 59, w * 0.7, 28, "#ffae14")
            self.polygon("#fff295", (x, 29), (x + w * 0.48, 53), (x, 78), (x - w * 0.46, 53))
            self.polygon("#f58e14", (x, 29), (x + w * 0.48, 53), (x, 54))
            self.polygon(MILK, (x, 29), (x, 54), (x - w * 0.46, 53))
        if i < 3:
            d(x - w * 0.48, 22, 4, 10, MILK)
            d(x - w * 0.48, 22, 9, 3, MILK)
        return self.finish()

    def burst(self, i):
        # Eight shards feather away from the activation point.
        f = (i + 1) / 8
        for k in range(8):
            a = pi * k / 4 + 0.21
            r = (51 - 10 * (k % 2)) * (1 - (1 - f) ** 2)
            x, y = 56 + cos(a) * r, 56 + sin(a) * r
            u, v = cos(a) * (10 - 9 * f), sin(a) * (10 - 9 * f)
            self.polygon(
                MINT,
                (x + u, y + v),
                (x + v * 0.45, y - u * 0.45),
                (x - u, y - v),
                (x - v * 0.45, y + u * 0.45),
            )
            self.dot(x, y, 1, 1, MILK)
        return self.finish()

    def flurry(self, i):
        # Loop by translating a periodic field of snowflakes by exactly one tile.
        for j in range(11):
            a = pi * 2 * (i / 16 + j * 0.07)
            y = (j * 31 + 7 * i + 4 * sin(a)) % 112
            x = (j * 41 - 7 * i + 6 * cos(a)) % 112
            self.stroke(MILK if j % 2 else "#b3deff", 1 if j % 3 == 0 else 0, (x + 1, y - 1), (x - 1, y + 1))
        return self.finish()

    def glints(self, i):
        for j in range(17):
            t = (i + 5 * j) % 16
            x, y = (j * 27 + 0.6 * t) % 94 + 8, (j * 41) % 88 + 12
            w = 5 - abs(8 - t)
            if w <= 0:
                continue
            self.stroke(MILK if t in (7, 8, 9) else "#94ffff", 1, (x - w, y), (x + w, y))
            if w > 4:
                self.stroke(MILK, 0, (x, y - w * 1.5), (x, y + w * 1.5))
        return self.finish()

    def gull(self, i):
        # Fold the primary feathers at the bottom of the downstroke.
        d, p = self.dot, self.polygon
        a = [-34, -24, -4, 20, 34, 22, 6, -18][i]
        b = [-39, -36, -20, 12, 38, 33, 12, -16][i]

        def wing(x, y):
            p(
                "#567aaa",
                (x - 13, y),
                (x - 16, y + a * 0.5),
                (x - 9, y + a),
                (x + 23, y + b),
                (x + 16, y + b * 0.75),
                (x + 26, y + b * 0.6),
                (x + 7, y + 6),
                edge=3,
            )
            p(
                "#e2e8fb",
                (x - 12, y + 1),
                (x - 14, y + a * 0.5),
                (x - 7, y + a * 0.9),
                (x + 12, y + b * 0.9),
                (x + 5, y + 3),
            )
            self.stroke(MILK, 2, (x - 12, y), (x - 12, y + a * 0.6), (x - 6, y + a), (x + 10, y + b))

        wing(53, 53)
        p("#8ab4d6", (63, 55), (95, 42), (89, 53), (99, 59), (66, 65), edge=3)
        p(HONEY, (30, 46), (11, 52), (8, 58), (29, 58), edge=3)
        d(52, 57, 28, 14, "#9bbee5", 3)
        d(35, 49, 14, 14, MILK, 3)
        d(50, 54, 24, 11, MILK)
        d(30, 48, 3, 4, INK)
        d(29, 47, 1, 1, MILK)
        self.stroke(INK, 1, (25, 42), (35, 45))
        self.stroke(RED, 3, (42, 41), (46, 53), (41, 62))
        self.stroke(RED, 2, (43, 47), (56, 39), (69, 39 + sin(pi * i / 4) * 4))
        wing(64, 55)
        return self.finish()

    def hero(self, name, key):
        is_run = isinstance(key, int)
        if is_run:
            dy = (0, 3, 1, -2)[key % 4]
            lean = 7
            legs = LEGS[(key + 4) % 8], LEGS[key]
            arms = ARMS[(key + 4) % 8], ARMS[key]
            phase = key * pi / 4
        else:
            dy, lean, *parts = KEYS[key]
            legs, arms = parts[:2], parts[2:]
            phase = VAULT.index(key) * pi / 4
        y = 64 + dy
        x = 55 + lean
        lift = {"stand": 11, "ascend": 16, "descend": -21, "land": -12, "dash": -1}.get(key, -7)
        fire = ("#ffba47", "#f85c23", "#9e2331")
        scarf = ("#82ffdf", "#07b2af", "#0c526f")
        spirit = name == "wisp"
        if name == "courier-tail":
            self.tail(y, phase, lift)
            scarf = ("#ff9c54", "#fa3831", "#921635")
            fire = ("#d7ec74", "#80a443", "#22555a")
        if spirit:
            scarf = ("#eba1ff", "#945ad1", "#582b70")
            fire = ("#995ecb", "#563879", "#27203f")
        if name == "rogue":
            scarf = ("#ff9862", "#dc172d", "#6a1535")
            fire = ("#db8e50", "#6a3340", "#412439")
        if name == "pilot":
            fire = (MILK, "#ffc079", "#a1492a")
            scarf = (MINT, "#108da3", "#132b46")
        if name == "acrobat":
            fire = ("#63b3ff", "#3e65ab", "#2d2456")
            scarf = (MILK, "#ffe0a6", "#a85a47")
        if name in ("rogue", "wisp"):
            self.cloak(x, y, phase, spirit)
        elif name == "acrobat":
            self.ribbon(x - 8, y - 42, phase, lift * 0.62, scarf, 0.75)
        elif name != "pilot":
            self.ribbon(x - 4, y - 28, phase, lift, scarf)
        self.leg((58, y), legs[0], False)
        self.arm((x + 5, y - 17), arms[0], False, ("#fd8334", "#bf3227", "#6a2133"))
        self.leg((51, y), legs[1], True)
        d = self.dot
        self.stroke(INK, 15, (x, y - 17), (55, y - 3))
        self.stroke(fire[2], 13, (x, y - 17), (55, y - 3))
        self.stroke(fire[1], 11, (x + 2, y - 17), (58, y - 5))
        self.stroke(fire[0], 2, (x + 9, y - 18), (65, y - 4))
        self.stroke("#ffcc7c", 2, (43, y + 3), (66, y + 3))
        self.stroke(PLUM, 3, (43, y - 4), (67, y - 4))
        d(64, y - 4, 4, 4, HONEY, 1)
        d(64, y - 4, 2, 2, PLUM)
        if name == "pilot":
            a = x - 23
            self.stroke(INK, 9, (a, y - 20), (a - 5, y - 5))
            self.stroke("#695778", 7, (a, y - 20), (a - 5, y - 5))
            self.stroke(MINT, 3, (a - 4, y - 19), (a - 8, y - 7))
            self.stroke(MILK, 2, (a - 7, y - 23), (a, y - 21))
        if name == "courier-tail":
            self.satchel(x, y)
        if name == "climber":
            # Canvas pack with a rolled blanket and brass clasp.
            a = x - 21
            self.stroke(INK, 10, (a, y - 18), (a - 3, y - 6))
            self.stroke("#904132", 8, (a, y - 18), (a - 3, y - 6))
            self.stroke("#d17734", 4, (a - 5, y - 17), (a - 7, y - 8))
            d(a - 3, y - 19, 9, 8, "#ce7035", 2)
            d(a - 4, y - 20, 6, 5, PLUM)
            d(a - 4, y - 20, 4, 3, HONEY)
            d(a - 4, y - 20, 1, 1, PLUM)
            d(a - 5, y - 7, 2, 2, LIGHT)
        self.arm((x - 8, y - 17), arms[1], True, fire)
        if name == "pilot":
            self.pilot(x, y - 35)
        if name == "acrobat":
            self.acrobat(x + 5, y - 36)
        if name == "climber":
            self.climber(x + 3, y - 36)
        if name == "courier-tail":
            self.courier(x + 2, y - 34)
        if name in ("wisp", "rogue"):
            self.hood(x + 3, y - 36, spirit)
        if name == "acrobat":
            y += 5
        self.stroke(INK, 6, (x - 9, y - 27), (x + 11, y - 21))
        self.stroke(scarf[2], 4, (x - 9, y - 27), (x + 11, y - 21))
        self.stroke(scarf[1], 3, (x - 9, y - 28), (x + 11, y - 23))
        self.stroke(scarf[0], 1, (x - 5, y - 30), (x + 10, y - 25))
        if spirit:
            d(x + 6, y - 21, 5, 6, HONEY, 2)
            d(x + 6, y - 22, 3, 4, "#0eb7c1", 1)
            d(x + 7, y - 24, 1, 1, MILK)
        # Recolour the common leathers for each costume.
        ramps = {
            "wisp": ("#1c1436", "#32224a", "#9575ce", "#352850", "#8963bf"),
            "rogue": ("#382033", "#5f2d35", "#a65838", "#5e2e30", "#d68442"),
            "pilot": ("#605879", "#907e89", MILK, "#dd6823", "#ffcc53"),
            "acrobat": ("#8d5553", "#efb578", MILK, "#653234", "#c68c57"),
            "courier-tail": ("#263d42", "#556438", "#bac46a", "#d42227", MILK),
        }
        if name in ramps:
            for a, b in zip(("#27213e", "#493e65", "#807393", "#932d36", "#ff7650"), ramps[name]):
                if a in self.palette:
                    self.palette[self.palette.index(a)] = b
        return self.finish()


def animate(name):
    for take, keys in [("run", range(8)), ("vault", VAULT)]:
        frames = [Cel().hero(name, k) for k in keys]
        frames[0].save(
            SOURCE / f"{name}-{take}.gif",
            save_all=True,
            append_images=frames[1:],
            loop=0,
            transparency=0,
            disposal=2,
            optimize=False,
            duration=[60, 60, 60, 70] * 2 if take == "run" else [300, 100, 120, 110, 160, 120, 160, 120],
        )


def pack(path, order, sheet):
    with Image.open(path) as gif:
        assert gif.size == (S, S) and gif.n_frames == len(order)
        for i, slot in enumerate(order):
            gif.seek(i)
            image = gif.convert("RGBA")
            left, top, right, bottom = image.getbbox()
            if path.stem not in ("flurry", "glints"):
                assert min(left, top) > 0 and max(right, bottom) < S, (path, i, image.getbbox())
            sheet.paste(image, (slot * S, 0))
    return sheet


def split(name):
    sheet = Image.new("RGBA", (S * 16, S))
    for take, order in [("run", range(8)), ("vault", [8 + ACTIONS.index(k) for k in VAULT])]:
        pack(SOURCE / f"{name}-{take}.gif", order, sheet)
    sheet.save(DEST / f"{name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--split-only", action="store_true", help="Use existing GIFs, including manual edits."
    )
    args = parser.parse_args()
    SOURCE.mkdir(parents=True, exist_ok=True)
    out = Path("public/art/motion")
    out.mkdir(parents=True, exist_ok=True)
    for draw, count, ms in [
        (Cel.gull, 8, 50),
        (Cel.coin, 8, 80),
        (Cel.burst, 8, 40),
        (Cel.flurry, 16, 130),
        (Cel.glints, 16, 90),
    ]:
        path = SOURCE / f"{draw.__name__}.gif"
        if not args.split_only:
            frames = [draw(Cel(), i) for i in range(count)]
            frames[0].save(
                path,
                save_all=True,
                append_images=frames[1:],
                transparency=0,
                loop=0,
                disposal=2,
                optimize=False,
                duration=ms,
            )
        pack(path, range(count), Image.new("RGBA", (count * S, S))).save(
            out / f"{path.stem}.webp", lossless=True
        )
    for name in HEROES:
        if not args.split_only:
            animate(name)
        split(name)
