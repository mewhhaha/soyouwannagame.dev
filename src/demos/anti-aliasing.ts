import { W, H, C, rect, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function antiAliasing(c: Ctx, s: DemoState) {
  const S = 5,
    r = 6 + Math.sin(s.t * 0.9) * 1.6,
    cx = 8 + Math.cos(s.t * 0.5) * 0.8,
    cy = 10;
  for (let half = 0; half < 2; half++)
    for (let j = 0; j < 20; j++)
      for (let i = 0; i < 16; i++) {
        let n = 0;
        for (let a = 0; a < 4; a++)
          for (let b2 = 0; b2 < 4; b2++)
            if (Math.hypot(i + (a + 0.5) / 4 - cx, j + (b2 + 0.5) / 4 - cy) < r) n++;
        const cov = half ? n / 16 : Math.hypot(i + 0.5 - cx, j + 0.5 - cy) < r ? 1 : 0;
        if (cov) {
          c.globalAlpha = cov;
          rect(c, half * 80 + i * S, j * S, S, S, C.white);
        }
      }
  c.globalAlpha = 0.25;
  for (let i = 0; i <= 32; i++) rect(c, i * S, 0, 1, H, C.line);
  for (let j = 0; j <= 20; j++) rect(c, 0, j * S, W, 1, C.line);
  c.globalAlpha = 1;
  rect(c, 79, 0, 2, H, C.mag);
}
