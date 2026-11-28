import { C, clamp, rect, ring, cross, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

type Particle = { x: number; y: number; vx: number; vy: number; life: number };

export default function particles(c: Ctx, s: DemoState) {
  const p: Particle[] = (s.m.p ||= []),
    ex = s.hover ? s.px : 80 + Math.sin(s.t) * 30,
    ey = s.hover ? s.py : 66;
  const step = (dt: number) => {
    for (let i = 0; i < 3; i++)
      p.push({ x: ex, y: ey, vx: Math.random() * 60 - 30, vy: -50 - Math.random() * 50, life: 1 });
    for (const q of p) {
      q.vy += 170 * dt;
      q.x += q.vx * dt;
      q.y += q.vy * dt;
      q.life -= dt * 0.9;
    }
    for (let i = p.length - 1; i >= 0; i--) if (p[i].life <= 0) p.splice(i, 1);
  };
  if (s.dt) step(s.dt);
  else if (!p.length) for (let i = 0; i < 40; i++) step(0.03);
  for (const q of p) {
    c.globalAlpha = clamp(q.life * 1.5);
    rect(c, q.x, q.y, 2, 2, q.life > 0.65 ? C.white : q.life > 0.35 ? C.sun : C.mag);
  }
  c.globalAlpha = 1;
  ring(c, ex, ey, 5, C.line, [2, 2]);
  cross(c, Math.round(ex), Math.round(ey), C.white, 2);
}
