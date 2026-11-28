import { W, C, pingpong, rect, box, WORLD, TREES, drawWorld, type Ctx } from "../engine/engine";
import { walk, hero, SKY, camClamp } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function culling(c: Ctx, s: DemoState) {
  const k = W / WORLD,
    cam = s.hover ? camClamp(s.px / k - 80) : (WORLD - W) * pingpong(s.t * 0.22);
  const seen = (x: number) => x > cam - 8 && x < cam + W + 8;
  c.save();
  c.translate(0, 14);
  c.scale(k, k);
  rect(c, 0, 0, WORLD, 150, "#2a2d60");
  rect(c, cam, 0, W, 150, SKY);
  drawWorld(c, 110, seen);
  hero(c, walk(s.t, "base", "director"), cam + 80, 110, 2);
  c.restore();
  box(c, cam * k, 14, W * k, 150 * k, C.mag);
  TREES.forEach((x, i) => rect(c, 50 + i * 9, 84, 6, 6, seen(x) ? C.moss : C.line));
}
