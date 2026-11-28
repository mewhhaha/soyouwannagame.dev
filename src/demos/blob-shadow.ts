import { clamp, critter, ell, ground, type Ctx } from "../engine/engine";
import { hero } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function blobShadow(c: Ctx, s: DemoState) {
  ground(c, 62);
  const h = s.hover ? clamp(78 - s.py, 0, 44) : Math.abs(Math.sin(s.t * 2)) * 40,
    k = 1 - h / 70;
  ell(c, 80, 80, 17 * k, 4.5 * k, `rgba(14,15,38,${0.35 + 0.4 * k})`);
  hero(c, critter(0), 80, 81 - h, 3);
}
