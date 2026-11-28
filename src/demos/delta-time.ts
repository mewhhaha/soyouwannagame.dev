import { W, C, mod, monkey, rect, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function deltaTime(c: Ctx, s: DemoState) {
  const tt = s.t % 4,
    cyc = Math.floor(s.t / 4),
    slow = tt >= 2;
  const frames = cyc * 144 + Math.floor(slow ? 120 + (tt - 2) * 12 : tt * 60);
  const tq = slow ? cyc * 4 + Math.floor(tt * 12) / 12 : s.t;
  const tri = (v: number) => 126 - Math.abs(mod(v, 252) - 126);
  rect(c, 0, 0, W, 10, C.ink);
  for (let i = 0; i < (slow ? 12 : 60); i++)
    rect(c, 4 + i * (slow ? 12.6 : 2.52), 3, slow ? 9 : 1.6, 4, slow ? C.red : C.moss);
  rect(c, 0, 48, W, 1, C.line);
  rect(c, 0, 90, W, 1, C.line);
  hero(c, monkey(Math.floor(frames / 8) % 4, "rose", "runner"), 16 + tri(frames * 0.55), 48, 2);
  hero(c, monkey(Math.floor(tq * 7.5) % 4, "moss", "runner"), 16 + tri(tq * 33), 90, 2);
}
