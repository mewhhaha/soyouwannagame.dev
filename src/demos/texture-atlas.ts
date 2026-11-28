import { C, critter, box, line, checker, spr, tile, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function textureAtlas(c: Ctx, s: DemoState) {
  const P = [
    [critter(0), 3, 0, 0],
    [critter(1), 2, 36, 0],
    [tile("grass"), 3, 36, 24],
    [tile("stone"), 3, 0, 36],
    [critter(3, "moss"), 1, 60, 0],
    [tile("water"), 1, 60, 12],
    [tile("dirt"), 1, 24, 36],
    [tile("water"), 1, 24, 44],
  ] as const;
  const X = 10,
    Y = 20;
  checker(c, X, Y, 72, 60, 6);
  P.forEach(([img, sc, x, y]) => spr(c, img, X + x, Y + y, { scale: sc }));
  const [img, sc, x, y] = P[Math.floor(s.t / 1.2) % 4],
    sz = img.width * sc;
  box(c, X + x, Y + y, sz, sz, C.mag);
  line(c, X + x + sz, Y + y + sz / 2, 108, 50, C.mag, [2, 2]);
  spr(c, img, 126 - img.width * 2, 50 - img.width * 2, { scale: 4 });
}
