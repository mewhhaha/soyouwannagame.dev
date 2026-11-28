import { C, monkey, rect, spr, type Pt, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function trail(c: Ctx, s: DemoState) {
  const h: Pt[] = (s.m.h ||= []);
  const pos = (t: number): Pt =>
    s.hover ? [s.px, s.py] : [80 + Math.cos(t * 2) * 54, 50 + Math.sin(t * 3.1) * 30];
  if (s.dt) h.push(pos(s.t));
  else if (!h.length) for (let i = 16; i > 0; i--) h.push(pos(s.t - i * 0.016));
  while (h.length > 16) h.shift();
  h.forEach(([x, y], i) => {
    const k = i / h.length;
    c.globalAlpha = k * 0.7;
    rect(c, x - 2 - k * 3, y - 2 - k * 3, 4 + k * 6, 4 + k * 6, k > 0.6 ? C.sun : C.mag);
  });
  c.globalAlpha = 1;
  const [x, y] = h[h.length - 1];
  spr(c, monkey(0, "base", "runner"), x - 6, y - 6);
}
