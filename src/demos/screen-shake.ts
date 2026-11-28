import { GY, C, monkey, rect, drawWorld, type Ctx } from "../engine/engine";
import { hero, SKY, view } from "../engine/scene";
import { num, type DemoState } from "../engine/runner";

export default function screenShake(c: Ctx, s: DemoState) {
  const k = num(s, "strength", 4),
    tl = s.t % 1.6,
    air = 0.8;
  const h = tl < air ? 46 * 4 * (tl / air) * (1 - tl / air) : 0;
  const amp = tl >= air ? k * Math.exp(-(tl - air) * 6) : 0;
  c.save();
  c.translate(Math.round(Math.sin(s.t * 91) * amp), Math.round(Math.cos(s.t * 73) * amp));
  view(c, 130, -10, () => {
    rect(c, 120, -10, 180, 10, SKY);
    drawWorld(c);
    hero(c, monkey(0, "base", "director"), 210, GY - h, 3);
    if (tl >= air && tl < air + 0.3) {
      const d = (tl - air) * 60;
      rect(c, 190 - d, GY - 3, 4, 3, C.white);
      rect(c, 226 + d, GY - 3, 4, 3, C.white);
    }
  });
  c.restore();
}
