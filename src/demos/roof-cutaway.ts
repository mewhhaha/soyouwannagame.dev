import { rect, line, type Ctx } from "../engine/engine";
import { tiles, cabinet, courier, pink } from "../engine/topdown";
import { flag, type DemoState } from "../engine/runner";

export default function roofCutaway(c: Ctx, s: DemoState) {
  const x = s.hover ? s.px : 75 + 59 * Math.sin(s.t * 0.85),
    y = 55;
  const inside = x >= 52 && x <= 126;
  tiles(c);
  rect(c, 52, 23, 74, 52, "#65475b");
  rect(c, 67, 43, 39, 23, "#956776");
  cabinet(c, 99, 26, 19, 10);
  courier(c, x, y, 0, 0, Math.sin(s.t * 9) * 2);
  if (!inside || !flag(s, "cut")) {
    rect(c, 52, 23, 74, 52, "#53415a");
    for (let row = 0; row < 6; row++) {
      const ry = 24 + row * 8;
      line(c, 53, ry, 124, ry, pink);
      for (let rx = 59 + (row % 2) * 8; rx < 125; rx += 16) line(c, rx, ry, rx, ry + 6, "#94627a");
    }
  }
}
