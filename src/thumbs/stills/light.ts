import { C, type Ctx } from "../../engine/engine";
import {
  FIELD,
  INK,
  PAPER,
  SUN,
  TH,
  TW,
  art,
  cloud,
  disc,
  fill,
  glow,
  host,
  land,
  layer,
  rays,
  seam,
  side,
  sparkle,
  treeArt,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.light;
const SKY = "#5d6fd6";

function stars(c: Ctx, n = 22, col = PAPER) {
  for (let i = 0; i < n; i++) fill(c, col, (i * 131) % TW, (i * 47) % 100, 2, 2);
}
/** A sunny strip of world: sky, clouds, a tree and the ground. */
function meadow(c: Ctx, y: number) {
  fill(c, SKY);
  cloud(c, 70, 38, 34);
  cloud(c, 258, 28, 40);
  land(c, y, 3);
  art(c, treeArt(), 18, y - 68, { s: 4 });
  art(c, treeArt(), 276, y - 51, { s: 3 });
}
function bricks(c: Ctx, bumpy: boolean) {
  const W = 46,
    H = 24;
  fill(c, bumpy ? "#2b2843" : "#4d4868");
  for (let j = 0; j * H < TH; j++)
    for (let i = -1; i * W < TW; i++) {
      const x = i * W + (j % 2) * (W / 2) + 2,
        y = j * H + 2;
      fill(c, bumpy ? "#c8694f" : "#b3604b", x, y, W - 4, H - 4);
      if (!bumpy) continue;
      fill(c, "#f4aa8b", x, y, W - 4, 4);
      fill(c, "#f4aa8b", x, y, 4, H - 4);
      fill(c, "#7b3526", x, y + H - 8, W - 4, 4);
      fill(c, "#7b3526", x + W - 8, y, 4, H - 4);
    }
}

export const light: Record<string, Still> = {
  "point-light": {
    hooks: [{ t: "IT'S A\n^HOLE?!", x: 5, y: 8, s: 14 }],
    art(c) {
      meadow(c, 136);
      host(c, "happy", 168, 50, 4, { drop: 0, edge: 0 });
      layer(c, 0.95, (x) => {
        fill(x, "#08081a");
        x.globalCompositeOperation = "destination-out";
        const g = x.createRadialGradient(216, 96, 40, 216, 96, 86);
        g.addColorStop(0, "rgba(0,0,0,1)");
        g.addColorStop(0.72, "rgba(0,0,0,.95)");
        g.addColorStop(1, "rgba(0,0,0,0)");
        x.fillStyle = g;
        x.fillRect(0, 0, TW, TH);
      });
      glow(c, 216, 96, 100, "255,212,71", 0.22);
      c.save();
      c.strokeStyle = PAPER;
      c.lineWidth = 3;
      c.lineCap = "round";
      c.setLineDash([3, 10]);
      c.beginPath();
      c.arc(216, 96, 80, 0, 7);
      c.stroke();
      c.restore();
    },
  },
  "ambient-light": {
    hooks: [
      { t: "MIDNIGHT", x: 4, y: 7, s: 11.5 },
      { t: "^NOON", x: 96, y: 7, at: "right", s: 11.5 },
    ],
    art(c) {
      // the same meadow twice: only the ambient light differs
      meadow(c, 150);
      disc(c, 286, 80, 15, SUN, 3);
      host(c, "happy", 190, 62, 4, { drop: 0 });
      side(c, "left", 160, 22, () => {
        host(c, "plain", 34, 62, 4, { drop: 0, edge: 0 });
        fill(c, "rgba(8,8,26,.88)");
        stars(c);
        disc(c, 132, 86, 12, "#dfe4ff", 0);
        disc(c, 138, 82, 10, "#0d0e28", 0);
        // all you can make out at midnight is a pair of eyes
        for (const x of [50, 94]) {
          fill(c, PAPER, x + 4, 94, 12, 24);
          fill(c, PAPER, x, 98, 20, 16);
          fill(c, INK, x + 8, 102, 12, 12);
        }
      });
      seam(c, 160, 22);
    },
  },
  "normal-map": {
    hooks: [
      { t: "FLAT", x: 5, y: 7, s: 13.5 },
      { t: "^BUMPY", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      bricks(c, false);
      fill(c, "rgba(8,8,26,.28)");
      side(c, "right", 160, 22, () => {
        bricks(c, true);
        const g = c.createRadialGradient(250, 96, 20, 250, 96, 190);
        g.addColorStop(0, "rgba(8,8,26,0)");
        g.addColorStop(1, "rgba(8,8,26,.72)");
        c.fillStyle = g;
        c.fillRect(0, 0, TW, TH);
        glow(c, 250, 96, 90, "255,220,150", 0.35);
      });
      seam(c, 160, 22);
    },
  },
  "additive-blending": {
    hooks: [{ t: "WHY FIRE\n^GLOWS", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, DEEP);
      rays(c, 232, 120, BASE, 16);
      // a fire is nothing but soft blobs added on top of each other
      for (let i = 0; i < 46; i++) {
        const t = i / 45,
          sway = Math.sin(t * 9 + 1) * (1 - t) * 14;
        glow(c, 232 + sway, 150 - t * 118, 12 + (1 - t) * 34, t > 0.6 ? "255,70,60" : "255,120,36", 0.3);
      }
      glow(c, 232, 142, 34, "255,236,150", 0.75);
      for (const [x, y] of [
        [206, 62],
        [262, 80],
        [246, 34],
        [198, 104],
      ])
        fill(c, "#ffd447", x, y, 4, 4);
      fill(c, INK, 190, 152, 86, 14);
      fill(c, C.dirt, 193, 155, 80, 8);
      fill(c, C.dirt2, 193, 160, 80, 3);
      host(c, "amazed", 34, 96, 4, { look: [1, 0], drop: 0 });
      glow(c, 138, 132, 56, "255,130,50", 0.3);
    },
  },
  bloom: {
    hooks: [
      { t: "DULL", x: 5, y: 7, s: 13.5 },
      { t: "^GLOWING", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      fill(c, DEEP);
      stars(c, 18, "#8d93b8");
      fill(c, "#22244d", 0, 150, TW, 30);
      fill(c, INK, 0, 148, TW, 3);
      const lamps: [number, string, string][] = [
        [44, C.sun, "255,212,71"],
        [118, C.mag, "255,43,214"],
        [206, C.mag, "255,43,214"],
        [280, C.sun, "255,212,71"],
      ];
      for (const [x] of lamps) fill(c, C.stone2, x - 2, 96, 5, 54);
      side(c, "right", 160, 22, () => {
        fill(c, LIFT);
        stars(c, 18);
        fill(c, "#2d3070", 0, 150, TW, 30);
        fill(c, INK, 0, 148, TW, 3);
        for (const [x, , rgb] of lamps) {
          fill(c, C.stone2, x - 2, 96, 5, 54);
          glow(c, x, 82, 76, rgb, 0.75);
          glow(c, x, 82, 30, "255,255,255", 0.6);
        }
      });
      for (const [x, col] of lamps) {
        fill(c, INK, x - 15, 65, 30, 34);
        fill(c, col, x - 12, 68, 24, 28);
      }
      sparkle(c, 244, 52, 9);
      seam(c, 160, 22);
    },
  },
};
