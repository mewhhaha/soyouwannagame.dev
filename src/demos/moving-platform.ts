import { monkey, rect, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { ledge } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function movingPlatform(c: Ctx, s: DemoState) {
  const t = s.t % 4,
    dx = 40 * (1 - Math.cos((t * Math.PI) / 2));
  rect(c, 32, 75, 92, 2, "#586376");
  ledge(c, 18 + dx, 67, 40, 8);
  const carry = flag(s, "on");
  // The stationary rider loses support when the left edge moves past its feet.
  const lostAt = Math.acos(0.5) / (Math.PI / 2);
  const fall = carry ? 0 : Math.max(0, t - lostAt);
  hero(c, monkey(0, "base", "runner"), 38 + (carry ? dx : 0), 67 + 85 * fall * fall);
}
