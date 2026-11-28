import { GY, C, rect, box, ring, ground, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function trigger(c: Ctx, s: DemoState) {
  const x = s.hover ? s.px : 80 + Math.sin(s.t * 0.9) * 68,
    inside = x > 58 && x < 104;
  ground(c);
  c.globalAlpha = inside ? 0.3 : 0.1;
  rect(c, 58, 34, 46, GY - 34, C.moss);
  c.globalAlpha = 1;
  c.strokeStyle = C.moss;
  c.setLineDash([3, 2]);
  c.strokeRect(58.5, 34.5, 45, GY - 35);
  c.setLineDash([]);
  rect(c, 134, 40, 2, GY - 40, C.stone2);
  rect(c, 130, 30, 10, 10, inside ? C.sun : C.line);
  box(c, 130, 30, 10, 10, C.ink);
  if (inside) ring(c, 135, 35, 10 + Math.sin(s.t * 8), C.sun, [2, 2]);
  hero(c, walk(s.t, "base", "knight"), x, GY, 2, !s.hover && Math.cos(s.t * 0.9) < 0);
}
