import { clamp, line, type Ctx } from "../engine/engine";
import { tiles, courier, cabinet, key, mint, pink } from "../engine/topdown";
import { flag, type DemoState } from "../engine/runner";

export default function lineOfSight(c: Ctx, s: DemoState) {
  const eyeX = 22,
    eyeY = 50,
    targetX = 140;
  const targetY = s.hover ? clamp(s.py, 6, 94) : 50 + 42 * Math.sin(s.t);
  const hasWall = flag(s, "wall");
  // Clip the sight segment to the cabinet's x and y intervals. The first
  // shared parameter is the point where the segment enters the cabinet.
  const dx = targetX - eyeX,
    dy = targetY - eyeY;
  const a = dy === 0 ? -Infinity : (42 - eyeY) / dy,
    b = dy === 0 ? Infinity : (58 - eyeY) / dy;
  const enter = Math.max((73 - eyeX) / dx, Math.min(a, b)),
    exit = Math.min((86 - eyeX) / dx, Math.max(a, b));
  const blocked = hasWall && enter <= exit;
  tiles(c);
  if (hasWall) cabinet(c, 73, 42, 13, 16);
  const fraction = blocked ? enter : 1;
  line(c, eyeX, eyeY, eyeX + dx * fraction, eyeY + dy * fraction, blocked ? pink : mint);
  if (blocked) line(c, eyeX + dx * fraction, eyeY + dy * fraction, targetX, targetY, "#8995a3", [1, 3]);
  courier(c, eyeX, eyeY, 0, Math.atan2(dy, dx));
  key(c, targetX, targetY, !blocked);
}
