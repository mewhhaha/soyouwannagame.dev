import { W, H, C, critter, box, checker, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function sprite(c: Ctx, s: DemoState) {
  checker(c, 0, 0, W, H, 10);
  const x = s.hover ? s.px - 24 : 56,
    y = s.hover ? s.py - 24 : 26 + Math.round(Math.sin(s.t * 3) * 2);
  spr(c, critter(0), x, y, { scale: 4 });
  box(c, x - 2, y - 2, 52, 52, C.mag);
}
