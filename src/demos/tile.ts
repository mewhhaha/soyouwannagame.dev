import { W, H, C, clamp, rect, box, checker, spr, tile, type Ctx } from "../engine/engine";
import { MAP, MY, drawMap, gridLines, kindAt } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function tileDemo(c: Ctx, s: DemoState) {
  rect(c, 0, 0, W, H, "#5d6fd6");
  drawMap(c);
  gridLines(c);
  const i = clamp(Math.floor(s.px / 8), 0, 19),
    j = clamp(Math.floor((s.py - MY) / 8), 0, MAP.length - 1);
  const kind = kindAt(i, j);
  box(c, i * 8 - 1, MY + j * 8 - 1, 10, 10, C.mag);
  checker(c, 6, 6, 32, 32, 8);
  if (kind) spr(c, tile(kind), 6, 6, { scale: 4 });
  box(c, 5, 5, 34, 34, C.mag);
}
