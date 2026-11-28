import { line, ring, ell, type Ctx } from "../engine/engine";
import { tiles, lightCone, courier, pink, mint } from "../engine/topdown";
import { num, type DemoState } from "../engine/runner";

export default function twinStick(c: Ctx, s: DemoState) {
  const move = (num(s, "move", 0) * Math.PI) / 180;
  const aim = s.hover ? Math.atan2(s.py - 48, s.px - 80) : -Math.PI / 3 + 0.8 * Math.sin(s.t);
  const offset = ((s.t % 3) - 1.5) * 20;
  const x = 80 + offset * Math.cos(move),
    y = 48 + offset * Math.sin(move);
  tiles(c);
  lightCone(c, x, y, aim, 0.5, 30);
  courier(c, x, y, move, aim, Math.sin(s.t * 12) * 2);
  const stick = (cx: number, angle: number, colour: string) => {
    ring(c, cx, 82, 9, colour);
    const hx = cx + 6 * Math.cos(angle),
      hy = 82 + 6 * Math.sin(angle);
    line(c, cx, 82, hx, hy, colour);
    ell(c, hx, hy, 2.5, 2.5, colour);
  };
  stick(18, move, mint);
  stick(142, aim, pink);
}
