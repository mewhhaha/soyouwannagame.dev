import { type Ctx } from "../engine/engine";
import { litScene, darkness } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function pointLight(c: Ctx, s: DemoState) {
  litScene(c, s);
  darkness(c, s, 0.93, [[s.px, s.py, 44 + Math.sin(s.t * 13) * 1.5]]);
}
