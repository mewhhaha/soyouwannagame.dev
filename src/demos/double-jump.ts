import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { jumpSignal, ledge, rise } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function doubleJump(c: Ctx, s: DemoState) {
  const t = s.t % 2.6,
    second = 0.65,
    x = 19 + 49 * t;
  const boosted = flag(s, "on") && t >= second;
  const height = boosted ? rise(second, 108, 195) + rise(t - second, 108, 195) : rise(t, 108, 195);
  const feet = 83 - height;
  ledge(c, 0, 83, 43);
  ledge(c, 86, 59, 74);
  jumpSignal(c, t < 0.1 || (t >= second && t < second + 0.1));
  hero(c, monkey(1, "base", "runner"), x, boosted && x >= 86 ? Math.min(59, feet) : feet);
}
