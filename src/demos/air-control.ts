import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { ledge, rise } from "../engine/platform";
import { num, type DemoState } from "../engine/runner";

export default function airControl(c: Ctx, s: DemoState) {
  const t = Math.min(s.t % 2.3, 1.6),
    steer = num(s, "steer", 0);
  // Keep the takeoff identical. Apply sideways acceleration only after the apex.
  const afterApex = Math.max(0, t - 0.8);
  const x = 18 + 59 * t + (steer * 95 * afterApex ** 2) / 2;
  ledge(c, 0, 85, 160);
  hero(c, monkey(1, "base", "runner"), x, 85 - rise(t, 136, 170));
}
