import { GY, C, rect, drawWorld, type Ctx } from "../engine/engine";
import { walk, hero, view, camClamp } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function deadZone(c: Ctx, s: DemoState) {
  const m = s.m,
    x = 210 + Math.sin(s.t * 0.9) * 70 + Math.sin(s.t * 0.37) * 60,
    L = 52,
    R = 108;
  m.cam ??= x - 80;
  if (x - m.cam < L) m.cam = x - L;
  if (x - m.cam > R) m.cam = x - R;
  const flip = Math.cos(s.t * 0.9) * 63 + Math.cos(s.t * 0.37) * 22 < 0;
  view(c, camClamp(m.cam), 0, () => {
    drawWorld(c);
    hero(c, walk(s.t, "base", "director"), x, GY, 2, flip);
  });
  const edge = x - m.cam <= L + 0.5 || x - m.cam >= R - 0.5;
  c.globalAlpha = 0.18;
  rect(c, L, 36, R - L, GY - 36, edge ? C.mag : C.white);
  c.globalAlpha = 1;
  c.strokeStyle = C.mag;
  c.setLineDash([3, 2]);
  c.strokeRect(L + 0.5, 36.5, R - L - 1, GY - 37);
  c.setLineDash([]);
}
