import { W, H, C, critter, rect, line, ell, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function shadow(c: Ctx, s: DemoState) {
  rect(c, 0, 0, W, H, "#3a3f8c");
  const h = Math.abs(Math.sin(s.t * 2.5)) * 24;
  ell(c, 40, 82, 11 - h * 0.2, 3.5 - h * 0.06, "rgba(14,15,38,.55)");
  hero(c, critter(0), 40, 84 - h, 2);
  hero(c, critter(0), 120, 84 - h, 2);
  line(c, 80.5, 8, 80.5, 92, C.line, [2, 2]);
}
