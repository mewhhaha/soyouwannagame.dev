import { lerp, monkey, ell, ground, spr, type Ctx } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

export default function squashAndStretch(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    tt = s.t % 1,
    h = 46 * 4 * tt * (1 - tt),
    near = Math.min(tt, 1 - tt) / 0.1;
  let sy = 1;
  if (on) sy = near < 1 ? lerp(0.6, 1.22, near) : lerp(1.22, 0.96, 1 - Math.abs(1 - 2 * tt) / 0.8);
  ground(c, 66);
  ell(c, 80, 82, 16 * (1 - h / 90), 4 * (1 - h / 90), "rgba(14,15,38,.55)");
  spr(c, monkey(0, "base", "runner"), 80, 83 - h, { sx: 3 / sy, sy: 3 * sy, ox: 6, oy: 12 });
}
