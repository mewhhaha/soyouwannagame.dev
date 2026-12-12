"""Bake the visible surface of the café into RGB (height, normal X, normal Y).

The orthographic painting is the coordinate system. Trace each plane in
painting pixels, back to front. On a vertical face height is the distance
above its baseline divided by the projected size of one vertical metre.
This generates geometry data only and needs no copy of the painting.
"""

from math import ceil, hypot
from pathlib import Path
from struct import pack
from zlib import compress, crc32

WIDTH, HEIGHT = 1585, 992
RISE = HEIGHT * 0.10589
UP, FRONT, SIDE = (128, 128), (128, 0), (255, 128)
rows = [bytearray((0, *UP)) * WIDTH for _ in range(HEIGHT)]


def plane(points, height, normal=UP):
    """Scan-convert the silhouette, at pixel centres, without smoothing depth edges."""
    edges = list(zip(points, points[1:] + points[:1]))
    for j in range(max(0, min(p[1] for p in points)), min(HEIGHT, max(p[1] for p in points))):
        y = j + 0.5
        xs = sorted(
            x0 + (y - y0) * (x1 - x0) / (y1 - y0) for (x0, y0), (x1, y1) in edges if (y0 < y) != (y1 < y)
        )
        for left, right in zip(xs[::2], xs[1::2]):
            a, b = max(0, ceil(left - 0.5)), min(WIDTH, ceil(right - 0.5))
            for i in range(a, b):
                h = height(i + 0.5, y) if callable(height) else height
                rows[j][3 * i : 3 * i + 3] = bytes((max(0, min(255, round(h * 42))), *normal))


def wall(points, left, right, base=0):
    x, y = left
    slope = (right[1] - y) / (right[0] - x)
    plane(points, lambda u, v: base + (y + (u - x) * slope - v) / RISE, FRONT if slope >= 0 else SIDE)


def bar(x, y, u, v, r, h):
    # The rail is above the pavement. Leave the holes below it open.
    length = hypot(u - x, v - y)
    dx, dy = round((v - y) * r / length), round((x - u) * r / length)
    plane([(x + dx, y + dy), (u + dx, v + dy), (u - dx, v - dy), (x - dx, y - dy)], h, FRONT)


def post(x, y, top, r, h):
    wall([(x - r, top), (x, top), (x, y + 3), (x - r, y)], (x - r, y), (x, y + 3), h)
    wall([(x, top), (x + r, top), (x + r, y), (x, y + 3)], (x, y + 3), (x + r, y), h)


def street():
    # Kerb, the two wings of the café and their roofs.
    plane([(0, 414), (660, 212), (1150, 438), (890, 683), (0, 477)], 0.115)
    wall([(0, 80), (207, 144), (207, 505), (0, 438)], (0, 438), (207, 505), 0.12)
    wall([(207, 144), (421, 0), (421, 452), (207, 505)], (207, 505), (421, 452), 0.12)
    wall([(398, 0), (879, 137), (879, 588), (398, 453)], (398, 453), (879, 588), 0.12)
    wall([(877, 132), (1180, 12), (1155, 427), (877, 588)], (877, 588), (1155, 427), 0.12)
    plane([(0, 0), (424, 0), (207, 145), (0, 73)], 3.58)
    plane([(420, 0), (892, 0), (879, 151)], lambda x, y: 5.59 - 0.007 * y, (127, 58))
    plane([(879, 151), (892, 0), (1193, 0)], lambda x, y: 5.59 - 0.007 * y, (198, 128))
    # Steps, seat, awning, scalloped valance and balcony.
    for i in range(3):
        x, y = 549 + 12 * i, 546 - 19 * i
        plane([(x, y), (x + 34, y - 18), (x + 169, y + 17), (x + 134, y + 40)], 0.20 + 0.13 * i)
    wall([(401, 466), (426, 429), (555, 462), (548, 510)], (402, 509), (529, 548))
    plane([(393, 477), (420, 460), (549, 497), (525, 515)], 0.51)
    for x, y in [(406, 514), (523, 549), (546, 538)]:
        post(x, y, y - 39, 4, 0)
    plane(
        [(348, 270), (419, 208), (864, 334), (812, 376)],
        lambda x, y: 2.41 - 0.007 * (y - 272 - 0.225 * (x - 350)),
        (128, 49),
    )
    wall([(348, 270), (812, 374), (812, 389), (348, 285)], (348, 270), (812, 374), 2.42)
    wall([(416, 147), (841, 281), (841, 318), (415, 201)], (415, 201), (841, 318), 2.88)
    # Newsstand, zinc roof and projecting counter.
    wall([(1100, 410), (1275, 466), (1275, 746), (1089, 675)], (1089, 675), (1275, 746))
    wall([(1275, 466), (1405, 406), (1401, 679), (1275, 746)], (1275, 746), (1401, 679))
    plane([(1075, 403), (1226, 317), (1426, 414), (1273, 490)], 2.55, (128, 102))
    plane([(1081, 581), (1113, 563), (1241, 616), (1222, 637)], 1.03)
    # Cast iron lamp and its plinth.
    for y, top, r in [(655, 569, 29), (572, 520, 17), (521, 337, 8), (342, 310, 13)]:
        post(882, y, top, r, 0.13 + (655 - y) / RISE)
    wall([(846, 254), (917, 255), (896, 318), (864, 318)], (846, 655), (917, 655), 0.13)
    plane([(844, 255), (881, 230), (919, 255), (892, 272), (866, 270)], 3.96)
    # Near bollard, wall, handrail and both capstones.
    post(500, 774, 651, 14, 0)
    wall([(588, 690), (900, 792), (894, 937), (588, 830)], (588, 830), (894, 937))
    plane([(588, 690), (625, 670), (907, 768), (866, 784)], 1.31)
    for x, y in [(649, 703), (745, 737), (820, 762)]:
        post(x, y, y - 32, 4, 1.31)
    bar(609, 657, 861, 747, 4, 1.62)
    for x, y in [(528, 641), (827, 761)]:
        wall([(x, y), (x + 61, y + 23), (x + 61, y + 190), (x, y + 169)], (x, y + 169), (x + 61, y + 190))
        wall(
            [(x + 61, y + 23), (x + 107, y - 5), (x + 107, y + 160), (x + 61, y + 190)],
            (x + 61, y + 190),
            (x + 107, y + 160),
        )
        plane([(x - 4, y), (x + 50, y - 32), (x + 113, y - 7), (x + 61, y + 25)], 1.61)


def chunk(tag, data):
    return pack(">I", len(data)) + tag + data + pack(">I", crc32(tag + data))


if __name__ == "__main__":
    street()
    header = pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)
    payload = compress(b"".join(b"\0" + row for row in rows), 9)
    Path("src/engine/art/meshes/quayside.png").write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", payload) + chunk(b"IEND", b"")
    )
