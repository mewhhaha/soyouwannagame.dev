import { W, H, C, critter, rect, box, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function dropShadow(c: Ctx, s: DemoState) {
  rect(c, 0, 0, W, H, "#4a50a8");
  const dx = Math.round(s.hover ? (s.px - 80) / 9 : 4 + Math.cos(s.t) * 3),
    dy = Math.round(s.hover ? (s.py - 50) / 7 : 4 + Math.sin(s.t) * 2);
  rect(c, 18 + dx, 34 + dy, 54, 32, "rgba(14,15,38,.5)");
  rect(c, 18, 34, 54, 32, "#dfe4ff");
  box(c, 18, 34, 54, 32, C.ink);
  rect(c, 24, 42, 30, 3, C.ink);
  rect(c, 24, 50, 42, 3, C.stone);
  rect(c, 24, 57, 20, 3, C.stone);
  spr(c, critter(0, "shade"), 94 + dx, 30 + dy, { scale: 4, alpha: 0.5 });
  spr(c, critter(0), 94, 30, { scale: 4 });
}
