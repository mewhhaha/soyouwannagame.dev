import { line, rect, ring, type Ctx } from "../engine/engine";
import { tiles, lightCone, courier, pink, mint } from "../engine/topdown";
import { flag, type DemoState } from "../engine/runner";

export default function independentUpperBody(c: Ctx, s: DemoState) {
  const x = 80 + 44 * Math.sin(s.t),
    y = 65;
  const walking = Math.cos(s.t) >= 0 ? 0 : Math.PI;
  const tx = s.hover ? s.px : 84,
    ty = s.hover ? s.py : 19;
  const facing = flag(s, "split") ? Math.atan2(ty - y, tx - x) : walking;
  tiles(c);
  line(c, 24, y + 9, 136, y + 9, mint, [2, 4]);
  const lastStep = Math.floor(s.t * 6);
  for (let step = Math.max(0, lastStep - 5); step < lastStep; step++) {
    const footX = 80 + 44 * Math.sin(step / 6);
    rect(c, footX, y + (step % 2 ? 6 : -6), 4, 2, "#648583");
  }
  ring(c, tx, ty, 4, pink);
  lightCone(c, x, y, facing, 0.38, 41);
  c.save();
  c.translate(x, y);
  c.scale(1.6, 1.6);
  courier(c, 0, 0, walking, facing, Math.sin(s.t * 12) * 3);
  c.restore();
}
