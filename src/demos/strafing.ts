import { ell, ring, type Ctx } from "../engine/engine";
import { courier, tiles, lightCone, gold, pink } from "../engine/topdown";
import { flag, type DemoState } from "../engine/runner";

export default function strafing(c: Ctx, s: DemoState) {
  const angle = s.t * 0.8,
    x = 80 + 34 * Math.cos(angle),
    y = 50 + 34 * Math.sin(angle);
  const travel = angle + Math.PI / 2,
    face = flag(s, "lock") ? angle + Math.PI : travel;
  tiles(c);
  ring(c, 80, 50, 34, "#607183", [1, 4]);
  ell(c, 80, 50, 8, 8, "#151622");
  ring(c, 80, 50, 6, pink);
  ell(c, 80, 50, 2, 2, gold);
  lightCone(c, x, y, face, 0.23, 34);
  courier(c, x, y, travel, face, Math.sin(s.t * 12) * 2);
}
