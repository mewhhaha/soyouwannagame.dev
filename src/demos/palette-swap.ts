import { C, rect, box, ground, PALS, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function paletteSwap(c: Ctx, s: DemoState) {
  const pals = ["base", "moss", "sky", "rose"] as const,
    k = Math.floor(s.t / 0.9) % 4;
  ground(c, 62);
  hero(c, walk(s.t, pals[k]), 80, 62, 4);
  pals.forEach((p, i) => {
    const x = 26 + i * 30;
    const { k: ink, y: body, w: belly, p: nose } = PALS[p];
    [ink, body, belly, nose].forEach((col, j) => rect(c, x + j * 6, 76, 6, 8, col));
    box(c, x - 1, 75, 26, 10, i === k ? C.mag : C.line);
  });
}
