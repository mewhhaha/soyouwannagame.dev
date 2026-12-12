"""Paint the Warder's UV tiles at the native resolution of the software renderer."""

from math import cos, sin
from random import Random

from PIL import Image, ImageColor, ImageDraw

rng = Random(53)
sheet = Image.new("RGB", (160, 96))


def tile(base):
    img = Image.new("RGB", (32, 32), base)
    return img, ImageDraw.Draw(img)


def store(index, img, noise=0):
    if noise:
        for y in range(32):
            for x in range(32):
                l = rng.randint(-noise, noise)
                img.putpixel(
                    (x, y), tuple(max(0, min(255, c + l)) for c in img.getpixel((x, y)))
                )
    sheet.paste(img, ((index % 5) * 32, (index // 5) * 32))


# The front half of the head unwraps across the full width of this portrait.
def portrait():
    img, d = tile("#703525")
    d.polygon([(3, 4), (27, 3), (29, 21), (18, 30), (10, 28), (3, 21)], "#ae5636")
    d.polygon(
        [(5, 6), (26, 4), (25, 16), (22, 21), (19, 26), (12, 26), (8, 19)], "#dc8550"
    )
    d.polygon([(9, 4), (24, 3), (22, 10), (16, 12), (8, 10)], "#ffb473")
    d.line([(10, 8), (15, 9), (20, 8)], "#d9844c")
    for s in [-1, 1]:

        def pts(*pairs, s=s):
            return [(round(15.5 + s * x), y) for x, y in pairs]

        d.polygon(pts((2, 12), (9, 9), (11, 13), (7, 17), (2, 15)), "#8e422a")
        d.polygon(pts((1, 12), (8, 9), (10, 10), (4, 13), (2, 14)), "#371c1b")
        d.line(pts((3, 14), (7, 13), (9, 13)), "#f5e1b5", 2)
        d.line(pts((5, 13), (5, 15)), "#153346", 2)
        d.point(pts((4, 13)), "#b4e8df")
        d.line(pts((1, 13), (7, 12), (9, 12)), "#3b1a12")
        d.polygon(pts((3, 17), (10, 15), (9, 18), (6, 20)), "#ffb273")
        d.line(pts((5, 16), (10, 14)), "#9b4628")
        d.polygon(pts((12, 14), (16, 16), (15, 21), (13, 20)), "#bf683a")
        d.line(pts((13, 16), (14, 18)), "#ffae65")
        d.polygon(
            pts(
                (3, 20),
                (9, 20),
                (11, 15),
                (12, 22),
                (8, 28),
                (3, 31),
                (0, 31),
                (0, 27),
                (4, 25),
                (6, 23),
            ),
            "#602710",
        )
        d.line(pts((1, 20), (4, 20), (7, 23), (8, 25)), "#3b180e", 2)
        d.line(pts((2, 21), (4, 21), (7, 24)), "#b45828")
        d.line(pts((11, 21), (8, 26), (4, 29)), "#9e4621")
    d.polygon([(15, 13), (18, 19), (13, 19)], "#a45231")
    d.line([(15, 13), (14, 18), (16, 18)], "#ffca83", 2)
    d.line([(14, 19), (17, 19)], "#6a2b17")
    d.line([(11, 23), (15, 22), (20, 23)], "#3e1811", 2)
    d.line([(13, 24), (18, 24)], "#ec996e")
    d.line([(12, 26), (18, 26)], "#9e4023")
    d.line([(8, 7), (11, 14), (12, 18)], "#a14830")
    d.line([(9, 7), (11, 11)], "#ffe1a0")
    d.polygon(
        [
            (0, 0),
            (31, 0),
            (31, 15),
            (27, 17),
            (25, 8),
            (22, 5),
            (16, 7),
            (8, 4),
            (5, 13),
            (4, 17),
            (0, 15),
        ],
        "#482011",
    )
    d.line([(3, 11), (5, 3), (12, 3), (16, 5), (26, 2), (28, 11)], "#b05623", 2)
    store(0, img, 5)


def cloth_and_metal():
    for index, colours in enumerate(
        [
            ("#421915", "#82371b", "#c1682e", "#ea9941"),  # hair
            ("#0b172a", "#31455b", "#81919d", "#e3edf2"),  # steel
            ("#410e16", "#912324", "#dd4429", "#ff9960"),  # scarf
            ("#17182d", "#183b53", "#2b687b", "#599694"),  # tunic
            ("#160f13", "#46231b", "#844026", "#b06738"),  # hide
            ("#58311b", "#a35825", "#ebb84a", "#fff2a3"),  # trim
        ],
        1,
    ):
        img, d = tile(colours[1])
        for y in range(32):
            for x in range(32):
                if index == 1:
                    t = (
                        0.51
                        + 0.26 * sin(2.4 * x + 0.6 * sin(y * 0.27 + x * 0.12))
                        + 0.17 * cos(0.6 * x + 0.16 * y)
                        - y * 0.006
                    )
                elif index == 5:
                    t = (
                        0.37
                        + 0.09 * cos(0.44 * x)
                        + 0.07 * sin(0.43 * y)
                        + 0.06 * cos(x * 0.3 + y * 0.46)
                    )
                elif index in (2, 6):
                    t = (
                        0.49
                        + 0.24 * cos(x * 0.43)
                        + 0.13 * sin(y * 0.19)
                        + 0.17 * cos(x * 0.64 - 0.04 * y)
                    )
                else:
                    t = (
                        0.52
                        + 0.18 * cos(x * 0.62 + 0.4 * y)
                        + 0.12 * sin(y * 0.68 - 0.18 * x)
                        - y * 0.006
                    )
                f = max(0, min(t * 3, 2.999))
                i = int(f)
                a, b = [ImageColor.getrgb(c) for c in colours[i : i + 2]]
                d.point(
                    (x, y), tuple(round(v + (w - v) * (f - i)) for v, w in zip(a, b))
                )
        if index == 2:
            for y in [2, 28]:
                d.line([(0, y), (31, y)], "#e5b961", 2)
                d.line([(0, y + 1), (31, y + 1)], "#472113")
                for x in [3, 14, 26]:
                    d.rectangle((x, y + 1, x + 1, y + 2), "#f8df98")
        store(index, img, 12)

    for index, front in [(7, True), (8, False)]:
        img = sheet.crop((128, 0, 160, 32))
        d = ImageDraw.Draw(img)
        for i in range(-32, 33, 5):
            d.line([(i, 0), (i + 32, 32)], "#122338", 2)
            d.line([(i, 0), (i + 32, 32)], "#356578", 1)
        if front:
            for y in [7, 15, 23]:
                d.rectangle((11, y, 20, y + 2), "#311918")
                d.line([(13, y), (18, y)], "#f1be67")
        else:
            d.polygon(
                [(8, 7), (16, 11), (24, 7), (20, 15), (16, 24), (12, 15)], "#e7a54a"
            )
            d.polygon([(11, 11), (16, 14), (21, 11), (16, 18)], "#9c3118")
        ends = [(28, 0), (4, 32)] if front else [(4, 0), (28, 32)]
        for width, c in [(7, "#210f0e"), (5, "#c27b3d"), (3, "#63311c")]:
            d.line(ends, c, width)
        d.rectangle((13, 13, 18, 18), "#251111", "#f7c45c")
        d.rectangle((15, 15, 16, 16), "#e57737")
        store(index, img, 8)

    img, d = tile("#301711")
    for y in range(3, 29):
        d.line([(0, y), (31, y)], rng.choice(["#593022", "#69321c", "#763f24"]))
    d.rectangle((10, 5, 21, 26), "#432219", "#eca44c", 3)
    d.line([(14, 15), (21, 15)], "#ffe289", 3)
    for x in [3, 7, 24, 28]:
        d.rectangle((x, 14, x + 1, 17), "#ffc760")
    store(9, img, 7)

    # Dark wool and the embossed gold border around the split coat.
    img, d = tile("#192334")
    for x in range(32):
        v = round(11 * sin(x * 0.68) + 8 * cos(0.84 * x))
        d.line([(x, 0), (x, 31)], (35 + v, 41 + v, 53 + v))
    store(10, img, 7)
    img = sheet.crop((128, 0, 160, 32))
    d = ImageDraw.Draw(img)
    for y, c in [
        (25, "#151820"),
        (26, "#eeb451"),
        (27, "#965724"),
        (28, "#57301a"),
        (29, "#181826"),
    ]:
        d.line([(0, y), (31, y)], c)
    d.polygon([(10, 25), (16, 19), (22, 25), (16, 29)], "#d59637")
    d.polygon([(13, 25), (16, 22), (19, 25), (16, 27)], "#5b241a")
    d.rectangle((15, 0, 16, 24), "#162238")
    store(11, img, 6)


if __name__ == "__main__":
    portrait()
    cloth_and_metal()
    sheet.save("public/art/meshes/warder.png")
