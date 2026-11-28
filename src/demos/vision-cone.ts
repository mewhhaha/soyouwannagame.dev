import { type Ctx, type Pt } from "../engine/engine";
import { courier, key, lightCone, tiles } from "../engine/topdown";
import { num, type DemoState } from "../engine/runner";

const keys: Pt[] = [
  [89, 28],
  [105, 51],
  [86, 76],
  [132, 52],
  [33, 38],
];
export default function visionCone(c: Ctx, s: DemoState) {
  const x = 55,
    y = 52,
    reach = 63;
  const aim = s.hover ? Math.atan2(s.py - y, s.px - x) : Math.sin(s.t * 0.9) * 0.85;
  const width = (num(s, "width", 66) * Math.PI) / 180;
  tiles(c);
  lightCone(c, x, y, aim, width, reach);
  for (const [kx, ky] of keys) {
    const dx = kx - x,
      dy = ky - y,
      distance = Math.hypot(dx, dy);
    const forward = dx * Math.cos(aim) + dy * Math.sin(aim);
    const seen = distance <= reach && forward >= distance * Math.cos(width / 2);
    key(c, kx, ky, seen);
  }
  courier(c, x, y, aim, aim);
}
