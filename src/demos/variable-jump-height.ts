import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { jumpSignal, ledge, rise } from "../engine/platform";
import { num, type DemoState } from "../engine/runner";

export default function variableJumpHeight(c: Ctx, s: DemoState) {
  const t = s.t % 2,
    release = num(s, "hold", 180) / 1000;
  const speed = 145,
    gravity = 205;
  const cutSpeed = Math.min(speed - gravity * release, 36);
  const height =
    t <= release
      ? rise(t, speed, gravity)
      : rise(release, speed, gravity) + rise(t - release, cutSpeed, gravity);
  ledge(c, 0, 83, 160);
  jumpSignal(c, t < release);
  hero(c, monkey(1, "base", "runner"), 28 + t * 49, 83 - Math.max(0, height));
}
