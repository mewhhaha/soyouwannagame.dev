import { C, clamp, lerp, ease, rect, type Ctx } from "../engine/engine";
import { mix } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function tween(c: Ctx, s: DemoState) {
  const raw = clamp((s.t % 3.2) / 2.2),
    u = ease.inOut(raw);
  const sq = (x: number, y: number, sz: number, rot: number, col: string, stroke = false) => {
    c.save();
    c.translate(x, y);
    c.rotate(rot);
    if (stroke) {
      c.strokeStyle = col;
      c.setLineDash([2, 2]);
      c.strokeRect(-sz / 2, -sz / 2, sz, sz);
      c.setLineDash([]);
    } else {
      c.fillStyle = col;
      c.fillRect(-sz / 2, -sz / 2, sz, sz);
    }
    c.restore();
  };
  sq(28, 58, 12, 0, C.line, true);
  sq(124, 36, 30, Math.PI / 2, C.line, true);
  sq(
    lerp(28, 124, u),
    lerp(58, 36, u),
    lerp(12, 30, u),
    (u * Math.PI) / 2,
    mix([111, 168, 255], [255, 212, 71], u),
  );
  rect(c, 24, 88, 112, 1, C.line);
  rect(c, 22, 85, 4, 7, C.white);
  rect(c, 134, 85, 4, 7, C.white);
  rect(c, 23 + raw * 112, 83, 2, 11, C.mag);
}
