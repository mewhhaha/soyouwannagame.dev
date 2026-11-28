import { C, rect, box, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function drawOrder(c: Ctx, s: DemoState) {
  const cols = [C.sun, C.moss, C.sky],
    k = Math.floor(s.t / 1.4) % 3;
  for (let n = 0; n < 3; n++) {
    const i = (n + k) % 3,
      x = 38 + i * 20,
      y = 20 + i * 13;
    rect(c, x + 3, y + 3, 46, 34, "rgba(14,15,38,.5)");
    rect(c, x, y, 46, 34, cols[i]);
    box(c, x, y, 46, 34, C.ink);
    for (let p = 0; p <= n; p++) rect(c, x + 4 + p * 6, y + 4, 4, 4, C.ink);
  }
}
