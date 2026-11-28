import { C, critter, rect, box, poly, checker, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function spriteSheet(c: Ctx, s: DemoState) {
  const f = Math.floor(s.t * 6) % 4;
  checker(c, 12, 22, 56, 56, 7);
  for (let i = 0; i < 4; i++) {
    const cx = 12 + (i % 2) * 28,
      cy = 22 + (i >> 1) * 28;
    spr(c, critter(i), cx + 2, cy + 2, { scale: 2 });
    box(c, cx, cy, 28, 28, C.line);
  }
  box(c, 12 + (f % 2) * 28, 22 + (f >> 1) * 28, 28, 28, C.mag);
  rect(c, 76, 49, 10, 2, C.white);
  poly(
    c,
    [
      [86, 46],
      [91, 50],
      [86, 54],
    ],
    C.white,
  );
  spr(c, critter(f), 100, 26, { scale: 4 });
}
