import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { ledge, rise } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function oneWayPlatform(c: Ctx, s: DemoState) {
  const t = s.t % 2.5,
    top = 55,
    ground = 91,
    underside = top + 7;
  let y = ground - rise(t, 134, 168);
  if (flag(s, "on")) {
    if (t >= 134 / 168) y = Math.min(y, top);
  } else {
    // A solid ceiling cancels upward velocity when the 24-pixel player hits its underside.
    const contact = (134 - Math.sqrt(134 ** 2 - 2 * 168 * (ground - underside - 24))) / 168;
    if (t >= contact) y = underside + 24 + 84 * (t - contact) ** 2;
  }
  ledge(c, 0, ground, 160);
  ledge(c, 48, top, 65, 7);
  hero(c, monkey(1, "base", "runner"), 80, Math.min(ground, y));
}
