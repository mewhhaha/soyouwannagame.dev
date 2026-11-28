import { C, critter, type Ctx } from "../../engine/engine";
import { face } from "../face";
import {
  FIELD,
  HOT,
  INK,
  PAPER,
  TW,
  arrow,
  art,
  burst,
  cloud,
  fill,
  frame,
  host,
  land,
  layer,
  rays,
  shock,
  streaks,
  stroke,
  sweat,
  tinted,
  treeArt,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.camera;
const SKY = "#5d6fd6";

/** The outline of a tree that isn't being drawn. */
function ghostTree(c: Ctx, x: number, y: number, s: number) {
  c.save();
  c.strokeStyle = "rgba(255,255,255,.9)";
  c.lineWidth = 3;
  c.setLineDash([6, 4]);
  c.strokeRect(x - 5 * s, y - 14 * s, 11 * s, 9 * s);
  c.strokeRect(x - 3 * s, y - 17 * s, 7 * s, 3 * s);
  c.strokeRect(x - s, y - 5 * s, 3 * s, 5 * s);
  c.restore();
}

export const camera: Record<string, Still> = {
  camera: {
    hooks: [{ t: "YOU ONLY\n^SEE THIS", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, SKY);
      cloud(c, 60, 34, 30);
      cloud(c, 150, 60, 26);
      cloud(c, 262, 40, 30);
      land(c, 138, 3);
      art(c, treeArt(), 22, 138 - 68, { s: 4 });
      art(c, treeArt(), 96, 138 - 51, { s: 3 });
      art(c, treeArt(), 256, 138 - 68, { s: 4 });
      art(c, critter(1), 196, 138 - 48, { s: 4 });
      layer(c, 0.68, (x) => {
        fill(x, INK);
        x.clearRect(172, 62, 126, 92);
      });
      frame(c, 172, 62, 126, 92, C.mag, 5, [], 2);
      arrow(c, [112, 104], [164, 112], { bend: 0.3 });
    },
  },
  "camera-follow": {
    hooks: [{ t: "LATE ON\n^PURPOSE", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      streaks(c, LIFT, 16, 140, 18);
      land(c, 146, 3);
      fill(c, INK, 0, 143, TW, 3);
      // the camera's frame, trailing behind
      const X = 28,
        Y = 100,
        W = 150,
        H = 66,
        k = 20;
      for (const [cx, cy, dx, dy] of [
        [X, Y, 1, 1],
        [X + W, Y, -1, 1],
        [X, Y + H, 1, -1],
        [X + W, Y + H, -1, -1],
      ])
        stroke(
          c,
          [
            [cx + dx * k, cy],
            [cx, cy],
            [cx, cy + dy * k],
          ],
          PAPER,
          5,
        );
      stroke(
        c,
        [
          [X + W / 2, Y + 6],
          [X + W / 2, Y + H - 6],
        ],
        C.mag,
        4,
        [7, 7],
      );
      host(c, "happy", 216, 80, 3, { rot: 0.1, look: [1, 0] });
      arrow(c, [X + W / 2 + 12, 124], [210, 118], { bend: 0, w: 6, col: PAPER });
    },
  },
  "dead-zone": {
    hooks: [{ t: "INVISIBLE\n^BOX", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, SKY);
      cloud(c, 262, 26, 30);
      land(c, 146, 3);
      art(c, treeArt(), 22, 146 - 51, { s: 3 });
      art(c, treeArt(), 100, 146 - 68, { s: 4 });
      fill(c, "rgba(255,255,255,.24)", 166, 44, 122, 110);
      frame(c, 166, 44, 122, 110, C.mag, 4, [10, 7], 0);
      host(c, "nervous", 212, 80, 3, { look: [1, 0] });
      shock(c, 288, 114, 8, 20, -0.7, 0.7, 4, PAPER, 4);
      sweat(c, 214, 80, 0.9, true);
    },
  },
  "screen-shake": {
    hooks: [{ t: "FEEL\n^THAT?!", x: 6, y: 9, s: 15, r: -6 }],
    art(c) {
      fill(c, BASE);
      rays(c, 214, 150, LIFT, 18);
      c.save();
      c.translate(160, 90);
      c.rotate(-0.045);
      c.translate(-160, -90);
      fill(c, INK, -20, 141, 360, 3);
      fill(c, DEEP, -20, 144, 360, 60);
      burst(c, 214, 148, 62, PAPER, 16, 0.62, 0.2);
      const img = face("ouch");
      art(c, tinted(img, HOT), 144, 44, { s: 5, alpha: 0.75 });
      art(c, tinted(img, "#39e0ff"), 164, 52, { s: 5, alpha: 0.75 });
      host(c, "ouch", 154, 38, 5, { drop: 0 });
      for (const sx of [-1, 1])
        for (let i = 0; i < 3; i++) {
          const x = 214 + sx * (86 + i * 13);
          stroke(
            c,
            [
              [x, 62 + i * 8],
              [x + sx * 6, 86],
              [x, 110 - i * 8],
            ],
            PAPER,
            4,
          );
        }
      c.restore();
    },
  },
  culling: {
    hooks: [{ t: "WHY\n^DRAW IT?", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, DEEP);
      fill(c, "#122a78", 0, 140, TW, 40);
      const X = 176,
        W = 112;
      c.save();
      c.beginPath();
      c.rect(X, 24, W, 136);
      c.clip();
      fill(c, SKY);
      cloud(c, 240, 50, 24);
      land(c, 140, 3);
      art(c, treeArt(), 182, 140 - 68, { s: 4 });
      art(c, treeArt(), 250, 140 - 51, { s: 3 });
      art(c, critter(1), 218, 140 - 36, { s: 3 });
      c.restore();
      frame(c, X, 24, W, 136, C.mag, 5, [], 2);
      ghostTree(c, 40, 142, 3);
      ghostTree(c, 118, 142, 4);
      ghostTree(c, 312, 142, 3);
    },
  },
};
