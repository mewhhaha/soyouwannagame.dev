import { W, H, rect, type Ctx } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

export default function additiveBlending(c: Ctx, s: DemoState) {
  const on = flag(s, "on");
  rect(c, 0, 0, W, H, "#14152f");
  c.globalCompositeOperation = on ? "lighter" : "source-over";
  (
    [
      ["255,93,108", 0],
      ["62,213,152", 2.09],
      ["111,168,255", 4.19],
    ] as const
  ).forEach(([rgb, ph]) => {
    const r = 15 + Math.sin(s.t * 0.9) * 9,
      x = 80 + Math.cos(s.t * 0.8 + ph) * r * 1.3,
      y = 50 + Math.sin(s.t * 0.8 + ph) * r;
    const g = c.createRadialGradient(x, y, 0, x, y, 30);
    g.addColorStop(0, `rgba(${rgb},1)`);
    g.addColorStop(0.55, `rgba(${rgb},.85)`);
    g.addColorStop(1, `rgba(${rgb},0)`);
    c.fillStyle = g;
    c.fillRect(0, 0, W, H);
  });
  c.globalCompositeOperation = "source-over";
}
