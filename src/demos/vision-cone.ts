import { rect, type Ctx } from "../engine/engine";
import { cabinet, courier, tiles } from "../engine/topdown";
import { num, type DemoState } from "../engine/runner";

function room(c: Ctx) {
  tiles(c);
  cabinet(c, 23, 20, 20, 12);
  cabinet(c, 94, 32, 18, 10);
  cabinet(c, 78, 74, 23, 12);
}

export default function visionCone(c: Ctx, s: DemoState) {
  const x = 55,
    y = 52;
  const aim = s.hover ? Math.atan2(s.py - y, s.px - x) : Math.sin(s.t * 0.9) * 0.85;
  const width = (num(s, "width", 66) * Math.PI) / 180;

  // Base scene: the room stays readable in every direction.
  room(c);
  rect(c, 0, 0, 160, 100, "rgba(10,12,28,0.42)");

  // Full scene: the cone masks individual pixels, including actors crossing its edge.
  c.save();
  c.beginPath();
  c.moveTo(x, y);
  c.arc(x, y, 68, aim - width / 2, aim + width / 2);
  c.closePath();
  c.clip();
  room(c);
  const phase = s.t * 0.65;
  const facing = Math.atan2(24 * Math.cos(phase), -12 * Math.sin(phase));
  courier(c, 92 + 12 * Math.cos(phase), 52 + 24 * Math.sin(phase), facing, facing, Math.sin(s.t * 7));
  c.restore();

  courier(c, x, y, aim, aim);
}
