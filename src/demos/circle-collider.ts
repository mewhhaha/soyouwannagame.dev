import { C, rect, line, ell, ring, type Ctx } from "../engine/engine";
import { type DemoState } from "../engine/runner";

export default function circleCollider(c: Ctx, s: DemoState) {
  const ax = 62,
    ay = 50,
    ar = 21,
    br = 13,
    bx = s.px,
    by = s.py,
    d = Math.hypot(bx - ax, by - ay) || 1,
    hit = d < ar + br;
  const ux = (bx - ax) / d,
    uy = (by - ay) / d;
  ell(c, ax, ay, ar, ar, hit ? "rgba(255,43,214,.35)" : "rgba(111,168,255,.3)");
  ell(c, bx, by, br, br, hit ? "rgba(255,43,214,.35)" : "rgba(255,212,71,.3)");
  ring(c, ax, ay, ar, C.sky);
  ring(c, bx, by, br, C.sun);
  line(c, ax, ay, bx, by, C.line, [2, 2]);
  line(c, ax, ay, ax + ux * ar, ay + uy * ar, hit ? C.mag : C.sky);
  line(c, bx, by, bx - ux * br, by - uy * br, hit ? C.mag : C.sun);
  rect(c, ax - 1, ay - 1, 3, 3, C.white);
  rect(c, bx - 1, by - 1, 3, 3, C.white);
}
