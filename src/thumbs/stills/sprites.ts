import { C, canvasOf, critter, ctxOf, tile, type Ctx, type Img, type Pal } from "../../engine/engine";
import { face } from "../face";
import {
  FIELD,
  INK,
  PAPER,
  TH,
  TW,
  arrow,
  art,
  card,
  checks,
  disc,
  fill,
  frame,
  halftone,
  host,
  layer,
  pointer,
  rays,
  seam,
  side,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.sprites;
const GRID_A = "#f4f5fb";
const GRID_B = "#cfd3e6";

let panelImg: Img | undefined;
/** The same little 18 × 18 dialog panel the nine-slice demo stretches. */
function panel(): Img {
  if (panelImg) return panelImg;
  const cv = canvasOf(18, 18),
    x = ctxOf(cv);
  x.fillStyle = INK;
  x.fillRect(0, 0, 18, 18);
  for (const [a, b] of [
    [0, 0],
    [16, 0],
    [0, 16],
    [16, 16],
  ])
    x.clearRect(a, b, 2, 2);
  x.fillStyle = "#dfe4ff";
  x.fillRect(2, 2, 14, 14);
  x.fillStyle = INK;
  for (const [a, b] of [
    [2, 2],
    [14, 2],
    [2, 14],
    [14, 14],
  ])
    x.fillRect(a, b, 2, 2);
  x.fillStyle = C.mag;
  for (const [a, b] of [
    [4, 4],
    [11, 4],
    [4, 11],
    [11, 11],
  ])
    x.fillRect(a, b, 3, 3);
  return (panelImg = cv);
}
/** Nine-slice the panel into a box, with the corners drawn `s` times their size. */
function nine(c: Ctx, x: number, y: number, w: number, h: number, s: number) {
  const img = panel(),
    b = 7,
    m = 18 - 2 * b,
    e = b * s;
  const xs = [
    [0, b, x, e],
    [b, m, x + e, w - 2 * e],
    [18 - b, b, x + w - e, e],
  ];
  const ys = [
    [0, b, y, e],
    [b, m, y + e, h - 2 * e],
    [18 - b, b, y + h - e, e],
  ];
  c.imageSmoothingEnabled = false;
  for (const [sx, sw, dx, dw] of xs)
    for (const [sy, sh, dy, dh] of ys) c.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh);
}

export const sprites: Record<string, Still> = {
  sprite: {
    hooks: [{ t: "JUST A\n^PICTURE?", x: 5, y: 8, s: 12.5, r: -3 }],
    art(c) {
      fill(c, BASE);
      rays(c, 238, 92, LIFT, 14);
      c.save();
      c.translate(238, 90);
      c.rotate(0.07);
      fill(c, INK, -55, -53, 118, 118);
      checks(c, -59, -59, 118, 118, 14.75, GRID_A, GRID_B);
      frame(c, -59, -59, 118, 118, C.mag, 5);
      c.restore();
      host(c, "curious", 190, 48, 4, { rot: 0.07, look: [-1, 0], drop: 0, edge: 0 });
      pointer(c, 200, 122, 3);
    },
  },
  "sprite-sheet": {
    hooks: [{ t: "EVERY POSE.\n^ONE FILE.", x: 4, y: 6, s: 10 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, 0, 300);
      c.save();
      c.translate(252, 92);
      c.rotate(0.05);
      card(c, -62, -62, 124, 124, GRID_A, 3, 5);
      checks(c, -62, -62, 124, 124, 15.5, GRID_A, GRID_B);
      for (let i = 0; i < 4; i++) art(c, critter(i), -61 + (i % 2) * 62, -61 + (i >> 1) * 62, { s: 5 });
      fill(c, INK, -1.5, -62, 3, 124);
      fill(c, INK, -62, -1.5, 124, 3);
      frame(c, 0, -62, 62, 62, C.mag, 5);
      c.restore();
      host(c, "amazed", 26, 90, 4, { look: [1, -1] });
    },
  },
  "animation-frame": {
    hooks: [{ t: "IT'S A\n^FLIPBOOK", x: 5, y: 8, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 264, 200, LIFT, 18);
      c.save();
      c.translate(264, 204);
      c.lineCap = "round";
      c.strokeStyle = PAPER;
      c.lineWidth = 4;
      c.setLineDash([2, 12]);
      c.beginPath();
      c.arc(0, 0, 190, -Math.PI / 2 - 0.62, -Math.PI / 2 + 0.2);
      c.stroke();
      c.setLineDash([]);
      [-0.52, -0.28, -0.04, 0.2].forEach((a, i) => {
        c.save();
        c.rotate(a);
        card(c, -40, -174, 80, 92, i === 3 ? PAPER : "#ffe9bd", 3, 4);
        art(c, critter(i), -30, -160, { s: 5 });
        c.restore();
      });
      c.restore();
      host(c, "happy", 22, 100, 3, { look: [1, 0] });
    },
  },
  "texture-atlas": {
    hooks: [{ t: "PACK IT\n^ALL IN!", x: 96, y: 8, at: "right", s: 13, r: 3 }],
    art(c) {
      fill(c, BASE);
      rays(c, 96, 92, LIFT, 14);
      const X = 18,
        Y = 22;
      card(c, X, Y, 152, 134, "#22244d", 3, 5);
      checks(c, X, Y, 152, 134, 9.5, "#2d3063", "#22244d");
      art(c, face("nervous"), X + 3, Y + 3, { s: 4 });
      art(c, tile("grass"), X + 102, Y + 3, { s: 6 });
      art(c, tile("stone"), X + 108, Y + 53, { s: 5 });
      art(c, critter(1), X + 3, Y + 95, { s: 3 });
      art(c, critter(3, "moss"), X + 41, Y + 95, { s: 3 });
      art(c, tile("water"), X + 80, Y + 98, { s: 4 });
      art(c, tile("dirt"), X + 115, Y + 98, { s: 4 });
      frame(c, X + 3, Y + 3, 96, 88, C.mag, 3, [6, 5]);
    },
  },
  pivot: {
    hooks: [{ t: "MOVE\n^THIS DOT", x: 96, y: 8, at: "right", s: 13 }],
    art(c) {
      fill(c, BASE);
      rays(c, 104, 100, LIFT, 12);
      fill(c, DEEP, 0, 134, TW, TH - 134);
      fill(c, INK, 0, 132, TW, 3);
      host(c, "dizzy", 44, 44, 5, { rot: 0.62 });
      disc(c, 104, 99, 11, C.mag, 3);
      fill(c, PAPER, 96, 97.5, 16, 3);
      fill(c, PAPER, 102.5, 91, 3, 16);
      arrow(c, [240, 124], [124, 102], { bend: -0.22 });
    },
  },
  "nine-slice": {
    hooks: [
      { t: "SMEARED", x: 4, y: 7, s: 11.5, r: -3 },
      { t: "^SHARP", x: 96, y: 7, at: "right", s: 11.5, r: 3 },
    ],
    art(c) {
      fill(c, DEEP);
      side(c, "right", 160, 22, () => {
        fill(c, BASE);
        rays(c, 244, 110, LIFT, 14);
      });
      c.imageSmoothingEnabled = false;
      fill(c, "rgba(14,15,38,.45)", 20, 84, 122, 72);
      c.drawImage(panel(), 14, 78, 122, 72);
      fill(c, "rgba(14,15,38,.45)", 190, 84, 122, 72);
      nine(c, 184, 78, 122, 72, 4);
      seam(c, 160, 22);
    },
  },
  alpha: {
    hooks: [
      { t: "THE 4TH\n^NUMBER", x: 5, y: 8, s: 13 },
      { t: "?", x: 43.5, y: 63, at: "centre", s: 10 },
    ],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, 0, TH, 240);
      side(c, "right", 186, 22, () => checks(c, 140, 0, 180, TH, 18, GRID_A, GRID_B));
      seam(c, 186, 22);
      layer(c, 0.42, (x) => host(x, "plain", 192, 34, 5, { look: [-1, 0], drop: 0 }));
      ["#ff4d5e", "#2fd08a", "#4f8dff"].forEach((col, i) => card(c, 18 + i * 37, 118, 30, 30, col, 3, 3));
      card(c, 129, 118, 30, 30, GRID_A, 3, 3);
      checks(c, 129, 118, 30, 30, 10, GRID_A, GRID_B);
    },
  },
  "palette-swap": {
    hooks: [{ t: "DRAWN ONCE", x: 50, y: 6, at: "centre", s: 14.5, r: -2 }],
    art(c) {
      fill(c, BASE);
      rays(c, 160, 200, LIFT, 18);
      (["base", "moss", "sky", "rose"] as Pal[]).forEach((pal, i) =>
        host(c, "happy", 2 + i * 74, 76 + (i % 2) * 6, 4, { pal, rot: (i - 1.5) * 0.05 }),
      );
    },
  },
};
