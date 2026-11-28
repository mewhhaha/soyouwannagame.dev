import { W, H, C, monkey, rect, box, line, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function raycast(c: Ctx, s: DemoState) {
  const Wl = [
      [70, 8, 10, 36],
      [112, 38, 12, 44],
      [58, 72, 30, 8],
      [140, 6, 8, 30],
    ],
    ox = 22,
    oy = 50;
  const d = Math.hypot(s.px - ox, s.py - oy) || 1,
    ux = (s.px - ox) / d,
    uy = (s.py - oy) / d;
  let k = 0,
    x = ox,
    y = oy;
  for (; k < 240; k += 0.5) {
    x = ox + ux * k;
    y = oy + uy * k;
    if (
      x < 0 ||
      y < 0 ||
      x > W ||
      y > H ||
      Wl.some(([a, b, w, h]) => x >= a && x < a + w && y >= b && y < b + h)
    )
      break;
  }
  for (const [a, b, w, h] of Wl) {
    rect(c, a, b, w, h, C.stone);
    box(c, a, b, w, h, C.ink);
  }
  line(c, x, y, ox + ux * 240, oy + uy * 240, C.line, [2, 3]);
  line(c, ox, oy, x, y, C.white);
  rect(c, x - 2, y - 2, 5, 5, C.mag);
  spr(c, monkey(0, "base", "knight"), ox - 6, oy - 6);
}
