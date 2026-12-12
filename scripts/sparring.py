"""Bake the sparring GIFs and split their frames into lossless sheets."""

import argparse
import subprocess
from math import cos, pi, sin
from pathlib import Path

from motion import MILK, SOURCE, Cel
from PIL import Image

OUT = Path("public/art/motion")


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
            p(
                ink,
                point(a, tail),
                point(a - w, base),
                point(a, tip),
                point(a + w, base),
            )
    for j in range(9):
        a = j * 2 * pi / 9 + 0.34
        r = 20 + 30 * f
        frame.stroke(
            MILK if j % 2 else "#ffed68", 1, point(a, r), point(a, r - 7 * (1 - f))
        )
    return frame.finish()


def bake():
    subprocess.run(["node", "scripts/fighters.mjs"], check=True)
    path = SOURCE / "impact.gif"
    cells = [impact(i) for i in range(8)]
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


def split(name, count):
    cols = 8
    with Image.open(SOURCE / f"{name}.gif") as gif:
        w, h = gif.size
        assert gif.n_frames == count
        sheet = Image.new("RGBA", (w * cols, h * (gif.n_frames // cols)))
        for i in range(gif.n_frames):
            gif.seek(i)
            image = gif.convert("RGBA")
            bounds = image.getbbox()
            assert min(bounds[:2]) > 0 and bounds[2] < w and bounds[3] < h, (
                name,
                i,
                bounds,
            )
            sheet.paste(image, (i % cols * w, i // cols * h))
        sheet.save(OUT / f"{name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--split-only", action="store_true")
    args = parser.parse_args()
    if not args.split_only:
        bake()
    split("impact", 8)
    split("rook", 40)
    split("sable", 40)
