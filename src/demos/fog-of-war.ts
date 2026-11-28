import { rect, type Ctx, type Pt } from "../engine/engine";
import { cabinet, courier, tiles } from "../engine/topdown";
import { flag, type DemoState } from "../engine/runner";

const route: Pt[] = [
  [17, 75],
  [50, 75],
  [50, 28],
  [103, 28],
  [103, 66],
  [142, 66],
];
export default function fogOfWar(c: Ctx, s: DemoState) {
  const progress = Math.min(s.t % 6, route.length - 1);
  const leg = Math.min(Math.floor(progress), route.length - 2);
  const a = route[leg],
    b = route[leg + 1],
    u = progress - leg;
  const x = a[0] + u * (b[0] - a[0]),
    y = a[1] + u * (b[1] - a[1]);
  tiles(c);
  cabinet(c, 64, 47, 28, 14);
  cabinet(c, 18, 17, 14, 14);
  // A tile was explored if its centre came within sight of any traversed
  // segment. Reconstructing from the route keeps the scrubber reversible.
  const reach = 21;
  for (let ty = 0; ty < 100; ty += 8)
    for (let tx = 0; tx < 160; tx += 8) {
      const cx = tx + 4,
        cy = ty + 4;
      if (Math.hypot(cx - x, cy - y) <= reach) continue;
      let explored = false;
      if (flag(s, "memory")) {
        for (let i = 0; i <= leg; i++) {
          const start = route[i],
            end = i === leg ? [x, y] : route[i + 1];
          const dx = end[0] - start[0],
            dy = end[1] - start[1];
          const fraction = Math.max(
            0,
            Math.min(1, ((cx - start[0]) * dx + (cy - start[1]) * dy) / (dx * dx + dy * dy || 1)),
          );
          if (Math.hypot(cx - start[0] - fraction * dx, cy - start[1] - fraction * dy) <= reach) {
            explored = true;
            break;
          }
        }
      }
      rect(c, tx, ty, 8, 8, explored ? "rgba(17,22,42,0.58)" : "#10131f");
    }
  const face = Math.atan2(b[1] - a[1], b[0] - a[0]);
  courier(c, x, y, face, face, progress < route.length - 1 ? Math.sin(s.t * 12) * 2 : 0);
}
