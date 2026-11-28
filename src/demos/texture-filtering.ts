import { C, critter, line, spr, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function textureFiltering(c: Ctx, s: DemoState) {
  const f = Math.floor(s.t * 3) % 4;
  spr(c, critter(f), 10, 20, { scale: 5 });
  c.imageSmoothingEnabled = true;
  c.imageSmoothingQuality = "high";
  spr(c, critter(f), 90, 20, { scale: 5 });
  c.imageSmoothingEnabled = false;
  line(c, 80.5, 8, 80.5, 92, C.line, [2, 2]);
}
