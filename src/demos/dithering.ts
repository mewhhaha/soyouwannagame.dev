import { W, H, C, rect, type Ctx } from "../engine/engine";
import { buf } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function dithering(c: Ctx, s: DemoState) {
  const b = buf(s, "d");
  if (!s.m.done) {
    const B = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
    for (let y = 0; y < H; y += 2)
      for (let x = 0; x < W; x += 2) {
        const v = x / W,
          bx = x >> 1,
          by = y >> 1;
        const lit = y < 50 ? v > 0.5 : v > (B[(by % 4) * 4 + (bx % 4)] + 0.5) / 16;
        b.x.fillStyle = lit ? C.sun : "#3a2a7a";
        b.x.fillRect(x, y, 2, 2);
      }
    s.m.done = true;
  }
  c.drawImage(b.cv, 0, 0);
  rect(c, 0, 49, W, 2, C.ink);
  const x = Math.round(s.px);
  rect(c, x, 0, 1, H, C.mag);
}
