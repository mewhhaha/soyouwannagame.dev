import { clamp, critter, ground, type Ctx } from "../engine/engine";
import { hero, lamp } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function castShadow(c: Ctx, s: DemoState) {
  ground(c, 62);
  const lx = s.hover ? s.px : 80 + Math.sin(s.t * 0.7) * 66,
    ly = s.hover ? Math.min(s.py, 52) : 14 + Math.abs(Math.sin(s.t * 0.7)) * 16;
  const fx = 80,
    fy = 70,
    hl = Math.max(10, fy - ly),
    sk = clamp((fx - lx) / hl, -2.2, 2.2),
    len = clamp(26 / hl, 0.25, 0.8);
  c.save();
  c.globalAlpha = 0.55;
  c.transform(3, 0, -3 * sk * len, -3 * len, fx - 18 + 36 * sk * len, fy + 36 * len - 1);
  c.drawImage(critter(0, "shade"), 0, 0);
  c.restore();
  hero(c, critter(0), fx, fy, 3);
  lamp(c, lx, ly);
}
