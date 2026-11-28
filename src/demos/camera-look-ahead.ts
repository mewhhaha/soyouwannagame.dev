import { clamp, line, type Ctx } from "../engine/engine";
import { tiles, cabinet, courier, key, lightCone } from "../engine/topdown";
import { num, type DemoState } from "../engine/runner";

export default function cameraLookAhead(c: Ctx, s: DemoState) {
  // Pointer position sets direction independent of the scrolling world.
  const aim = s.hover ? clamp((s.px - 80) / 50, -1, 1) : Math.sin(s.t * 0.8);
  const offset = aim * num(s, "lead", 30),
    facing = aim >= 0 ? 0 : Math.PI;
  c.save();
  c.translate(-80 - offset, 0);
  tiles(c, 320);
  for (const x of [47, 107, 198, 257]) cabinet(c, x, 22, 18, 13);
  for (const x of [61, 91, 222, 249]) key(c, x, 68, true);
  lightCone(c, 160, 52, facing, 0.55, 43);
  courier(c, 160, 52, 0, facing);
  c.restore();
  line(c, 80, 0, 80, 100, "#91a3b8", [1, 5]);
}
