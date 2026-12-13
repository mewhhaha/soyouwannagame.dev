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


# Walk or stationary pose, standard bearer, atlas column and row.
STAND = "stand"
GUARD = "guard"
ROWS = 18
# Negative gait takes short, high steps. Positive leans into a longer stride.
POSES = [
    (0, False, 0, 0),
    (0, True, 0, 8),
    (-1, False, 16, 0),
    (1, False, 16, 8),
    (STAND, False, 16, 16),
    (GUARD, False, 0, 17),
    (GUARD, True, 16, 17),
]


def soldier(colors, angle, step, gait, bearer):
    """Project a 32-pixel figure with the hip halfway between the sole and helmet."""
    guard = gait == GUARD
    standing = guard or gait == STAND
    if standing:
        step, gait = 0, 0
    deep, shade, cloth, shine = colors
    pic = Image.new("RGBA", (48, 48))
    d = ImageDraw.Draw(pic)
    c, s = cos(angle), sin(angle)
    sway = 0 if standing else cos(step)
    swing = 0 if standing else (1 + 0.65 * gait) * cos(step - 0.22 * gait)
    bounce = 1.65 if gait < 0 else 1 - 0.25 * gait
    bob = round(bounce * sin(step) ** 2) - max(gait, 0)
    # Transfer weight over the supporting boot. The feet stay planted.
    roll = abs(gait) * 0.85 * sin(step)
    lean = max(0, gait) * (1.7 + 0.4 * cos(2 * step))

    if guard:
        # A lower silhouette, with weight over the forward foot.
        bob = -1 if bearer else -2
        lean = 1 if bearer else 2.4

    def at(fwd, side, up):
        return 24 + round(fwd * c - side * s), 42 + round(
            0.32 * (fwd * s + side * c) - up
        )

    def body(fwd, side, up):
        return at(fwd + lean * (up - 16) / 13, side + roll, up + bob)

    def line(points, color, width=1):
        d.line(points, fill=color, width=width)

    def leg(side):
        # The planted foot moves back at a constant rate. The returning knee
        # comes forward first, with the heel lifted behind it.
        phase = (step / tau + (0.5 if side < 0 else 0)) % 1
        lift = max(0, -side * sin(step))
        # Match the distance clock in regiment_formation.goose. Each full
        # cycle travels four times the reach of a boot from the hip.
        extent = 0 if standing else 6 + gait
        reach = extent * (side * sway if phase > 0.5 else 1 - 4 * phase)
        if guard:
            reach = -side * (2 if bearer else 4)
        width = 3 if guard else 1.9
        hip = body(0, side * 1.6, 16)
        knee = at(
            (3 if guard else 1) + reach * 0.46 + (2.7 - gait) * lift,
            side * (2.5 if guard else 1.8) + roll * 0.5,
            8.5 + (1.6 - 1.35 * gait) * lift,
        )
        heel = reach - (1.6 + 0.5 * gait) * lift
        ankle = at(heel, side * width, 1.5 + (3 - gait) * lift)
        toe = at(heel + 2, side * width, 0.5 + (2 - gait) * lift)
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
        shoulder = body(-0.45 * gait * sway * side, side * 4, 25)
        elbow = body(-1 - swing * side, side * 4.5, 20 - gait)
        hand = body(3 - swing * side, side * 5, 19 - gait)
        if guard and side < 0:
            elbow = body(2, -4.5, 21)
            hand = body(6, -3, 23)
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
                if guard:
                    end = at(19, 5, 26)
                    butt = at(-12, 5, 9)
                    tip = at(22, 5, 28)
                else:
                    tilt = 3 * gait - 0.8 * (swing - sway)
                    end = body(11 - swing + tilt, 5, 39 - gait + round(3 * s))
                    if gait:
                        end = end[0], max(3, end[1])
                    butt = body(-3 - swing - tilt * 0.8, 5, 3 - gait)
                    tip = (end[0] + round(c * 2), max(0, end[1] - 4))
                line([butt, end], "#372a23", 2)
                line([butt, end], "#956a3c")
                ex, ey = end
                d.polygon(
                    [(ex - 1, ey - 1), tip, (ex + 1, ey - 1), (ex, ey + 1)], STEEL
                )
                line([(ex - 1, ey - 1), tip], SUN)
                line([(ex, ey), (ex, ey + 1)], DARK)
            d.rectangle((x - 1, y - 1, x + 1, y + 1), BOOT, INK)
            d.point((x - 1, y - 1), GOLD)
            return

        if not shield_in_front:
            shield()

    def shield():
        if guard:
            x, y = body(7, -2.5, 23)
            w = round(1 + 4 * abs(0.25 * c - 0.97 * s))
        else:
            x, y = body(4 + swing, -4.5, 18 - 1.5 * gait)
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
        tail = -5 - gait + (1 + 0.6 * gait) * sin(step * 2 - 0.45 * gait)
        for side, color in [(1, shade), (-1, cloth)]:
            p = body(tail, 4 * side, 12)
            q = body(tail - 1, 0, 10)
            d.polygon([body(-2, side * 3, 26), body(-2, 0, 26), q, p], color)
            line([p, q], deep)
            line([body(-2, side * 2, 24), body(tail, side * 3, 13)], deep)
            line(
                [body(-2, side, 23), body(tail, side, 12)],
                shine if side < 0 else cloth,
            )

    # Seen head on, a raised shield covers the chest even on the far arm.
    shield_in_front = guard and s > 0.5
    near = 1 if c > 0 else -1
    leg(-near)
    leg(near)
    arm(-near)
    if s >= 0:
        cloak()
    x, y = body(0, 0, 19)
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
    if shield_in_front:
        shield()

    # A narrow steel cap catches the light along the left side of its brim.
    x, y = body(1, 0, 29)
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
        tip = body(-5, 0, 33 + sin(2 * step))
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
    sheet = Image.new("RGBA", (48 * 32, 48 * ROWS * len(HOUSES)))
    banner_y = 48 * 2 * len(POSES)
    for house, (name, colors) in enumerate(HOUSES.items()):
        frames = []
        for i in range(8):
            step = i * tau / 8
            pic = Image.new("RGBA", (48 * 8, banner_y + 48))
            for cycle, (gait, bearer, _, _) in enumerate(POSES):
                for view in range(16):
                    pic.paste(
                        soldier(colors, view * tau / 16, step, gait, bearer),
                        (48 * (view % 8), 48 * (cycle * 2 + view // 8)),
                    )
            pic.paste(standard(colors, house, step), (0, banner_y))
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
                frame = gif.convert("RGBA")
                base = 48 * house * ROWS
                # The standing pose shares a row with the banner animation.
                for cycle, (gait, _, col, row) in enumerate(POSES):
                    if gait in (STAND, GUARD) and i != 0:
                        continue
                    for half in range(2):
                        y = 48 * (cycle * 2 + half)
                        sheet.paste(
                            frame.crop((0, y, 48 * 8, y + 48)),
                            (48 * (col + 8 * half), base + 48 * (row + i)),
                        )
                banner = frame.crop((0, banner_y, 48, banner_y + 48))
                sheet.paste(banner, (48 * i, base + 48 * 16))
    sheet.save(DEST / "regiment.png")


if __name__ == "__main__":
    bake()
