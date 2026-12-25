"""Sculpts the night porter for the painted quay, then exports him for the browser.
python3 -B scripts/lamplighter.py          (needs bpy, numpy, scipy and scikit-image)

Every garment is a distance field in centimetres: x forwards, y to his left, z up.
Folds are pushed into the field, so the cloth has real creases rather than flat panels.
Colour, creases and worn edges are painted on the vertices, which on screen are about a pixel apart.
"""

import re
from pathlib import Path
from struct import pack
from zlib import compress, crc32

import bpy
import numpy as np
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes

BONES = (
    "hips spine chest head thigh.L shin.L foot.L toe.L thigh.R shin.R foot.R toe.R "
    "arm.L forearm.L hand.L arm.R forearm.R hand.R "
    "skirt.front.L skirt.front.R skirt.back.L skirt.back.R scarf scarf.end satchel"
).split()
B = {name: i for i, name in enumerate(BONES)}
parts = []


# --- Fields ---------------------------------------------------------------
def ramp(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def join(a, b, k):
    """Union with a fillet of about k centimetres."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def carve(a, b, k):
    return -join(-a, b, k)


def ball(p, c, r):
    q = [(p[i] - c[i]) / r[i] for i in range(3)]
    l = np.sqrt(sum(v * v for v in q)) + 1e-9
    g = np.sqrt(sum((v / r[i]) ** 2 for i, v in enumerate(q))) + 1e-9
    return l * (l - 1) / g


def limb(p, a, b, ra, rb):
    """Tapered capsule. Returns the distance and how far along it each point lies."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    t = np.clip(sum((p[i] - a[i]) * d[i] for i in range(3)) / d.dot(d), 0, 1)
    return np.sqrt(sum((p[i] - a[i] - d[i] * t) ** 2 for i in range(3))) - (ra + (rb - ra) * t), t


def slab(p, c, half, r=1.0, turn=0.0, tip=0.0):
    x, y, z = p[0] - c[0], p[1] - c[1], p[2] - c[2]
    x, y = x * np.cos(turn) + y * np.sin(turn), y * np.cos(turn) - x * np.sin(turn)
    x, z = x * np.cos(tip) + z * np.sin(tip), z * np.cos(tip) - x * np.sin(tip)
    q = [abs(v) - h + r for v, h in zip((x, y, z), half)]
    return np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q)) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


def tailored(p, rows, power=2.3):
    """Smooth cross-sections: z, fore/aft centre, half-depth, half-width."""
    x, y, z = p
    rows = np.array(sorted(rows), float)
    cx, a, b = [np.interp(z, rows[:, 0], rows[:, i]) for i in (1, 2, 3)]
    u, v = abs(x - cx) / a, abs(y) / b
    d = ((u**power + v**power + 1e-9) ** (1 / power) - 1) * np.minimum(a, b)
    return np.maximum(d, np.maximum(rows[0, 0] - z, z - rows[-1, 0])), np.arctan2(y / b, (x - cx) / a)


# --- Garments --------------------------------------------------------------
BODY = [
    (50, -1, 20, 25), (70, -0.5, 18.6, 23.6), (90, 0, 17.5, 21.5), (106, 0, 15, 18.5),
    (120, 0.3, 15.8, 20.5), (133, -0.5, 15.5, 22), (141, -1.5, 13.8, 21), (147, -2.5, 11, 15), (152, -3, 9.5, 11),
]
SHOULDER, ELBOW, WRIST = (-1.5, 18, 142), (-2, 28, 115), (2, 36, 91)


def coat_body(p):
    x, y, z = p
    d, a = tailored(p, BODY)
    # The skirts hang in long folds. Above them the cloth pulls towards the one closed button.
    hang = ramp(112, 56, z)
    d = d - hang * (1.9 * np.sin(5 * a + 1.1 + 0.03 * z) + 1.3 * np.sin(9 * a + 0.9 * np.sin(0.09 * z)))
    pull = np.exp(-(((z - 109) / 13) ** 2)) * ramp(-4, 12, x)
    d = d - pull * 1.0 * np.sin(0.62 * (z - 109) * (1 + 0.02 * abs(y)) + 0.16 * abs(y) * np.sign(z - 109))
    slump = np.exp(-(((z - 121) / 9) ** 2)) * ramp(6, -8, x)
    return d - slump * 0.9 * np.sin(0.6 * z + 0.22 * y + 1.9 * np.sin(0.17 * y)), a


def sleeve(p, side):
    q = (p[0], p[1] * side, p[2])
    up, _ = limb(q, SHOULDER, ELBOW, 8.0, 7.0)
    low, _ = limb(q, ELBOW, WRIST, 7.0, 6.2)
    d = join(up, low, 3)
    z = q[2]
    around = np.arctan2(q[0], q[1] - np.interp(z, [91, 115, 142], [36, 28, 18]))
    bend = np.exp(-(((z - 115) / 9) ** 2)) + 0.75 * np.exp(-(((z - 96) / 6) ** 2)) + 0.35 * ramp(142, 126, z)
    # Creases run slantwise, fade in and out around the arm and never repeat evenly.
    wave = np.sin(0.62 * z + 2.6 * np.sin(around + 0.6 * side) + 1.1 * np.sin(0.23 * z + side) + side)
    fine = np.sin(1.05 * z - 2.2 * np.sin(around - 1.1) + 2 * side)
    d = d - bend * (0.85 * wave * (0.6 + 0.4 * np.sin(around * 2 + 0.2 * z)) + 0.35 * fine * np.cos(around + 0.15 * z))
    return np.maximum(d, (90 - z) + 0.28 * (q[1] - 36))


def gap(z):
    """Half-width of the opening: a V above the button, an inverted V below."""
    return np.interp(z, [50, 78, 104, 107.5, 111, 128, 147], [12.5, 7, 1.3, 0, 1, 6.5, 9.5])


def coat(p):
    x, y, z = p
    d, _ = coat_body(p)
    d = np.maximum(d, -(d + 1.7))
    d = np.maximum(d, -np.maximum(abs(y + 1) - gap(z), -x))
    d = np.maximum(d, -np.maximum(abs(y - 1) - 0.06 * np.maximum(78 - z, 0), np.maximum(x, z - 78)))
    for side in (1, -1):
        s = sleeve(p, side)
        hollow = np.maximum(s + 1.5, z - 97)
        d = join(d, s, 2.6)
        d = np.maximum(d, -hollow)
    return d


def on_coat(region, thick=1.2, lift=0.4):
    """Cloth sewn on top of the coat, limited to a region."""
    def field(p):
        d, a = coat_body(p)
        return np.maximum(abs(d - lift) - thick, region(p, a))
    return field


def lapel(p, a):
    x, y, z = p
    w = gap(z)
    wide = np.interp(z, [110, 131, 137, 138.5, 148], [0.5, 9, 9.5, 6.8, 6])
    return np.maximum.reduce([abs(y + 1) - w - wide, w - 0.7 - abs(y + 1), 110 - z, z - 148, -x])


def pocket(p, a):
    y, z = p[1], p[2]
    return np.maximum.reduce([abs(abs(a) - 0.98) * 18 - 7.5, abs(z - 86 - 1.5 * np.cos(a * 3)) - 3.3])


def half_belt(p, a):
    return np.maximum(abs(p[2] - 107) - 2.4, 2.1 - abs(a))


def strap(p, a):
    y, z = p[1], p[2]
    return np.maximum(abs((y - 11) * 55 - (z - 150) * 31) / 63 - 1.6, 92 - z)


def collar(p):
    x, y, z = p
    q = (x + 3 - 0.10 * (z - 146), y, z - 0.22 * x)
    d, a = tailored(q, [(145, 0, 10.5, 13), (150, 0, 10, 11.5), (156.5, 0, 12.5, 14)])
    d = np.maximum(d, -(d + 1.6))
    return np.maximum(d, x - 4 + 0.35 * (z - 148))


def cuff(p, side):
    d = sleeve(p, side)
    return np.maximum(abs(d - 0.5) - 0.9, abs(p[2] - 94.5 + 0.28 * (p[1] * side - 36)) - 3.4)


def waistcoat(p):
    d, _ = tailored(p, [(84, 1, 13, 15), (106, 1, 12.6, 15), (126, 1.5, 13, 17), (140, 0.5, 11, 15), (150, -1, 8, 8)])
    v = np.maximum(abs(p[1]) - np.interp(p[2], [118, 150], [0, 9]), -p[0])
    return np.maximum(d - 0.4 * np.sin(p[2] * 0.7 + 0.2 * p[1]) * ramp(126, 100, p[2]), -np.maximum(v, 118 - p[2]))


def shirt(p):
    d, _ = tailored(p, [(110, 1, 12, 14), (126, 1.5, 12.2, 15), (142, 0.5, 9.5, 12), (152, -0.5, 7.5, 7.5), (156, 0.6, 7.6, 7.4)])
    return d - 0.35 * np.sin(p[2] * 0.8 + 0.5 * abs(p[1]))


def trouser(p, side):
    x, y, z = p
    q = (x, y * side, z)
    top, _ = limb(q, (0, 9.5, 94), (0.5, 10, 50), 10.5, 8.3)
    low, _ = limb(q, (0.5, 10, 50), (-1, 10, 14), 8.3, 8.0)
    d = join(top, low, 3)
    around = np.arctan2(q[1] - 10, q[0])
    knee = np.exp(-(((z - 51) / 8) ** 2))
    stack = ramp(38, 14, z)
    d = d - (0.7 * knee + 1.0 * stack) * np.sin(0.68 * z + 2.3 * np.sin(around + side) + 0.8 * np.sin(2 * around + 0.12 * z))
    d = d - 0.55 * np.exp(-((np.sin((around) / 2)) ** 2) * 60) * ramp(20, 60, z)
    return np.maximum(d, 9.5 + 0.18 * x - z)


def seat(p):
    return ball(p, (-1, 0, 94), (13, 17, 12))


def boot(p, side):
    x, y, z = p[0], p[1] * side - 10, p[2]
    q = (x, y, z)
    d = ball(q, (12, 0.6, 5.2), (9.6, 5.6, 5.4))
    d = join(d, ball(q, (4, 0, 7), (10, 4.9, 6.6)), 4)
    d = join(d, limb(q, (-1.5, 0, 8), (-1, 0, 24), 5.8, 6.2)[0], 4)
    d = join(d, ball(q, (-3.5, 0, 5), (5, 4.6, 5.5)), 3)
    d = d - 0.3 * np.sin(1.5 * x + 0.8 * z) * np.exp(-(((x - 8) / 4) ** 2)) * ramp(4, 8, z)
    return np.maximum(d, 2.2 - z)


def sole(p, side):
    x, y, z = p[0], p[1] * side - 10, p[2]
    half = np.interp(x, [-8, -4, 3, 12, 19, 22], [3.2, 5.1, 4.6, 6.2, 5, 1.5])
    d = np.maximum.reduce([abs(y - 0.3) - half, abs(x - 7) - 14.6, z - 3, 0.2 - z])
    return np.maximum(d, -np.maximum(abs(x - 2.5) - 2.2, z - 1.4))


def hand(p, side):
    q = (p[0], p[1] * side, p[2])
    d = ball(q, (3, 37.5, 85.5), (4.3, 2.5, 5.6))
    d = join(d, limb(q, (2, 36, 93), (2.6, 37, 87), 3, 2.7)[0], 2)
    for i in range(4):
        x = -0.2 + 2.1 * i
        reach = [6.4, 7.8, 8.2, 7][i]
        kn = (x + 0.4, 38.6, 81.5)
        mid = (x + 0.9, 38.6 - 0.2 * i, 81.5 - reach * 0.55)
        end = (x + 1.2, 36.4 - 0.2 * i, 81.5 - reach)
        d = join(d, limb(q, kn, mid, 1.25, 1.1)[0], 0.5)
        d = join(d, limb(q, mid, end, 1.1, 0.9)[0], 0.5)
    d = join(d, limb(q, (5.5, 36.6, 87.5), (8.8, 35, 82.5), 1.6, 1.25)[0], 1.2)
    return join(d, limb(q, (8.8, 35, 82.5), (8.8, 34.4, 79), 1.25, 1.0)[0], 0.5)


def head(p):
    x, y, z = p
    q = (x, abs(y), z)
    d = ball(p, (1, 0, 170), (9.8, 7.7, 9.6))
    d = join(d, ball(p, (4.2, 0, 161.5), (6.6, 5.9, 7.6)), 3)
    d = join(d, ball(p, (8, 0, 155.8), (3, 3.3, 2.5)), 2.4)
    d = join(d, limb(q, (1, 5.7, 162), (7, 3, 155.8), 1.7, 1.5)[0], 2)
    d = join(d, ball(q, (7.4, 4.6, 164.8), (2.4, 2.4, 1.8)), 1.8)
    d = join(d, limb(q, (9.6, 0.5, 170.2), (8.3, 5, 170.4), 1.3, 1.2)[0], 1.2)
    d = carve(d, ball(q, (11.0, 3.3, 167.7), (2.4, 2.3, 1.5)), 1)
    d = join(d, limb(p, (9.6, 0, 169.6), (13.2, 0, 164.6), 1.0, 1.65)[0], 0.9)
    d = join(d, ball(q, (11.4, 1.5, 163.9), (1.5, 1.1, 1.1)), 0.6)
    d = join(d, ball(q, (0.6, 7.9, 166), (2.2, 1.2, 3.4)), 0.6)
    d = join(d, limb(p, (9.7, -1.7, 159.2), (9.7, 1.7, 159.2), 1.0, 1.0)[0], 0.5)
    return join(d, limb(p, (-2, 0, 146), (0.6, 0, 160), 6.0, 5.6)[0], 2.5)


def moustache(p):
    q = (p[0], abs(p[1]), p[2])
    d = limb(q, (11.6, 0.4, 161.9), (10.4, 3.4, 160.8), 1.45, 1.2)[0]
    d = join(d, limb(q, (10.4, 3.4, 160.8), (8.7, 5, 158), 1.2, 0.6)[0], 0.5)
    return d - 0.2 * np.sin(q[1] * 4 + p[2])


def hair(p):
    x, y, z = p
    q = (x, abs(y), z)
    d = ball(p, (-1.6, 0, 168.2), (9.4, 8.3, 9.8))
    d = np.maximum(d, x + 0.4 + 0.45 * (166 - z))
    d = join(d, limb(p, (-8, 2, 163), (-7.8, 2.5, 155), 3.4, 1.8)[0], 3)
    d = join(d, limb(p, (-8, -3, 163), (-7, -4, 156), 3.2, 1.4)[0], 2)
    d = join(d, limb(q, (2.4, 7.0, 170), (2.8, 6.5, 163), 1.0, 0.7)[0], 1)
    return d - 0.35 * np.sin(1.6 * y + 0.35 * z) - 0.25 * np.sin(3.1 * y - 0.5 * z + x)


def cap(p):
    x, y, z = p
    # Tipped back and to one side. The crown sags over the band.
    x, z = x + 0.10 * (z - 175), z - 0.10 * x + 0.10 * y
    d = ball((x, y, z), (-1.2, -0.8, 178.6), (12.8, 11.3, 4.9))
    d = d - 0.55 * np.sin(0.55 * x + 0.35 * y + 0.6 * np.sin(0.4 * y)) * ramp(176, 181, z)
    band = np.maximum(ball((x, y, z), (0.6, 0, 174), (10.9, 9.2, 30)), abs(z - 174.6) - 2.2)
    return join(d, band, 1.2)


def peak(p):
    x, y, z = p
    z = z + 0.10 * y
    top = 176.2 - 0.30 * (x - 9) - 0.032 * y * y
    d = ((x - 6) / 10) ** 2 + (y / 9.8) ** 2
    return np.maximum.reduce([(np.sqrt(d) - 1) * 9.8, abs(z - top) - 0.75, 7.0 - x])


def scarf(p):
    x, y, z = p
    around = np.arctan2(y, x)
    d = 1e9
    for level, rx, ry, r, lean in ((149.5, 10.5, 11, 3.4, 0.30), (153.6, 9.4, 9.6, 3.0, 0.12)):
        k = np.hypot((x + 0.5) / rx, y / ry)
        flat = (k - 1) * (rx + ry) / 2
        d = join(d, np.hypot(flat, (z - level + lean * x) * 0.85) - r, 0.6)
    d = join(d, ball(p, (10.5, 3.5, 146.5), (3.4, 4, 4)), 2)
    return d - 0.5 * np.sin(5 * around + 1.3 * z) - 0.25 * np.sin(11 * around - 0.9 * z)


def scarf_tail(p):
    x, y, z = p
    mid = np.interp(z, [96, 120, 146], [18.6, 18.4, 13.2])
    side = np.interp(z, [96, 120, 146], [7, 6, 4])
    wide = np.interp(z, [96, 120, 146], [5.6, 5, 3.4])
    wave = 0.8 * np.sin(1.25 * (y - side) + 0.05 * z)
    d = np.maximum.reduce([abs(x - mid - wave) - 1.1, abs(y - side) - wide, z - 147, 96 + 1.3 * abs(np.sin(1.6 * y)) - z])
    return d


def satchel(p):
    d = slab(p, (-13, -21.5, 84), (10.5, 4.6, 9.5), 2.2, 0.55)
    return d - 0.35 * np.sin(0.5 * p[2]) * np.sin(0.4 * p[0])


def flap(p):
    return np.maximum(abs(satchel(p) - 0.5) - 0.7, 83 + 0.02 * (p[0] + 13) ** 2 - p[2])


# --- Skinning --------------------------------------------------------------
def rigid(name):
    return lambda p: {name: np.ones_like(p[0])}


def torso(p):
    x, y, z = p
    chest = ramp(112, 130, z)
    spine = ramp(94, 110, z) * (1 - chest)
    low = 1 - chest - spine
    swing = ramp(97, 62, z) * 0.96
    left = ramp(-7, 7, y)
    front = ramp(-6, 7, x)
    return {
        "chest": chest, "spine": spine, "hips": low * (1 - swing),
        "skirt.front.L": low * swing * left * front, "skirt.front.R": low * swing * (1 - left) * front,
        "skirt.back.L": low * swing * left * (1 - front), "skirt.back.R": low * swing * (1 - left) * (1 - front),
    }


def coat_skin(p):
    w = torso(p)
    body, _ = coat_body(p)
    for side, tag in ((1, "L"), (-1, "R")):
        arm = ramp(-1.5, 6, body - sleeve(p, side)) * (p[1] * side > 0)
        for k in w:
            w[k] = w[k] * (1 - arm)
        w["forearm." + tag] = arm * ramp(121, 109, p[2])
        w["arm." + tag] = arm * ramp(109, 121, p[2])
    return w


def leg_skin(tag):
    def skin(p):
        shin = ramp(57, 43, p[2])
        hip = ramp(84, 100, p[2])
        return {"shin." + tag: shin, "thigh." + tag: (1 - shin) * (1 - hip), "hips": hip}
    return skin


def boot_skin(tag):
    def skin(p):
        shin = ramp(9, 17, p[2])
        toe = ramp(9.5, 14, p[0]) * (1 - shin)
        return {"shin." + tag: shin, "toe." + tag: toe, "foot." + tag: 1 - shin - toe}
    return skin


def cloth_end(p):
    low = ramp(134, 108, p[2])
    top = ramp(140, 147, p[2])
    return {"scarf.end": low, "scarf": (1 - low) * (1 - top), "chest": top}


# --- Sculpt, thin out and paint --------------------------------------------
def make(name, field, low, high, step, tris, hue, skin, gloss=0.12, paint=None):
    axes = [np.arange(a, b + step, step) for a, b in zip(low, high)]
    volume = field(np.meshgrid(*axes, indexing="ij"))
    v, f, _, _ = marching_cubes(volume.astype(np.float32), 0, spacing=(step,) * 3, gradient_direction="ascent")
    v = v + np.array(low)
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new(name, me)
    group.objects.link(ob)
    if len(f) > tris:
        mod = ob.modifiers.new("Thin out", "DECIMATE")
        mod.ratio = tris / len(f)
        done = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        ob.modifiers.clear()
        ob.data = done
        bpy.data.meshes.remove(me)
        me = done
        me.name = name
    me.calc_loop_triangles()
    v = np.array([p.co for p in me.vertices])
    f = np.array([t.vertices for t in me.loop_triangles])
    p = tuple(v.T)
    e = 0.45
    n = np.stack([field([c + e * (i == k) for k, c in enumerate(p)]) - field([c - e * (i == k) for k, c in enumerate(p)]) for i in range(3)], 1)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    # Marching cubes may wind either way. The browser culls back faces.
    cross = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if (cross * n[f[:, 0]]).sum() < 0:
        f = f[:, ::-1]
    parts.append(dict(name=name, field=field, ob=ob, v=v, n=n, f=f, hue=hue, skin=skin, gloss=gloss, paint=paint))


def srgb(h):
    return np.array(list(bytes.fromhex(h))) / 255.0


def tint(c, h, amount):
    return c + (srgb(h) - c) * np.clip(amount, 0, 1)[:, None]


def paint_coat(c, p, n):
    x, y, z = p
    c = tint(c, "4a3a30", 0.75 * ramp(74, 50, z))  # Rain soaked up from the hem
    c = tint(c, "b98a4c", 0.5 * ramp(134, 150, z) * ramp(0.1, 0.8, n[:, 2]))
    c = tint(c, "5d5a3c", 0.45 * ramp(0.2, 1, np.sin(0.21 * z + 0.3 * y) * np.sin(0.17 * x + 2)))
    d, _ = coat_body(p)
    lining = (d < -0.9) & (abs(y) < 24) & (z < 140)
    return tint(c, "3a2030", 0.9 * lining)


def paint_face(c, p, n):
    x, y, z = p
    front = ramp(3, 8, x)
    c = tint(c, "56323a", 0.8 * front * np.exp(-(((z - 167.8) / 1.2) ** 2) - ((abs(y) - 3.3) / 1.7) ** 2))
    c = tint(c, "c4513a", 0.65 * front * np.exp(-(((z - 164.2) / 2) ** 2)) * ramp(6, 0.5, abs(y)))
    c = tint(c, "bd5a42", 0.5 * np.exp(-(((z - 164) / 2.4) ** 2) - ((abs(y) - 5) / 2) ** 2))
    c = tint(c, "8f6e62", 0.42 * ramp(162, 158.5, z) * ramp(-1, 4, x))
    c = tint(c, "8c3f38", 0.8 * (x > 9.2) * np.exp(-(((z - 159) / 0.9) ** 2)))
    return tint(c, "f0b98a", 0.5 * front * np.exp(-(((z - 171) / 1.6) ** 2)))


def paint_boot(c, p, n):
    return tint(c, "8f7350", 0.55 * ramp(6, 2.5, p[2]))


def paint_trouser(c, p, n):
    return tint(c, "2a2329", 0.7 * ramp(34, 12, p[2]))


def paint_tail(c, p, n):
    return tint(c, "d99a45", 0.9 * ((abs(p[2] - 105) < 1.6) | (abs(p[2] - 111) < 1.1)))


for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob)
group = bpy.data.collections.new("Quay • Night porter")
bpy.context.scene.collection.children.link(group)

WOOL, EDGE = "85603c", "9c7348"
make("Greatcoat", coat, (-30, -50, 48), (30, 50, 156), 0.8, 7600, WOOL, coat_skin, 0.10, paint_coat)
make("Lapels", on_coat(lapel), (0, -24, 108), (22, 24, 150), 0.6, 620, EDGE, torso, 0.14)
make("Pocket flaps", on_coat(pocket), (-16, -30, 80), (26, 30, 93), 0.7, 420, "856237", torso)
make("Half belt", on_coat(half_belt), (-24, -24, 102), (2, 24, 112), 0.7, 260, EDGE, torso)
make("Strap", on_coat(strap, 0.75, 1.5), (-26, -30, 90), (26, 26, 154), 0.6, 620, "4a271d", torso, 0.35)
make("Collar", collar, (-22, -20, 140), (10, 20, 164), 0.6, 700, EDGE, rigid("chest"), 0.12)
for side, tag in ((1, "L"), (-1, "R")):
    span = sorted((side * 24, side * 48))
    make("Cuff." + tag, lambda p, side=side: cuff(p, side), (-10, span[0], 86), (14, span[1], 103), 0.6, 420, EDGE, rigid("forearm." + tag))
    make("Hand." + tag, lambda p, side=side: hand(p, side), (-6, span[0], 70), (14, span[1], 97), 0.45, 760, "b9714e", rigid("hand." + tag), 0.25)
    span = sorted((side * -4, side * 24))
    make("Trouser." + tag, lambda p, side=side: trouser(p, side), (-14, span[0], 6), (15, span[1], 106), 0.8, 1500, "4d4a57", leg_skin(tag), 0.10, paint_trouser)
    make("Boot." + tag, lambda p, side=side: boot(p, side), (-12, span[0], 0), (26, span[1], 32), 0.6, 700, "4b2c22", boot_skin(tag), 0.6, paint_boot)
    make("Sole." + tag, lambda p, side=side: sole(p, side), (-12, span[0], -1), (26, span[1], 5), 0.6, 220, "1d181c", boot_skin(tag), 0.4)
make("Seat", seat, (-16, -20, 78), (16, 20, 108), 1.2, 260, "45424f", rigid("hips"))
make("Waistcoat", waistcoat, (-16, -20, 82), (18, 20, 152), 0.9, 700, "5c2b35", torso, 0.2)
make("Shirt", shirt, (-14, -18, 108), (18, 18, 158), 0.8, 520, "d8c9a6", rigid("chest"))
make("Head", head, (-12, -12, 146), (18, 12, 182), 0.45, 2300, "eeae84", rigid("head"), 0.32, paint_face)
make("Moustache", moustache, (6, -8, 154), (15, 8, 166), 0.35, 420, "4a342b", rigid("head"))
make("Hair", hair, (-16, -13, 150), (8, 13, 181), 0.5, 720, "594032", rigid("head"), 0.22)
make("Cap", cap, (-18, -16, 169), (16, 16, 188), 0.55, 900, "3b4741", rigid("head"), 0.14)
make("Peak", peak, (4, -13, 164), (21, 13, 179), 0.4, 420, "2a2a2c", rigid("head"), 0.7)
make("Cap badge", lambda p: ball(p, (11.6, 0, 176.6), (0.9, 1.7, 1.5)), (9, -3, 174), (14, 3, 179), 0.4, 60, "f0b95c", rigid("head"), 0.9)
make("Scarf", scarf, (-18, -18, 138), (18, 18, 162), 0.6, 1500, "b63d28", rigid("chest"))
make("Scarf end", scarf_tail, (9, -2, 93), (24, 16, 149), 0.55, 760, "b63d28", cloth_end, 0.12, paint_tail)
make("Satchel", satchel, (-28, -36, 70), (2, -8, 98), 0.7, 420, "74402a", rigid("satchel"), 0.4)
make("Satchel flap", flap, (-28, -38, 80), (2, -6, 98), 0.6, 420, "8d5231", rigid("satchel"), 0.45)
for z, y in ((107.5, 1.5), (107.5, -5), (118, -11)):
    x = 16.2 if z < 110 else 15.6
    make("Button", lambda p, x=x, y=y, z=z: ball(p, (x, y, z), (1.4, 1.4, 1.4)), (x - 3, y - 3, z - 3), (x + 3, y + 3, z + 3), 0.6, 48, "3a2418", torso, 0.8)

# Bake the light that never reaches the creases into the paint. One coarse field holds the whole figure.
cell = 1.0
low = np.array([-34.0, -52, -4])
grid = np.meshgrid(*[np.arange(a, b, cell) for a, b in zip(low, (36, 53, 192))], indexing="ij")
whole = np.full(grid[0].shape, 1e3)
for part in parts:
    if part["name"] != "Cap badge":
        whole = np.minimum(whole, part["field"](grid))
sample = lambda q: map_coordinates(whole, ((q - low) / cell).T, order=1, mode="nearest")

rows, index, base = [], [], 0
for part in parts:
    v, n, p = part["v"], part["n"], tuple(part["v"].T)
    shut = sum(w * np.clip(1 - sample(v + n * r) / r, 0, 1.4) for r, w in ((2, 0.3), (5, 0.3), (11, 0.25)))
    ao = np.clip(1 - shut, 0.08, 1)
    if part["name"] in ("Head", "Moustache"):
        ao = 0.62 + 0.38 * ao  # Cheat the face out of the shade of the cap, as a portrait painter would
    # Folds: compare the surface with its own neighbourhood, dark in the valley and worn on the ridge.
    f = part["field"]
    bend = sum(f([p[k] + s * (k == i) for k in range(3)]) for i in range(3) for s in (-1.6, 1.6)) / 6 - f(p)
    c = np.tile(srgb(part["hue"]), (len(v), 1))
    if part["paint"]:
        c = part["paint"](c, p, n)
    c = c * (1 + np.clip(bend * 0.62, -0.32, 0.38))[:, None]
    c = np.clip(c, 0.02, 1)
    w = part["skin"](p)
    table = np.zeros((len(v), len(BONES)))
    for k, value in w.items():
        table[:, B[k]] += value
    best = np.argsort(-table, 1)[:, :3]
    top = np.take_along_axis(table, best, 1)
    top /= top.sum(1, keepdims=True)
    ob = part["ob"]
    for k in w:
        g = ob.vertex_groups.new(name=k)
        for i in np.nonzero(table[:, B[k]] > 0.004)[0]:
            g.add([int(i)], float(table[i, B[k]]), "REPLACE")
    mat = bpy.data.materials.get(part["hue"]) or bpy.data.materials.new(part["hue"])
    layer = ob.data.color_attributes.new("Paint", "BYTE_COLOR", "POINT")
    layer.data.foreach_set("color_srgb", np.c_[c, np.ones(len(c))].astype(np.float32).ravel())
    nodes = mat.node_tree
    if not any(node.type == "VERTEX_COLOR" for node in nodes.nodes):
        colour = nodes.nodes.new("ShaderNodeVertexColor")
        colour.layer_name = "Paint"
        shader = next(node for node in nodes.nodes if node.type == "BSDF_PRINCIPLED")
        nodes.links.new(colour.outputs[0], shader.inputs["Base Color"])
    ob.data.materials.append(mat)
    ob.data.shade_smooth()
    ob.data.transform(__import__("mathutils").Matrix.Scale(0.01, 4))
    q = np.round((v * 0.01 + 2) * 65535 / 4).astype(int)
    byte = lambda a: np.round(np.clip(a, 0, 1) * 255).astype(int)
    rows.append(np.stack([
        q >> 8, q & 255, byte(n * 0.5 + 0.5), byte(c), best, byte(top),
        np.stack([byte(ao), byte(np.full(len(v), part["gloss"])), np.zeros(len(v), int)], 1),
    ]))
    index.append(part["f"] + base)
    base += len(v)

# A PNG holds the indexed mesh. The first rows are triangle corners, then seven bands of vertices.
WIDTH = 512
rows = np.concatenate(rows, 1)
index = np.concatenate(index).ravel()
index_rows = -(-len(index) // WIDTH)
band = -(-base // WIDTH)
sheet = np.zeros((index_rows + band * len(rows), WIDTH, 3), np.uint8)
flat = sheet.reshape(-1, 3)
flat[: len(index), 0] = index >> 8
flat[: len(index), 1] = index & 255
for k, row in enumerate(rows):
    at = (index_rows + k * band) * WIDTH
    flat[at : at + base] = row
print("Porter corners", len(index), "vertices", base, "index rows", index_rows, "band", band, "height", len(sheet))


def chunk(tag, body):
    return pack(">I", len(body)) + tag + body + pack(">I", crc32(tag + body))


pixels = compress(b"".join(b"\0" + line.tobytes() for line in sheet), 9)
Path("src/engine/art/meshes/porter.png").write_bytes(
    b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", pack(">IIBBBBB", WIDTH, len(sheet), 8, 2, 0, 0, 0))
    + chunk(b"IDAT", pixels) + chunk(b"IEND", b"")
)
# Keep the sizes in the lesson in step with the mesh.
lesson = Path("src/demos/painted_isometric.goose")
code = lesson.read_text()
for pattern, value in (
    (r"(let CORNERS = )\d+", len(index)),
    (r"(INDEX_ROWS=)\d+", index_rows),
    (r"(BAND=)\d+", band),
    (r"(mesh = gfx::texture2d\(512,)\d+", len(sheet)),
):
    code, found = re.subn(pattern, rf"\g<1>{value}", code)
    assert found == 1, pattern
lesson.write_text(code)

source = Path.cwd() / "art-source" / "quay" / "Porter.blend"
source.parent.mkdir(parents=True, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
