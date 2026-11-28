import { C, ease, lerp, type Ctx, type Pt } from "../../engine/engine";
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
  burst,
  card,
  disc,
  fill,
  halftone,
  host,
  rays,
  seam,
  shock,
  side,
  sticker,
  streaks,
  stroke,
  sweat,
  tinted,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.motion;

const mix = (a: number[], b: number[], t: number) =>
  `rgb(${a.map((v, i) => Math.round(lerp(v, b[i], t))).join(",")})`;
/** A square turned about its centre, with an ink edge. */
function turned(c: Ctx, x: number, y: number, size: number, rot: number, col: string, alpha = 1) {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.globalAlpha = alpha;
  fill(c, INK, -size / 2 - 3, -size / 2 - 3, size + 6, size + 6);
  fill(c, col, -size / 2, -size / 2, size, size);
  c.restore();
}

export const motion: Record<string, Still> = {
  "delta-time": {
    hooks: [
      { t: "60 FPS", x: 5, y: 7, s: 13.5 },
      { t: "^12 FPS", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      const img = face("happy", "base", [1, 0]),
        slow = face("ouch", "rose");
      fill(c, BASE);
      streaks(c, LIFT, 60, 170, 16);
      for (let i = 0; i < 5; i++)
        art(c, tinted(img, PAPER), 4 + i * 11, 78, { s: 3, alpha: 0.16 + i * 0.07 });
      sticker(c, img, 62, 78, { s: 3 });
      for (let i = 0; i < 13; i++) fill(c, PAPER, 8 + i * 10, 158, 3, 8);
      side(c, "right", 160, 22, () => {
        fill(c, DEEP);
        for (let i = 0; i < 2; i++)
          art(c, tinted(slow, PAPER), 150 + i * 44, 78, { s: 3, alpha: 0.2 + i * 0.14 });
        sticker(c, slow, 238, 78, { s: 3 });
        for (let i = 0; i < 4; i++) fill(c, PAPER, 162 + i * 44, 158, 6, 8);
      });
      seam(c, 160, 22);
    },
  },
  lerp: {
    hooks: [
      { t: "WHAT'S\n^IN BETWEEN?", x: 5, y: 6, s: 11 },
      { t: "A", x: 11.9, y: 76, at: "centre", s: 8 },
      { t: "B", x: 90.6, y: 36.5, at: "centre", s: 8 },
    ],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, TH, 300);
      const A: Pt = [38, 152],
        B: Pt = [290, 80];
      stroke(c, [A, B], PAPER, 5, [3, 12]);
      disc(c, A[0], A[1], 19, C.sky, 3);
      disc(c, B[0], B[1], 19, C.sky, 3);
      host(c, "curious", lerp(A[0], B[0], 0.72) - 36, lerp(A[1], B[1], 0.72) - 34, 3, { look: [1, 0] });
    },
  },
  easing: {
    hooks: [{ t: "ROBOT OR\n^ALIVE?", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 236, 90, LIFT, 14);
      const X = 172,
        Y = 22,
        W = 130,
        H = 132;
      card(c, X, Y, W, H, "#1a1b47", 3, 5);
      for (let i = 1; i < 4; i++) {
        fill(c, "#2c2f66", X + (i * W) / 4, Y, 1.5, H);
        fill(c, "#2c2f66", X, Y + (i * H) / 4, W, 1.5);
      }
      const at = (f: (t: number) => number, u: number): Pt => [
        X + 14 + u * (W - 28),
        Y + H - 16 - f(u) * (H - 32),
      ];
      const curve = (f: (t: number) => number) => Array.from({ length: 33 }, (_, i) => at(f, i / 32));
      stroke(c, curve(ease.linear), "#8d93b8", 3, [5, 6], 0);
      stroke(c, curve(ease.inOut), SUN, 7);
      const [bx, by] = at(ease.inOut, 0.72);
      disc(c, bx, by, 10, PAPER, 3);
      host(c, "smug", 24, 98, 3, { look: [1, 0] });
    },
  },
  tween: {
    hooks: [{ t: "NO FRAMES\n^DRAWN", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, 0, 300);
      for (let k = 0; k <= 5; k++) {
        const u = k / 5,
          solid = k === 0 || k === 5;
        turned(
          c,
          lerp(46, 250, u),
          lerp(150, 92, u),
          lerp(24, 82, u),
          u * 1.2,
          mix([111, 168, 255], [255, 212, 71], u),
          solid ? 1 : 0.38,
        );
      }
    },
  },
  "squash-and-stretch": {
    hooks: [
      { t: "STIFF", x: 5, y: 7, s: 13.5 },
      { t: "^JUICY", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      fill(c, DEEP);
      fill(c, INK, 0, 150, TW, 3);
      fill(c, "#5c0d35", 0, 153, TW, 27);
      host(c, "deadpan", 30, 62, 4);
      side(c, "right", 160, 22, () => {
        fill(c, BASE);
        rays(c, 244, 150, LIFT, 18);
        fill(c, INK, 0, 150, TW, 3);
        fill(c, DEEP, 0, 153, TW, 27);
        shock(c, 244, 150, 86, 102, Math.PI + 0.15, Math.PI + 0.6, 3, PAPER, 4);
        shock(c, 244, 150, 86, 102, -0.6, -0.15, 3, PAPER, 4);
        sticker(c, face("happy"), 172, 94, { sx: 6, sy: 2.6 });
      });
      seam(c, 160, 22);
    },
  },
  gravity: {
    hooks: [{ t: "FLOATY OR\n^SNAPPY?", x: 5, y: 6, s: 11.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 222, 60, LIFT, 14);
      fill(c, INK, 0, 161, TW, 3);
      fill(c, DEEP, 0, 164, TW, 16);
      const arc = (x0: number, peakX: number, peakY: number, n: number, col: string) => {
        for (let i = 0; i <= n; i++) {
          const x = x0 + ((peakX - x0) * 2 * i) / n,
            k = (x - peakX) / (peakX - x0);
          disc(c, x, peakY + (161 - peakY) * k * k, 4.5, col, 2.5);
        }
      };
      arc(40, 232, 92, 18, PAPER);
      arc(40, 96, 134, 6, SUN);
      host(c, "happy", 196, 24, 3, { rot: -0.08 });
      arrow(c, [292, 66], [292, 132], { bend: 0, col: SUN, w: 10 });
    },
  },
  "coyote-time": {
    hooks: [{ t: "JUMP IN\n^MID-AIR?!", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 226, 92, LIFT, 14);
      const g = c.createLinearGradient(0, 120, 0, TH);
      g.addColorStop(0, "rgba(14,15,38,0)");
      g.addColorStop(1, "rgba(14,15,38,.55)");
      c.fillStyle = g;
      c.fillRect(134, 120, TW - 134, TH - 120);
      stroke(
        c,
        [
          [140, 124],
          [316, 124],
        ],
        PAPER,
        3,
        [3, 10],
        0,
      );
      fill(c, INK, 0, 120, 137, 60);
      fill(c, "#3a3f8c", 0, 123, 134, 57);
      fill(c, "#5d6fd6", 0, 123, 134, 8);
      host(c, "nervous", 184, 34, 5, { look: [0, 1], rot: 0.06 });
      sweat(c, 300, 28, 1.2);
      sweat(c, 180, 70, 1, true);
    },
  },
  "hit-stop": {
    hooks: [{ t: "WHY HITS\n^FREEZE", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      rays(c, 206, 124, LIFT, 22);
      burst(c, 206, 124, 54, PAPER, 14, 0.55, 0.1);
      burst(c, 206, 124, 30, SUN, 10, 0.5);
      host(c, "angry", 104, 88, 4, { look: [1, 0], rot: 0.14 });
      host(c, "ouch", 222, 76, 4, { pal: "rose", rot: 0.3 });
      // the pause sign
      disc(c, 286, 34, 22, INK, 0);
      fill(c, PAPER, 276, 23, 7, 22);
      fill(c, PAPER, 289, 23, 7, 22);
    },
  },
  particles: {
    hooks: [{ t: "LOOK\n^CLOSER", x: 5, y: 7, s: 13 }],
    art(c) {
      fill(c, DEEP);
      rays(c, 132, 176, "#a01a5c", 16);
      const rnd = (i: number, k: number) => {
        const v = Math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
        return v - Math.floor(v);
      };
      for (let i = 0; i < 150; i++) {
        const life = rnd(i, 1),
          t = (1 - life) * 1.05,
          vx = (rnd(i, 2) - 0.42) * 170,
          vy = -150 - rnd(i, 3) * 100;
        const x = 132 + vx * t,
          y = 176 + vy * t + 150 * t * t,
          size = 4 + rnd(i, 4) * 5;
        c.globalAlpha = Math.min(1, life * 1.6);
        fill(c, life > 0.65 ? PAPER : life > 0.35 ? C.sun : C.mag, x, y, size, size);
      }
      c.globalAlpha = 1;
      // the magnifying glass: up close, a spark is one plain square
      stroke(
        c,
        [
          [266, 124],
          [298, 152],
        ],
        "#c9cfe4",
        11,
      );
      disc(c, 236, 92, 50, PAPER, 4);
      disc(c, 236, 92, 43, "#3b0a24", 0);
      card(c, 216, 72, 40, 40, C.sun, 3, 0);
      fill(c, C.mag, 262, 66, 9, 9);
      fill(c, PAPER, 204, 118, 7, 7);
    },
  },
  trail: {
    hooks: [{ t: "GHOSTS = ^SPEED", x: 5, y: 6, s: 11.5 }],
    art(c) {
      fill(c, BASE);
      streaks(c, LIFT, 56, 170, 20);
      const img = face("happy", "base", [1, 0]);
      for (let i = 0; i < 4; i++)
        art(c, tinted(img, mix([255, 43, 214], [255, 212, 71], i / 3)), 4 + i * 47, 74 - i * 2, {
          s: 4,
          alpha: 0.22 + i * 0.16,
        });
      host(c, "happy", 204, 62, 4, { rot: 0.1, look: [1, 0] });
    },
  },
};
