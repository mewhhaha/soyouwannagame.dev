import { C, monkey, rect, box, poly, ground, type Ctx } from "../engine/engine";
import { hero, hitRect, type Box } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function hitbox(c: Ctx, s: DemoState) {
  const tl = s.t % 1.5,
    atk = tl > 0.55 && tl < 0.85,
    lunge = atk ? 6 : 0;
  ground(c, 70);
  const hurtA: Box = [22 + lunge, 46, 30, 34],
    hurtB: Box = [102, 46, 30, 34],
    hit: Box = [56 + lunge, 54, 50, 14];
  const struck = atk && hitRect(hit, hurtB);
  hero(c, monkey(atk ? 1 : 0, "base", "knight"), 37 + lunge, 82, 3);
  hero(c, monkey(0, struck ? "white" : "rose", "knight"), 117 + (struck ? 3 : 0), 82, 3, true);
  if (atk) {
    poly(
      c,
      [
        [58 + lunge, 50],
        [100 + lunge, 60],
        [58 + lunge, 72],
        [72 + lunge, 60],
      ],
      C.white,
    );
    c.globalAlpha = 0.4;
    rect(c, ...hit, C.red);
    c.globalAlpha = 1;
    box(c, ...hit, C.red);
  }
  box(c, ...hurtA, C.moss);
  box(c, hurtB[0] + (struck ? 3 : 0), hurtB[1], hurtB[2], hurtB[3], C.moss);
}
