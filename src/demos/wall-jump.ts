import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { jumpSignal, ledge, rise } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function wallJump(c: Ctx, s: DemoState) {
  const t = s.t % 2.8,
    launch = 0.75,
    elapsed = Math.max(0, t - launch);
  const on = flag(s, "on");
  const x = t < launch ? 52 + 48 * t : on ? Math.max(19, 88 - 67 * elapsed) : 88;
  const y =
    t < launch ? 83 - rise(t, 108, 172) : 83 - rise(launch, 108, 172) - rise(elapsed, on ? 105 : 0, 172);
  ledge(c, 99, 6, 24);
  ledge(c, 0, 83, 160);
  jumpSignal(c, t < 0.1 || (t >= launch && elapsed < 0.1));
  hero(c, monkey(1, "base", "runner"), x, Math.min(83, y), 2, on && t >= launch);
}
