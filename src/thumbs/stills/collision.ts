import { C, type Ctx } from "../../engine/engine";
import {
  FIELD,
  HOT,
  INK,
  MOSS,
  PAPER,
  SUN,
  TH,
  TW,
  arrow,
  burst,
  disc,
  fill,
  frame,
  halftone,
  host,
  loop,
  rays,
  shape,
  shock,
  stroke,
  sweat,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.collision;

function ring(c: Ctx, x: number, y: number, r: number, col: string, tint: string) {
  c.fillStyle = tint;
  c.beginPath();
  c.arc(x, y, r, 0, 7);
  c.fill();
  c.lineWidth = 9;
  c.strokeStyle = INK;
  c.stroke();
  c.lineWidth = 5;
  c.strokeStyle = col;
  c.stroke();
}

export const collision: Record<string, Still> = {
  hitbox: {
    hooks: [{ t: "NOT THE ^SWORD", x: 5, y: 6, s: 11.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 170, 108, LIFT, 16);
      fill(c, INK, 0, 153, TW, 3);
      fill(c, DEEP, 0, 156, TW, 24);
      host(c, "angry", 12, 64, 4, { look: [1, 0], rot: 0.08 });
      host(c, "ouch", 216, 60, 4, { pal: "rose", rot: 0.16 });
      shape(
        c,
        [
          [112, 86],
          [214, 108],
          [112, 134],
          [142, 108],
        ],
        PAPER,
        3,
      );
      fill(c, "rgba(255,46,79,.5)", 108, 88, 128, 42);
      frame(c, 108, 88, 128, 42, HOT, 4, [], 2.5);
      arrow(c, [262, 30], [226, 82], { bend: -0.3, col: SUN });
    },
  },
  hurtbox: {
    hooks: [{ t: "WHY SO\n^SMALL?", x: 5, y: 7, s: 13 }],
    art(c) {
      fill(c, BASE);
      rays(c, 222, 92, LIFT, 16);
      host(c, "nervous", 150, 24, 6, { look: [-1, 0] });
      fill(c, "rgba(62,213,152,.16)", 168, 58, 108, 88);
      frame(c, 168, 58, 108, 88, MOSS, 5, [], 2.5);
      arrow(c, [92, 118], [158, 112], { bend: 0.3, col: SUN });
      sweat(c, 298, 44, 1.2);
    },
  },
  aabb: {
    hooks: [{ t: "ARE THEY\n^TOUCHING?", x: 5, y: 7, s: 11.5 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, 0, 320);
      const A = [180, 30, 88, 82] as const,
        B = [226, 88, 84, 68] as const;
      fill(c, "rgba(111,168,255,.6)", ...A);
      fill(c, "rgba(255,212,71,.6)", ...B);
      const ox = B[0],
        oy = B[1],
        ow = A[0] + A[2] - B[0],
        oh = A[1] + A[3] - B[1];
      fill(c, C.mag, ox, oy, ow, oh);
      frame(c, ...A, C.sky, 5);
      frame(c, ...B, C.sun, 5);
      loop(c, ox + ow / 2, oy + oh / 2, 36, 26, PAPER, 5);
    },
  },
  "circle-collider": {
    hooks: [{ t: "ONE LINE\n^OF MATHS", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      rays(c, 230, 96, LIFT, 16);
      ring(c, 226, 114, 48, C.sky, "rgba(111,168,255,.5)");
      ring(c, 284, 62, 30, C.sun, "rgba(255,212,71,.5)");
      stroke(
        c,
        [
          [226, 114],
          [284, 62],
        ],
        PAPER,
        5,
      );
      disc(c, 226, 114, 7, PAPER, 3);
      disc(c, 284, 62, 7, PAPER, 3);
      host(c, "smug", 24, 100, 3, { look: [1, 0] });
    },
  },
  raycast: {
    hooks: [{ t: "WHAT DID\n^IT HIT?", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 228, 92, LIFT, 18);
      stroke(
        c,
        [
          [262, 82],
          [330, 64],
        ],
        PAPER,
        3,
        [3, 9],
        0,
      );
      fill(c, INK, 225, 21, 40, 136);
      fill(c, C.stone, 228, 24, 34, 130);
      for (let j = 0; j < 5; j++) {
        fill(c, C.stone2, 228, 46 + j * 26, 34, 3);
        fill(c, C.stone2, 240 + (j % 2) * 10, 24 + j * 26, 3, 22);
      }
      host(c, "doubtful", 12, 96, 3, { look: [1, 0] });
      stroke(
        c,
        [
          [86, 128],
          [226, 92],
        ],
        C.mag,
        12,
        [],
        0,
      );
      stroke(
        c,
        [
          [86, 128],
          [226, 92],
        ],
        PAPER,
        5,
        [],
        0,
      );
      burst(c, 226, 92, 24, SUN, 10, 0.5, 0.3);
      disc(c, 226, 92, 7, C.mag, 2.5);
    },
  },
  trigger: {
    hooks: [{ t: "IT KNOWS\n^YOU'RE HERE", x: 5, y: 7, s: 10.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 294, 40, LIFT, 20);
      fill(c, INK, 0, 151, TW, 3);
      fill(c, DEEP, 0, 154, TW, TH - 154);
      fill(c, "rgba(150,255,210,.62)", 192, 68, 86, 83);
      frame(c, 192, 68, 86, 83, MOSS, 4, [10, 7]);
      host(c, "nervous", 199, 85, 3, { look: [1, -1] });
      fill(c, INK, 291, 62, 8, 90);
      fill(c, C.stone, 293, 62, 4, 90);
      shock(c, 295, 40, 24, 36, Math.PI * 0.55, Math.PI * 2.45, 9, SUN, 4);
      fill(c, INK, 279, 23, 32, 34);
      fill(c, SUN, 282, 26, 26, 28);
    },
  },
};
