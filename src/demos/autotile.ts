import { W, H, clamp, rect, tile, type Ctx } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

export default function autotile(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    t = s.t * 0.6;
  rect(c, 0, 0, W, H, "#5d6fd6");
  for (let i = 0; i < 20; i++) {
    let h = 4 + 2 * Math.sin(i * 0.6 + t) + 1.5 * Math.sin(i * 0.23 - t * 0.7);
    if (s.hover) h += Math.max(0, 4 - Math.abs(i - s.px / 8)) * (1 - s.py / H) * 2;
    h = clamp(Math.round(h), 1, 11);
    for (let j = 0; j < h; j++) c.drawImage(tile(on && j === h - 1 ? "grass" : "dirt"), i * 8, H - 8 - j * 8);
  }
}
