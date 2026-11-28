import { GY, C, monkey, rect, line, ground, type Pt, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { num, type DemoState } from "../engine/runner";

export default function gravity(c: Ctx, s: DemoState) {
  const g = num(s, "g", 600),
    v0 = 150,
    air = (2 * v0) / g,
    T = air + 0.5,
    tt = s.t % T,
    vx = 84 / air;
  const at = (t: number): Pt => [34 + vx * t, GY - (v0 * t - (g * t * t) / 2)];
  ground(c);
  for (let k = 0; k <= 16; k++) {
    const [x, y] = at((air * k) / 16);
    rect(c, x, y - 12, 1, 1, C.line);
  }
  const t = Math.min(tt, air),
    [x, y] = at(t);
  hero(c, monkey(0, "base", "runner"), x, y, 2);
  if (tt < air) {
    const vy = v0 - g * t,
      ex = x + vx * 0.1,
      ey = y - 12 - vy * 0.14;
    line(c, x, y - 12, ex, ey, C.mag);
    rect(c, ex - 1, ey - 1, 3, 3, C.mag);
  }
}
