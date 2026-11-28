import { C, rect, type Ctx } from "../engine/engine";
import { MY, litScene, darkness } from "../engine/scene";
import { num, type DemoState } from "../engine/runner";

export default function ambientLight(c: Ctx, s: DemoState) {
  const a = num(s, "ambient", 0.3);
  litScene(c, s);
  rect(c, 103, MY + 14, 2, 10, C.dirt2);
  rect(c, 102, MY + 10, 4, 4, C.sun);
  darkness(c, s, 0.95 * (1 - a), [[104, MY + 12, 30 + Math.sin(s.t * 11) * 1.5]]);
}
