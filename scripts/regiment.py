"""Draw the eight marching exposures from sixteen angles and pack the GIFs for WebGL."""

from math import cos, sin, tau
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SOURCE = Path("art-source/regiment")
DEST = Path("src/engine/art/meshes")
INK = "#180f29"
BOOT = "#392138"
STEEL = "#7581a3"
LIGHT = "#c5e1e9"
SUN = "#fff8d4"
GOLD = "#ffb339"
DARK = "#393459"
HOUSES = {
    "rose": ("#691635", "#bc1737", "#fb3338", "#ff8361"),
    "iris": ("#231f68", "#273db2", "#1874ed", "#61daff"),
    "lion": ("#85301d", "#d56412", "#ffa912", "#ffeb56"),
}


def outline(pic):
    mask = pic.getchannel("A")
    border = Image.new("RGBA", pic.size, INK)
    border.putalpha(mask.filter(ImageFilter.MaxFilter(3)))
    border.paste(pic, mask=mask)
    return border


def soldier(colors, angle, step, bearer=False):
    """Project the joints first. Paint limbs on either side of the cloak and breastplate."""
    deep, shade, cloth, shine = colors
    pic = Image.new("RGBA", (48, 48))
    d = ImageDraw.Draw(pic)
    c, s = cos(angle), sin(angle)
    bob = round(abs(sin(step)) * 1.4)
    sway = cos(step)

    def at(fwd, side, up):
        return 24 + round(fwd * c - side * s), 42 + round(
            0.4 * (fwd * s + side * c)
        ) - up

    def line(points, color, width=1):
        d.line(points, fill=color, width=width)

    def oval(x, y, w, h, color):
        d.ellipse((x - w, y - h, x + w, y + h), color)

    def leg(side):
        travel = side * sway
        lift = max(0, -side * sin(step))
        hip = at(0, side * 2, 10 + bob)
        knee = at(1 + 2 * travel + 2 * lift, side * 2.4, 6 + round(2 * lift))
        foot = at(4.5 * travel, side * 2.6, 1 + round(3 * lift))
        toe = at(4.5 * travel + 2, side * 2.6, 1 + round(3 * lift))
        line([hip, knee, foot, toe], INK, 5)
        line([hip, knee], DARK, 3)
        line([knee, foot, toe], BOOT, 3)
        oval(*knee, 2, 1, STEEL)
        line([foot, toe], "#995039")

    def arm(side):
        elbow = at(-1, side * 5, 14 + bob)
        hand = at(3 - side * sway, side * 6, 15 + bob)
        shoulder = at(0, side * 5, 18 + bob)
        line([shoulder, elbow, hand], INK, 5)
        line([shoulder, elbow, hand], shade, 3)
        x, y = shoulder
        oval(x, y, 3, 3, DARK)
        oval(x, y - 1, 3, 2, STEEL)
        line([(x - 2, y - 2), (x, y - 3), (x + 2, y - 2)], LIGHT)
        oval(x - 2, y - 2, 1, 0, SUN)
        x, y = hand
        if side > 0:
            # Keep the gold standard aligned with the separate wind cycle.
            if bearer:
                x = 24 - round(5 * s)
                line([elbow, (x, y)], BOOT, 3)
            else:
                end = at(12 - sway, 6, 34 + bob + round(5 * s))
                butt = at(-3 - sway, 6, 3 + bob)
                line([butt, end], INK, 3)
                line([butt, end], "#cb8250")
                ex, ey = end
                tip = (ex + round(c * 3), ey - 5)
                d.polygon(
                    [(ex - 2, ey - 1), tip, (ex + 2, ey - 1), (ex, ey + 2)], STEEL
                )
                line([(ex - 2, ey - 1), tip, (ex, ey)], SUN)
                line([(ex - 1, ey + 2), (ex + 1, ey + 2)], GOLD)
            oval(x, y, 2, 2, BOOT)
            line([(x - 1, y - 1), (x + 1, y - 1)], "#e58c4c")
        else:
            x, y = at(3 + sway, -6, 13 + bob)
            w = round(1 + 4 * abs(0.84 * c - 0.54 * s))
            d.polygon(
                [
                    (x - w, y - 5),
                    (x, y - 6),
                    (x + w, y - 5),
                    (x + w, y + 2),
                    (x, y + 7),
                    (x - w, y + 2),
                ],
                GOLD,
                INK,
            )
            w -= 1
            d.polygon(
                [
                    (x - w, y - 4),
                    (x, y - 5),
                    (x + w, y - 4),
                    (x + w, y + 1),
                    (x, y + 5),
                    (x - w, y + 1),
                ],
                deep,
            )
            if w > 1:
                d.polygon(
                    [(x - w, y - 4), (x, y - 5), (x, y + 5), (x - w, y + 1)], cloth
                )
                line([(x, y - 4), (x, y + 3)], SUN)
                line([(x - w, y - 2), (x + w, y - 2)], SUN)

    def cloak():
        tail = -6 + 1.3 * sin(step * 2)
        for side, color in [(1, shade), (-1, cloth)]:
            p = at(tail, 6 * side, 8 + bob)
            q = at(tail - 1, 0, 6 + bob)
            d.polygon([at(-2, side * 4, 20 + bob), at(-2, 0, 20 + bob), q, p], color)
            line([p, q], GOLD)
            line([at(-2, side * 2, 18 + bob), at(tail, side * 4, 10 + bob)], deep)

    near = 1 if c > 0 else -1
    leg(-near)
    leg(near)
    arm(-near)
    if s >= 0:
        cloak()
    x, y = 24, 27 - bob
    d.polygon(
        [
            (x - 5, y - 5),
            (x + 5, y - 5),
            (x + 4, y),
            (x + 5, y + 6),
            (x - 5, y + 6),
            (x - 4, y),
        ],
        shade,
    )
    d.rectangle((x - 4, y - 4, x, y + 5), cloth)
    line([(x - 4, y + 6), (x + 4, y + 6)], GOLD)
    line([(x - 4, y + 2), (x + 4, y + 2)], INK, 2)
    d.rectangle((x - 1, y + 1, x, y + 2), GOLD)
    line([(x, y - 4), (x, y)], SUN, 2)
    if s < 0:
        cloak()
    arm(near)

    # Gorget, wrapped scarf, visor, fluted steel cap and trailing horsehair crest.
    x, y = at(1, 0, 24 + bob)
    oval(x, y + 5, 5, 2, deep)
    line([(x - 4, y + 4), (x + 1, y + 5), (x + 4, y + 4)], cloth, 2)
    oval(x, y + 1, 5, 5, INK)
    oval(x, y + 2, 4, 3, DARK)
    oval(x, y - 1, 5, 4, STEEL)
    if s > -0.45:
        eye = x + round(c * 3)
        d.rectangle((eye - 2, y + 2, eye + 2, y + 3), INK)
        line([(eye - 2, y + 2), (eye + 2, y + 2)], "#ffcf7e")
        line([(eye, y + 1), (eye, y + 4)], LIGHT)
    oval(x - 1, y - 2, 4, 3, LIGHT)
    line([(x - 4, y - 2), (x - 2, y - 4), (x, y - 4)], SUN, 2)
    line([(x - 6, y + 1), (x + 6, y + 1)], DARK)
    line([(x - 6, y), (x + 6, y)], STEEL)
    line([(x - 5, y), (x, y)], SUN)
    root = (x, y - 5)
    tip = at(-7, 0, 29 + bob + round(sin(step * 2)))
    plume = [root, (x - round(c * 2), y - 8), (tip[0], y - 7), tip]
    line(plume, deep, 4)
    line(plume, cloth, 3)
    line(plume[1:3], shine)
    line([(x - 1, y - 5), (x + 1, y - 5)], GOLD)
    return outline(pic)


def standard(colors, house, step):
    deep, shade, cloth, shine = colors
    pic = Image.new("RGBA", (48, 48))
    d = ImageDraw.Draw(pic)
    d.line((7, 4, 7, 46), "#80412d", 3)
    d.line((6, 4, 6, 46), GOLD)
    d.polygon([(7, 1), (10, 5), (7, 8), (4, 5)], GOLD)
    d.line((7, 2, 6, 5), SUN)
    for i in range(36):
        wave = step - i * 0.23
        y = 7 + round((0.4 + 2 * i / 36) * sin(wave))
        notch = max(0, i - 26)
        color = [deep, shade, cloth, shine][round(1.5 + 1.48 * cos(wave))]
        for j in range(20):
            if abs(j - 9.5) < notch:
                continue
            u, v = i - 11, j - 9
            emblem = [
                abs(u) <= 1 or abs(v) <= 1,
                abs(abs(u) + abs(v) - 5) <= 1 or abs(u) + abs(v) < 2,
                abs(u) + abs(v) <= 5
                and (u * v == 0 or abs(u - v) < 2 or abs(u + v) < 2),
            ][house]
            tint = (
                SUN
                if emblem and i < 23
                else (
                    GOLD
                    if j in (0, 19) or i == 1 or abs(j - 9.5) < notch + 1
                    else color
                )
            )
            if house == 2 and emblem and i < 23:
                tint = INK if abs(u) + abs(v) > 1 else SUN
            d.point((8 + i, y + j), tint)
    return outline(pic)


def bake():
    SOURCE.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGBA", (48 * 16, 48 * 17 * 3))
    for house, (name, colors) in enumerate(HOUSES.items()):
        frames = []
        for i in range(8):
            step = i * tau / 8
            pic = Image.new("RGBA", (48 * 6, 48 * 6))
            for j in range(32):
                pic.paste(
                    soldier(colors, (j % 16) * tau / 16, step, j >= 16),
                    (48 * (j % 6), 48 * (j // 6)),
                )
            pic.paste(standard(colors, house, step), (96, 240))
            frames.append(pic)
        path = SOURCE / (name + ".gif")
        frames[0].save(
            path,
            save_all=True,
            append_images=frames[1:],
            disposal=2,
            loop=0,
            duration=80,
        )
        with Image.open(path) as gif:
            for i in range(8):
                gif.seek(i)
                for j in range(33):
                    x, y = 48 * (j % 6), 48 * (j // 6)
                    col, row = (j % 16, j // 16 * 8 + i) if j < 32 else (i, 16)
                    sheet.paste(
                        gif.crop((x, y, x + 48, y + 48)).convert("RGBA"),
                        (48 * col, 48 * (house * 17 + row)),
                    )
    sheet.save(DEST / "regiment.png")


if __name__ == "__main__":
    bake()
