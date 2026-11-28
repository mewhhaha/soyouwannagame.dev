import { C, monkey, rect, line, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { ledge, jumpSignal, rise } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function coyoteTime(c: Ctx, s: DemoState) {
  const t = s.t % 3.2,
    x = 8 + 50 * t;
  const edge = (60 - 8) / 50,
    press = 1.2,
    grace = 0.2;
  const sinceEdge = Math.max(0, t - edge);
  const accepted = flag(s, "on") && press - edge <= grace;
  let y = 60 + 137.5 * sinceEdge ** 2;
  if (accepted && t >= press) {
    y = 60 + 137.5 * (press - edge) ** 2 - rise(t - press, 110, 275);
    if (x >= 104) y = Math.min(y, 60);
  }
  ledge(c, 0, 60, 60);
  ledge(c, 104, 60, 56);
  hero(c, y === 60 ? walk(t, "base", "runner") : monkey(1, "base", "runner"), x, y);
  if (flag(s, "on") && t > edge && sinceEdge < grace) {
    rect(c, x - 10, y - 32, 20, 3, C.ink);
    rect(c, x - 10, y - 32, 20 * (1 - sinceEdge / grace), 3, C.moss);
  }
  jumpSignal(c, t >= press && t < press + 0.15);
  line(c, 60.5, 60, 60.5, 100, C.mag, [2, 2]);
}
