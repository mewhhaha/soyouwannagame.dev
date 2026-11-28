import { GY, C, monkey, cross, ground, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function hitStop(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    tl = s.t % 2.4,
    F = 0.22,
    frozen = on && tl >= 1 && tl < 1 + F;
  const te = on ? (tl < 1 ? tl : tl < 1 + F ? 1 : tl - F) : tl,
    a = Math.max(0, te - 1);
  ground(c);
  const ax = te < 1 ? 20 + 54 * te ** 3 : Math.max(58, 74 - a * 40);
  hero(c, monkey(te < 1 ? 1 : 0, frozen ? "white" : "base", "knight"), ax, GY, 2);
  hero(
    c,
    monkey(0, frozen ? "white" : "rose", "knight"),
    98 + a * 110,
    GY - Math.max(0, 70 * a - 120 * a * a),
    2,
    true,
    { rot: 0 },
  );
  if (frozen) {
    cross(c, 86, GY - 12, C.mag, 9);
    cross(c, 86, GY - 12, C.white, 5);
  }
}
