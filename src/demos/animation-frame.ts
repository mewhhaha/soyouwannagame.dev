import { C, critter, rect, box, spr, type Ctx } from "../engine/engine";
import { num, type DemoState } from "../engine/runner";

export default function animationFrame(c: Ctx, s: DemoState) {
  const fps = num(s, "fps", 4),
    p = s.t * fps,
    f = Math.floor(p) % 4;
  spr(c, critter(f), 56, 6, { scale: 4 });
  for (let i = 0; i < 4; i++) {
    const x = 20 + i * 32;
    rect(c, x - 2, 64, 28, 28, i === f ? "#3a3e7c" : C.bg2);
    spr(c, critter(i), x, 66, { scale: 2 });
    if (i === f) {
      box(c, x - 2, 64, 28, 28, C.mag);
      rect(c, x - 2, 94, 28 * (p % 1), 2, C.mag);
    }
  }
}
