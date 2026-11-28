import { C, clamp, critter, poly, spr, type Pt, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function isometric(c: Ctx, s: DemoState) {
  const tw = 22,
    th = 11,
    ox = 80,
    oy = 16,
    N = 6;
  const at = (i: number, j: number): Pt => [ox + ((i - j) * tw) / 2, oy + ((i + j) * th) / 2];
  const dia = (x: number, y: number, col: string) =>
    poly(
      c,
      [
        [x, y],
        [x + tw / 2, y + th / 2],
        [x, y + th],
        [x - tw / 2, y + th / 2],
      ],
      col,
    );
  const u = (s.px - ox) / (tw / 2),
    v = (s.py - oy) / (th / 2);
  const hi = clamp(Math.floor((u + v) / 2), 0, N - 1),
    hj = clamp(Math.floor((v - u) / 2), 0, N - 1);
  for (let j = 0; j < N; j++)
    for (let i = 0; i < N; i++) {
      const [x, y] = at(i, j);
      dia(x, y, i === hi && j === hj ? C.mag : (i + j) % 2 ? C.moss : C.leaf);
      if (i === 4 && j === 1) {
        poly(
          c,
          [
            [x - tw / 2, y + th / 2 - 10],
            [x, y + th - 10],
            [x, y + th],
            [x - tw / 2, y + th / 2],
          ],
          C.stone2,
        );
        poly(
          c,
          [
            [x + tw / 2, y + th / 2 - 10],
            [x, y + th - 10],
            [x, y + th],
            [x + tw / 2, y + th / 2],
          ],
          "#55597f",
        );
        dia(x, y - 10, C.stone);
      }
      if (i === hi && j === hj) spr(c, critter(0), x - 6, y + th / 2 - 11);
    }
}
