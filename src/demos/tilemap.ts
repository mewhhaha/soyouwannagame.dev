import { W, H, C, rect, box, type Ctx } from "../engine/engine";
import { MY, CELLS, drawMap, gridLines } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function tilemap(c: Ctx, s: DemoState) {
  const total = CELLS.length,
    n = Math.min(total, Math.floor((s.t % (total / 14 + 2.5)) * 14));
  rect(c, 0, 0, W, H, "#353a85");
  gridLines(c, 0.6);
  drawMap(c, n);
  if (n < total) {
    const [i, j] = CELLS[n];
    box(c, i * 8 - 1, MY + j * 8 - 1, 10, 10, C.mag);
  }
}
