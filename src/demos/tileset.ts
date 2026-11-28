import { W, H, C, rect, box, spr, tile, type Ctx } from "../engine/engine";
import { KINDS, MY, CELLS, drawMap } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function tileset(c: Ctx, s: DemoState) {
  const k = Math.floor(s.t / 1.3) % 4;
  rect(c, 0, 0, W, H, "#5d6fd6");
  drawMap(c, Infinity, (kind) => (kind === KINDS[k] ? 1 : 0.3));
  CELLS.forEach(([i, j, kind]) => {
    if (kind === KINDS[k]) box(c, i * 8, MY + j * 8, 8, 8, C.mag);
  });
  rect(c, 4, 4, 84, 24, C.ink);
  KINDS.forEach((kind, i) => {
    spr(c, tile(kind), 8 + i * 20, 8, { scale: 2 });
    if (i === k) box(c, 7 + i * 20, 7, 18, 18, C.mag);
  });
}
