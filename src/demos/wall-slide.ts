import { monkey, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { ledge } from "../engine/platform";
import { flag, type DemoState } from "../engine/runner";

export default function wallSlide(c: Ctx, s: DemoState) {
  const t = s.t % 3.3,
    gravity = 126,
    cap = 24,
    atCap = cap / gravity;
  const distance =
    flag(s, "on") && t > atCap ? (gravity * atCap ** 2) / 2 + cap * (t - atCap) : (gravity * t ** 2) / 2;
  ledge(c, 98, 6, 31);
  ledge(c, 0, 90, 160);
  hero(c, monkey(1, "base", "runner"), 87, Math.min(90, 26 + distance));
}
