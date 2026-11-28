import { C, clamp, ease, rect, ell, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function easing(c: Ctx, s: DemoState) {
  const u = clamp((s.t % 2.6) / 1.9);
  (
    [
      [ease.linear, C.sun],
      [ease.inOut, C.moss],
      [ease.back, C.sky],
    ] as const
  ).forEach(([f, col], i) => {
    const y = 20 + i * 30;
    rect(c, 6, y - 10, 26, 20, C.bg2);
    for (let k = 0; k <= 24; k++) rect(c, 7 + k, y + 7 - f(k / 24) * 13, 1, 1, C.white);
    rect(c, 7 + u * 24, y - 10, 1, 20, C.mag);
    rect(c, 44, y, 106, 1, C.line);
    ell(c, 46 + f(u) * 96, y, 5, 5, col);
  });
}
