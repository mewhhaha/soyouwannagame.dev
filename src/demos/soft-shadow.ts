import { C, ell, type Ctx } from "../engine/engine";
import { castShadows, litFloor, blocks, type Box } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function softShadow(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    B: Box[] = [[66, 38, 26, 22]],
    R = 9;
  const lx = s.hover ? s.px : 80 + Math.cos(s.t * 0.8) * 50,
    ly = s.hover ? s.py : 50 + Math.sin(s.t * 0.8) * 30;
  litFloor(c, lx, ly);
  if (on)
    for (let i = 0; i < 14; i++)
      castShadows(c, B, lx + Math.cos(i * 0.449) * R, ly + Math.sin(i * 0.449) * R, "rgba(14,15,38,.13)");
  else castShadows(c, B, lx, ly);
  blocks(c, B);
  ell(c, lx, ly, on ? R : 2, on ? R : 2, C.sun);
}
