import { C } from "../../engine/engine";
import { face } from "../face";
import { FIELD, PAPER, SUN, TH, TW, art, card, fill, host, mush, rays, seam, side } from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.look;
const PLUM = "#3a2a7a";

export const look: Record<string, Still> = {
  "texture-filtering": {
    hooks: [
      { t: "BLURRY", x: 5, y: 7, s: 13.5 },
      { t: "^CRISP", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      fill(c, DEEP);
      mush(c, face("dizzy"), 26, 70, 4);
      side(c, "right", 160, 22, () => {
        fill(c, BASE);
        rays(c, 244, 112, LIFT, 16);
        host(c, "happy", 196, 70, 4);
      });
      seam(c, 160, 22);
    },
  },
  dithering: {
    hooks: [{ t: "ONLY 2\n^COLOURS", x: 5, y: 7, s: 13 }],
    art(c) {
      // an ordered dither, big enough to see: the same pattern the demo uses
      const B = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5],
        S = 5;
      fill(c, PLUM);
      for (let j = 0; j * S < TH; j++)
        for (let i = 0; i * S < TW; i++) {
          const v = (i * S - 70) / (TW - 110) + (j * S) / TH / 6;
          if (v > (B[(j % 4) * 4 + (i % 4)] + 0.5) / 16) fill(c, SUN, i * S, j * S, S, S);
        }
      card(c, 18, 112, 42, 42, PLUM, 3, 4);
      card(c, 76, 112, 42, 42, SUN, 3, 4);
    },
  },
  outline: {
    hooks: [
      { t: "WHERE?", x: 5, y: 7, s: 13.5 },
      { t: "^THERE!", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      fill(c, C.moss);
      for (let i = 0; i < 60; i++) fill(c, C.leaf, (i * 53) % TW, (i * 37) % TH, 9, 4);
      for (let i = 0; i < 24; i++) fill(c, "#7be8bb", (i * 97 + 20) % TW, (i * 61 + 9) % TH, 5, 3);
      art(c, face("plain", "moss"), 30, 70, { s: 4 });
      host(c, "happy", 196, 70, 4, { pal: "moss", edge: 5 });
      seam(c, 160, 22);
    },
  },
  "anti-aliasing": {
    hooks: [
      { t: "JAGGED", x: 5, y: 7, s: 13.5 },
      { t: "^SMOOTH", x: 95, y: 7, at: "right", s: 13.5 },
    ],
    art(c) {
      const S = 12,
        cx = 160,
        cy = 156,
        r = 90;
      const cover = (i: number, j: number) => {
        let n = 0;
        for (let a = 0; a < 4; a++)
          for (let b = 0; b < 4; b++)
            if (Math.hypot((i + (a + 0.5) / 4) * S - cx, (j + (b + 0.5) / 4) * S - cy) < r) n++;
        return n / 16;
      };
      const disc = (smooth: boolean) => {
        for (let j = 0; j * S < TH; j++)
          for (let i = 0; i * S < TW; i++) {
            const v = cover(i, j);
            c.globalAlpha = smooth ? v : v >= 0.5 ? 1 : 0;
            fill(c, PAPER, i * S, j * S, S, S);
          }
        c.globalAlpha = 0.16;
        for (let i = 0; i * S < TW; i++) fill(c, PAPER, i * S, 0, 1, TH);
        for (let j = 0; j * S < TH; j++) fill(c, PAPER, 0, j * S, TW, 1);
        c.globalAlpha = 1;
      };
      fill(c, DEEP);
      disc(false);
      side(c, "right", 160, 22, () => {
        fill(c, BASE);
        disc(true);
      });
      seam(c, 160, 22);
    },
  },
};
