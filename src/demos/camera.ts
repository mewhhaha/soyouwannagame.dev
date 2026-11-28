import { W, C, monkey, rect, box, line, WORLD, drawWorld, type Ctx } from "../engine/engine";
import { walk, hero, SKY, view, camClamp } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function camera(c: Ctx, s: DemoState) {
  const wx = WORLD / 2 + Math.sin(s.t * 0.5) * 170,
    flip = Math.cos(s.t * 0.5) < 0,
    cam = camClamp(wx - 80);
  c.save();
  c.translate(10, 6);
  c.scale(1 / 3, 1 / 3);
  rect(c, 0, 0, WORLD, 84, SKY);
  drawWorld(c, 60);
  hero(c, monkey(0, "base", "director"), wx, 60, 3, flip);
  c.restore();
  box(c, 10 + cam / 3, 6, W / 3, 28, C.mag);
  line(c, 10 + cam / 3, 34, 0, 42, C.mag, [2, 2]);
  line(c, 10 + cam / 3 + W / 3, 34, W, 42, C.mag, [2, 2]);
  view(c, cam, 42, () => {
    drawWorld(c, 80);
    hero(c, walk(s.t, "base", "director"), wx, 80, 2, flip);
  });
  box(c, 0, 42, W, 58, C.mag);
}
