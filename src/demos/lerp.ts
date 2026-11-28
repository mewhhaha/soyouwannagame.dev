import { C, clamp, lerp, pingpong, ease, monkey, rect, line, ring, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function lerpDemo(c: Ctx, s: DemoState) {
  const A = [24, 62],
    B = [136, 30],
    t = s.hover ? clamp((s.px - 24) / 112) : ease.inOut(pingpong(s.t * 0.45));
  line(c, A[0], A[1], B[0], B[1], C.line, [3, 3]);
  ring(c, A[0], A[1], 5, C.sky);
  ring(c, B[0], B[1], 5, C.sky);
  spr(c, monkey(0, "base", "runner"), lerp(A[0], B[0], t) - 12, lerp(A[1], B[1], t) - 12, { scale: 2 });
  rect(c, 24, 87, 112, 2, C.line);
  rect(c, 24, 87, 112 * t, 2, C.mag);
  rect(c, 22 + 112 * t, 83, 4, 10, C.mag);
}
