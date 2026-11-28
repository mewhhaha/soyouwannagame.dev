import { type Ctx } from "../engine/engine";
import { castShadows, litFloor, blocks, lamp, type Box } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function shadowCasting(c: Ctx, s: DemoState) {
  const B: Box[] = [
    [38, 22, 18, 18],
    [100, 16, 14, 28],
    [66, 62, 30, 12],
    [24, 64, 12, 12],
    [126, 62, 14, 14],
  ];
  litFloor(c, s.px, s.py);
  castShadows(c, B, s.px, s.py);
  blocks(c, B);
  lamp(c, s.px, s.py);
}
