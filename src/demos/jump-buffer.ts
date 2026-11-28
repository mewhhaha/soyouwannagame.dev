import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { jumpSignal, ledge, rise } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function jumpBuffer(c: Ctx, s: DemoState) {
  const t = s.t % 2.8,
    landing = 1,
    pressed = 0.89;
  const buffered = flag(s, "on") && landing - pressed <= 0.15;
  const y = t < landing ? 22 + 56 * t * t : 78 - (buffered ? Math.max(0, rise(t - landing, 105, 170)) : 0);
  ledge(c, 0, 78, 160);
  jumpSignal(c, t >= pressed && t < pressed + 0.1);
  hero(c, monkey(1, "base", "runner"), 40 + 28 * t, y);
}
