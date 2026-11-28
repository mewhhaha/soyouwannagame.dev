import { W, H, GY, C, rect, ground, type Ctx } from "../engine/engine";
import { buf, walk, hero } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function bloom(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    L = [26, 80, 134];
  rect(c, 0, 0, W, H, "#14152f");
  for (let i = 0; i < 16; i++) rect(c, (i * 47) % W, (i * 29) % 56, 1, 1, C.white);
  ground(c);
  const glow = (x: Ctx) => {
    L.forEach((lx, i) => {
      rect(x, lx - 3, 34, 7, 8, i === 1 ? C.mag : C.sun);
    });
    rect(x, 118, 10, 8, 8, C.white);
  };
  if (on) {
    const b = buf(s, "b", 40, 25);
    b.x.setTransform(1, 0, 0, 1, 0, 0);
    b.x.clearRect(0, 0, 40, 25);
    b.x.setTransform(0.25, 0, 0, 0.25, 0, 0);
    glow(b.x);
    c.save();
    c.imageSmoothingEnabled = true;
    c.imageSmoothingQuality = "high";
    c.globalCompositeOperation = "lighter";
    c.globalAlpha = 0.85 + Math.sin(s.t * 5) * 0.1;
    c.drawImage(b.cv, -6, -6, W + 12, H + 12);
    c.drawImage(b.cv, -18, -14, W + 36, H + 28);
    c.restore();
  }
  L.forEach((lx) => {
    rect(c, lx, 42, 1, GY - 42, C.stone2);
  });
  glow(c);
  hero(c, walk(s.t), 54, GY, 2);
}
