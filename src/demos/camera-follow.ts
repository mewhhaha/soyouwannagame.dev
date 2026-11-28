import { GY, C, clamp, lerp, monkey, line, drawWorld, type Ctx } from "../engine/engine";
import { walk, hero, view, camClamp } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function cameraFollow(c: Ctx, s: DemoState) {
  const smooth = flag(s, "smooth"),
    stops = [120, 300, 190, 330, 90];
  const m = s.m,
    target = stops[Math.floor(s.t / 1.7) % stops.length];
  m.x ??= stops[0];
  m.cam ??= m.x - 80;
  const step = clamp(target - m.x, -170 * s.dt, 170 * s.dt);
  m.x += step;
  if (step) m.flip = step < 0;
  m.cam = smooth ? lerp(m.cam, m.x - 80, 1 - Math.exp(-s.dt * 3.5)) : m.x - 80;
  view(c, camClamp(m.cam), 0, () => {
    drawWorld(c);
    hero(c, step ? walk(s.t * 2, "base", "director") : monkey(0, "base", "director"), m.x, GY, 2, m.flip);
  });
  line(c, 80.5, 10, 80.5, GY, C.mag, [2, 2]);
}
