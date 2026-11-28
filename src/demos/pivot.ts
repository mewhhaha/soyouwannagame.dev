import { GY, C, critter, ring, cross, ground, spr, type Ctx } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

export default function pivot(c: Ctx, s: DemoState) {
  ground(c);
  const feet = flag(s, "feet"),
    rot = Math.sin(s.t * 2.2) * 0.7;
  const x = 80,
    y = feet ? GY : GY - 24;
  spr(c, critter(0), x, y, { scale: 4, rot, ox: 6, oy: feet ? 12 : 6 });
  ring(c, x, y, 6, C.mag);
  cross(c, x, y, C.mag, 4);
}
