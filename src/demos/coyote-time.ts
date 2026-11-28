import { C, monkey, rect, box, line, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function coyoteTime(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    t = s.t % 3.2,
    x = 8 + 50 * t,
    EDGE = 1.08,
    PRESS = 1.2,
    AIR = 0.8;
  rect(c, 0, 60, 60, 40, C.bg2);
  rect(c, 0, 60, 60, 1, C.line);
  rect(c, 104, 60, 56, 40, C.bg2);
  rect(c, 104, 60, 56, 1, C.line);
  let y = 60;
  if (on) {
    const j = t - PRESS;
    if (j > 0 && j < AIR) y = 60 - (110 * j - 137.5 * j * j);
  } else if (t > EDGE) y = 60 + 320 * (t - EDGE) ** 2;
  hero(c, y === 60 && t < 2.9 ? walk(s.t, "base", "runner") : monkey(1, "base", "runner"), x, y, 2);
  if (on && t > EDGE && t < EDGE + 0.2) {
    rect(c, x - 10, y - 32, 20, 3, C.ink);
    rect(c, x - 10, y - 32, 20 * (1 - (t - EDGE) / 0.2), 3, C.moss);
  }
  rect(c, 6, 6, 12, 12, t > PRESS && t < PRESS + 0.25 ? C.mag : C.line);
  box(c, 6, 6, 12, 12, C.white);
  line(c, 60.5, 60, 60.5, 100, C.mag, [2, 2]);
}
