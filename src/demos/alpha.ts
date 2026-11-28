import { W, H, C, rect, box, checker, tree, type Ctx } from "../engine/engine";
import { walk, hero, MY, drawMap } from "../engine/scene";
import { num, type DemoState } from "../engine/runner";

export default function alpha(c: Ctx, s: DemoState) {
  const a = num(s, "alpha", 0.5);
  rect(c, 0, 0, W, H, "#5d6fd6");
  drawMap(c);
  tree(c, 60, MY + 32, 2);
  const x = s.hover ? s.px : 48 + Math.sin(s.t) * 22;
  hero(c, walk(s.t), x, MY + 40, 3, false, { alpha: a });
  checker(c, 118, 8, 34, 12, 6);
  rect(c, 118, 8, 34, 12, `rgba(255,212,71,${a})`);
  box(c, 118, 8, 34, 12, C.ink);
}
