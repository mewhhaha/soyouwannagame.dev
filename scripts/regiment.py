"""Draw the eight marching exposures from sixteen angles and pack the GIFs for WebGL."""

from math import cos, sin, tau
from pathlib import Path

from PIL import Image, ImageDraw

SOURCE = Path("art-source/regiment")
DEST = Path("src/engine/art/meshes")
INK = "#201e24"
BOOT = "#4a3428"
STEEL = "#707b82"
LIGHT = "#c0c8c0"
SUN = "#fff2cc"
GOLD = "#d9ab57"
DARK = "#373d49"
HOUSES = {
    "rose": ("#541d25", "#82212b", "#bb3030", "#ea6043"),
    "iris": ("#172844", "#203e71", "#275ea5", "#6a9bc9"),
    "lion": ("#632f1c", "#96511e", "#d49023", "#f6c854"),
}


def soldier(colors, angle, step, bearer=False):
    """Project a 32-pixel figure with the hip halfway between the sole and helmet."""
    deep, shade, cloth, shine = colors
    pic = Image.new("RGBA", (48, 48))
    d = ImageDraw.Draw(pic)
    c, s = cos(angle), sin(angle)
    sway = cos(step)
    bob = round(sin(step) ** 2)

    def at(fwd, side, up):
        return 24 + round(fwd * c - side * s), 42 + round(
            0.32 * (fwd * s + side * c) - up
        )

    def line(points, color, width=1):
        d.line(points, fill=color, width=width)

    def leg(side):
        # The planted foot moves back at a constant rate. The returning knee
        # comes forward first, with the heel lifted behind it.
        phase = (step / tau + (0.5 if side < 0 else 0)) % 1
        lift = max(0, -side * sin(step))
        reach = 6 * side * sway if phase > 0.5 else 6 - 24 * phase
        hip = at(0, side * 1.6, 16 + bob)
        knee = at(1 + reach * 0.46 + 2.7 * lift, side * 1.8, 8.5 + 1.6 * lift)
        ankle = at(reach - 1.6 * lift, side * 1.9, 1.5 + 3 * lift)
        toe = at(reach + 2 - 1.6 * lift, side * 1.9, 0.5 + 2 * lift)
        line([hip, knee], INK, 4)
        line([hip, knee], DARK, 2)
        line([knee, ankle, toe], INK, 3)
        line([knee, ankle, toe], BOOT)
        x, y = knee
        line([(x - 1, y), (x, y - 1), (x + 1, y)], STEEL)
        line(
            [(x - 1, y + 2), (ankle[0] - 1, ankle[1] - 1)],
            "#846244" if side * c >= 0 else BOOT,
        )

    def arm(side):
        shoulder = at(0, side * 4, 25 + bob)
        elbow = at(-1 - sway * side, side * 4.5, 20 + bob)
        hand = at(3 - sway * side, side * 5, 19 + bob)
        line([shoulder, elbow, hand], INK, 4)
        line([shoulder, elbow, hand], DARK, 2)
        line([elbow, hand], STEEL)
        x, y = shoulder
        d.ellipse((x - 2, y - 2, x + 2, y + 2), STEEL, DARK)
        line([(x - 2, y), (x - 1, y - 1), (x + 1, y - 1)], LIGHT)
        x, y = hand
        if side > 0:
            if bearer:
                x = 24 - round(5 * s)
                line([elbow, (x, y)], BOOT, 2)
            else:
                end = at(11 - sway, 5, 39 + bob + round(3 * s))
                butt = at(-3 - sway, 5, 3 + bob)
                line([butt, end], "#372a23", 2)
                line([butt, end], "#956a3c")
                ex, ey = end
                tip = (ex + round(c * 2), max(0, ey - 4))
                d.polygon(
                    [(ex - 1, ey - 1), tip, (ex + 1, ey - 1), (ex, ey + 1)], STEEL
                )
                line([(ex - 1, ey - 1), tip], SUN)
                line([(ex, ey), (ex, ey + 1)], DARK)
            d.rectangle((x - 1, y - 1, x + 1, y + 1), BOOT, INK)
            d.point((x - 1, y - 1), GOLD)
            return

        # A curved heater shield sits diagonally across the left forearm.
        x, y = at(4 + sway, -4.5, 18 + bob)
        w = round(1 + 3.5 * abs(0.78 * c - 0.63 * s))
        d.polygon(
            [
                (x - w, y - 5),
                (x, y - 6),
                (x + w, y - 5),
                (x + w, y + 1),
                (x, y + 7),
                (x - w, y + 1),
            ],
            DARK,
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
            shade,
        )
        if w > 1:
            d.polygon([(x - w, y - 4), (x, y - 5), (x, y + 5), (x - w, y + 1)], cloth)
            line([(x - w, y - 4), (x, y - 5), (x + w, y - 4)], GOLD)
            line([(x, y - 4), (x, y + 3)], SUN)
            line([(x - w, y - 2), (x + w, y - 2)], SUN)

    def cloak():
        tail = -5 + sin(step * 2)
        for side, color in [(1, shade), (-1, cloth)]:
            p = at(tail, 4 * side, 12 + bob)
            q = at(tail - 1, 0, 10 + bob)
            d.polygon([at(-2, side * 3, 26 + bob), at(-2, 0, 26 + bob), q, p], color)
            line([p, q], deep)
            line([at(-2, side * 2, 24 + bob), at(tail, side * 3, 13 + bob)], deep)
            line(
                [at(-2, side, 23 + bob), at(tail, side, 12 + bob)],
                shine if side < 0 else cloth,
            )

    near = 1 if c > 0 else -1
    leg(-near)
    leg(near)
    arm(-near)
    if s >= 0:
        cloak()
    x, y = at(0, 0, 19 + bob)
    d.polygon(
        [
            (x - 4, y - 6),
            (x + 4, y - 6),
            (x + 3, y),
            (x + 4, y + 7),
            (x - 4, y + 7),
            (x - 3, y),
        ],
        shade,
        deep,
    )
    d.polygon([(x - 3, y - 6), (x + 1, y - 5), (x, y + 6), (x - 3, y + 6)], cloth)
    line([(x - 2, y + 1), (x - 3, y + 5)], shine)
    line([(x, y + 3), (x + 1, y + 7)], deep)
    line([(x - 3, y), (x + 3, y)], BOOT, 2)
    d.point((x + round(2 * c), y), GOLD)
    # Plate over a surcoat with a visible linen collar.
    d.polygon(
        [(x - 3, y - 7), (x + 3, y - 7), (x + 3, y - 3), (x, y - 1), (x - 3, y - 3)],
        DARK,
    )
    line([(x - 3, y - 5), (x - 1, y - 3), (x + 2, y - 4)], STEEL, 2)
    line([(x - 2, y - 5), (x - 1, y - 4)], LIGHT)
    if s < 0:
        cloak()
    arm(near)

    # A narrow steel cap catches the light along the left side of its brim.
    x, y = at(1, 0, 29 + bob)
    line([(x - 2, y + 3), (x, y + 4), (x + 2, y + 3)], deep, 2)
    line([(x - 2, y + 3), (x, y + 4)], cloth)
    d.ellipse((x - 2, y - 2, x + 2, y + 3), DARK, INK)
    if s > -0.45:
        nose = x + round(c * 2)
        line([(nose - 1, y + 1), (nose + 1, y + 1)], INK)
        line([(nose - 1, y + 2), (nose + 1, y + 2)], "#b57a50")
        line([(nose, y), (nose, y + 2)], LIGHT)
    d.ellipse((x - 2, y - 3, x + 2, y), STEEL)
    line([(x - 2, y - 1), (x - 1, y - 2), (x, y - 3)], SUN)
    line([(x - 3, y), (x + 3, y)], DARK)
    line([(x - 3, y), (x, y - 1), (x + 1, y - 1)], LIGHT)
    if bearer:
        tip = at(-5, 0, 33 + bob + sin(2 * step))
        line([(x, y - 3), (x - round(2 * c), y - 6), tip], deep, 2)
        line([(x, y - 4), (x - round(2 * c), y - 6), tip], shine)
    return pic


def standard(colors, house, step):
    deep, shade, cloth, shine = colors
    pic = Image.new("RGBA", (48, 48))
    d = ImageDraw.Draw(pic)
    d.line((7, 4, 7, 46), "#4b3023", 2)
    d.line((7, 4, 7, 46), "#b18244")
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
    return pic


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
