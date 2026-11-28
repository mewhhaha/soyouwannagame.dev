import { C, type Ctx, type Pt } from "../../engine/engine";
import { face } from "../face";
import {
  FIELD,
  INK,
  PAPER,
  SUN,
  TH,
  TW,
  arrow,
  art,
  disc,
  fill,
  halftone,
  host,
  oval,
  rays,
  seam,
  shape,
  shock,
  side,
  sticker,
  stroke,
  tinted,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.shadows;
const SHADE = "rgba(14,15,38,.8)";

type Box = readonly [number, number, number, number];
/** Stretch every edge of a box away from the light and fill the wedge, as the shadow-casting demo does. */
function wedges(c: Ctx, [x, y, w, h]: Box, lx: number, ly: number, col: string) {
  const pts: Pt[] = [
    [x, y],
    [x + w, y],
    [x + w, y + h],
    [x, y + h],
  ];
  for (let i = 0; i < 4; i++) {
    const a = pts[i],
      b = pts[(i + 1) % 4],
      k = 20;
    shape(
      c,
      [
        a,
        b,
        [b[0] + (b[0] - lx) * k, b[1] + (b[1] - ly) * k],
        [a[0] + (a[0] - lx) * k, a[1] + (a[1] - ly) * k],
      ],
      col,
    );
  }
}
function block(c: Ctx, [x, y, w, h]: Box) {
  fill(c, INK, x - 3, y - 3, w + 6, h + 6);
  fill(c, C.stone, x, y, w, h);
  fill(c, "#b9bedb", x + 4, y + 4, w - 8, 5);
  fill(c, C.stone2, x, y + h - 6, w, 6);
}
function lamp(c: Ctx, x: number, y: number, r: number) {
  shock(c, x, y, r + 7, r + 15, 0, Math.PI * 1.75, 8, SUN, 4);
  disc(c, x, y, r, SUN, 3);
  disc(c, x - r * 0.25, y - r * 0.25, r * 0.35, "#fff6c9", 0);
}

export const shadows: Record<string, Still> = {
  shadow: {
    hooks: [{ t: "WHICH ONE ^JUMPS?", x: 50, y: 5, at: "centre", s: 11.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 160, 210, LIFT, 18);
      fill(c, DEEP, 0, 148, TW, TH - 148);
      oval(c, 90, 162, 36, 7, SHADE);
      host(c, "plain", 42, 48, 4);
      host(c, "plain", 182, 48, 4);
      stroke(
        c,
        [
          [160, 56],
          [160, 176],
        ],
        PAPER,
        3,
        [2, 9],
        0,
      );
    },
  },
  "blob-shadow": {
    hooks: [{ t: "WAIT,\n^IT'S FAKE?", x: 97, y: 7, at: "right", s: 12, r: -3 }],
    art(c) {
      fill(c, BASE);
      rays(c, 76, 150, LIFT, 14);
      fill(c, DEEP, 0, 140, TW, TH - 140);
      oval(c, 72, 158, 52, 10, SHADE);
      host(c, "shocked", 10, 14, 5, { look: [0, 1] });
      arrow(c, [262, 110], [142, 160], { bend: -0.32 });
    },
  },
  "drop-shadow": {
    hooks: [{ t: "COPY.\nNUDGE.\n^DONE.", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, 0, 320);
      const img = face("smug");
      art(c, tinted(img, INK), 196, 54, { s: 5, alpha: 0.55 });
      sticker(c, img, 172, 26, { s: 5, drop: 0 });
    },
  },
  "cast-shadow": {
    hooks: [{ t: "SQUASHED\n^& SLANTED", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      rays(c, 288, 26, LIFT, 20);
      fill(c, DEEP, 0, 138, TW, TH - 138);
      // the silhouette, flattened onto the floor and leaned away from the lamp
      const img = face("plain"),
        len = 0.42,
        shear = 4.2;
      c.save();
      c.globalAlpha = 0.8;
      c.imageSmoothingEnabled = false;
      c.transform(4, 0, shear, -4 * len, 180 - 22 * shear, 138 + 88 * len);
      c.drawImage(tinted(img, INK), 0, 0);
      c.restore();
      host(c, "plain", 180, 50, 4, { look: [-1, 1], drop: 0 });
      lamp(c, 288, 26, 13);
    },
  },
  "shadow-casting": {
    hooks: [{ t: "THIS ONE'S\n^REAL", x: 5, y: 7, s: 12.5 }],
    art(c) {
      const L: Pt = [70, 132],
        boxes: Box[] = [
          [200, 24, 44, 44],
          [214, 112, 54, 34],
          [134, 108, 26, 26],
        ];
      const g = c.createRadialGradient(L[0], L[1], 10, L[0], L[1], 300);
      g.addColorStop(0, "#fbfcff");
      g.addColorStop(0.45, BASE);
      g.addColorStop(1, DEEP);
      c.fillStyle = g;
      c.fillRect(0, 0, TW, TH);
      for (const b of boxes) wedges(c, b, L[0], L[1], "rgba(14,15,38,.88)");
      boxes.forEach((b) => block(c, b));
      lamp(c, L[0], L[1], 12);
      // someone is hiding in the dark
      for (const x of [270, 292]) {
        fill(c, PAPER, x + 2, 54, 12, 18);
        fill(c, PAPER, x, 57, 16, 12);
        fill(c, INK, x, 61, 8, 8);
      }
    },
  },
  "soft-shadow": {
    hooks: [
      { t: "HARD", x: 5, y: 7, s: 13.5 },
      { t: "^SOFT", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      const scene = (x: number, soft: boolean) => {
        const b: Box = [x + 62, 78, 46, 46],
          lx = x + 24,
          ly = 76,
          R = 13;
        if (soft)
          for (let i = 0; i < 18; i++)
            wedges(c, b, lx + Math.cos(i * 0.349) * R, ly + Math.sin(i * 0.349) * R, "rgba(14,15,38,.085)");
        else wedges(c, b, lx, ly, "rgba(14,15,38,.85)");
        block(c, b);
        disc(c, lx, ly, soft ? R : 5, SUN, 3);
      };
      side(c, "left", 160, 22, () => {
        fill(c, BASE);
        scene(0, false);
      });
      side(c, "right", 160, 22, () => {
        fill(c, LIFT);
        scene(166, true);
      });
      seam(c, 160, 22);
    },
  },
};
