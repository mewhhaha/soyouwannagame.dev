"""Generate the Warder's 64px material tiles. The renderer adds the portrait separately."""

from math import cos, exp, sin, tau
from random import Random

from PIL import Image, ImageDraw

rng = Random(53)
sheet = Image.new("RGB", (320, 192))


def tile(index, material, noise):
    img = Image.new("RGB", (64, 64))
    for y in range(64):
        for x in range(64):
            grain = rng.gauss(0, noise)
            rgb = material(x, y)
            img.putpixel((x, y), tuple(round(c + grain) for c in rgb))
    sheet.paste(img, (index % 5 * 64, index // 5 * 64))
    return ImageDraw.Draw(sheet)


def mail(x, y):
    # Offset alternating rows, turning each elliptical link under the next.
    row = y // 4
    i = (x + (row % 2) * 4) % 8
    j = y % 4
    values = [
        [65, 110, 82, 36, 23, 38, 73, 42],
        [146, 66, 27, 21, 28, 128, 104, 35],
        [78, 40, 20, 33, 99, 164, 47, 22],
        [21, 56, 95, 140, 62, 33, 20, 24],
    ]
    n = 23 + 0.67 * values[j][i] * (0.93 + 0.14 * cos(tau * x / 32 + 0.75 * sin(y / 8)))
    return n * 0.94, n, n * 1.07


def steel(x, y):
    # Broad bands of reflected sky, a narrow rim and fine tool marks.
    u = tau * x / 64 + 0.028 * sin(y / 8)
    n = (
        113
        + 44 * cos(2 * u - 0.4)
        + 27 * sin(u)
        + 12 * sin(5 * u + 0.9)
        + 6 * cos(y * 0.36)
    )
    n += 54 * exp(-(((x - 22 + y * 0.12) / 4) ** 2)) + 32 * exp(
        -(((x - 48 - y * 0.09) / 3) ** 2)
    )
    n -= 28 * (y / 64) ** 3
    return n * 0.96 + 4, n + 6, n * 1.02 + 11


def hide(x, y):
    n = 58 + 10 * cos(x * 0.62 + y * 0.035) + 9 * sin(y * 0.27) + 7 * sin(x * 0.21)
    return n * 1.12, n * 0.69, n * 0.46


def padded(x, y):
    n = 35 + 6 * sin(x * 0.72) + 7 * cos(y * 0.38) + 3 * sin(y * 0.91)
    return n * 0.89, n * 0.85, n * 0.84


def rivet(d, x, y):
    d.ellipse((x - 2, y - 2, x + 2, y + 2), fill="#30281e")
    d.ellipse((x - 1, y - 2, x + 1, y), fill="#b4905d")
    d.point((x, y - 2), fill="#fff2cf")


def plate(index, cuirass=False):
    d = tile(index, steel, 8)
    x0, y0 = index % 5 * 64, index // 5 * 64
    for _ in range(18):
        x, y = x0 + rng.randrange(4, 57), y0 + rng.randrange(4, 57)
        d.line((x, y, x + 4, y - 2), rng.choice(["#aaa8a1", "#72716e", "#8a8985"]))
    for y in (y0 + 1, y0 + 59):
        for j, c in enumerate(["#292623", "#adaca2", "#666458", "#2b2420"]):
            d.line((x0, y + j, x0 + 63, y + j), fill=c)
    for x in (8, 24, 40, 56):
        rivet(d, x0 + x, y0 + 8)
    if not cuirass:
        return
    if index == 7:
        for i, c in enumerate(["#61605a", "#d1ccc1", "#aaa89f", "#76746b"]):
            d.line((x0 + 30 + i, y0 + 4, x0 + 30 + i, y0 + 59), fill=c)
    # Shoulder strap and clasp on both sides of the breastplate.
    for i in range(-5, 6):
        x = x0 + (51 if index == 7 else 12) + i
        dest = x0 + (12 if index == 7 else 51) + i
        col = {5: "#211713", 4: "#9d6d42", 3: "#442716"}.get(abs(i), "#563120")
        d.line((x, y0, dest, y0 + 63), fill=col, width=2)
    for i in (12, 48):
        rivet(d, x0 + round(51 - 0.61 * i if index == 7 else 12 + 0.61 * i), y0 + i)
    if index == 7:
        d.polygon(
            [
                (x0 + 22, y0 + 35),
                (x0 + 28, y0 + 25),
                (x0 + 39, y0 + 32),
                (x0 + 33, y0 + 42),
            ],
            outline="#d1ac69",
            width=2,
        )
        d.line((x0 + 28, y0 + 34, x0 + 36, y0 + 37), fill="#ecc480", width=2)


def main():
    # Tile 0 is filled from warder-face.webp when the lesson loads.
    tile(1, mail, 6)
    plate(2)
    tile(3, lambda x, y: tuple(c * 0.57 for c in hide(x, y)), 4)
    tile(5, hide, 6)
    plate(7, True)
    plate(8, True)
    d = tile(6, hide, 5)
    d.rectangle((87, 79, 105, 113), outline="#241a0e", width=7)
    d.rectangle((88, 80, 104, 112), outline="#c4a06a", width=4)
    d.line((94, 96, 105, 96), fill="#efc886", width=4)
    for x in (70, 79, 113, 122):
        rivet(d, x, 96)
    tile(10, padded, 5)
    tile(
        11,
        lambda x, y: (
            81 + 18 * cos(x * 0.62),
            23 + 9 * sin(x * 0.27),
            17 + 3 * sin(y * 0.29),
        ),
        5,
    )
    tile(12, lambda x, y: tuple(c * 0.81 for c in steel(x, y)), 6)
    sheet.save("public/art/meshes/warder.png")


if __name__ == "__main__":
    main()
