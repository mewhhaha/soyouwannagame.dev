import { C, rect, box, type Ctx } from "../engine/engine";
import { hitRect, type Box } from "../engine/scene";
import { type DemoState } from "../engine/runner";

export default function aabb(c: Ctx, s: DemoState) {
  const A: Box = [52, 32, 40, 32],
    B: Box = [Math.round(s.px - 14), Math.round(s.py - 11), 28, 22],
    hit = hitRect(A, B);
  const xo = A[0] < B[0] + B[2] && B[0] < A[0] + A[2],
    yo = A[1] < B[1] + B[3] && B[1] < A[1] + A[3];
  c.globalAlpha = 0.3;
  rect(c, ...A, C.sky);
  rect(c, ...B, C.sun);
  c.globalAlpha = 1;
  if (hit) {
    const x = Math.max(A[0], B[0]),
      y = Math.max(A[1], B[1]);
    rect(c, x, y, Math.min(A[0] + A[2], B[0] + B[2]) - x, Math.min(A[1] + A[3], B[1] + B[3]) - y, C.mag);
  }
  box(c, ...A, C.sky);
  box(c, ...B, C.sun);
  rect(c, A[0], 93, A[2], 2, xo ? C.mag : C.sky);
  rect(c, B[0], 96, B[2], 2, xo ? C.mag : C.sun);
  rect(c, 3, A[1], 2, A[3], yo ? C.mag : C.sky);
  rect(c, 6, B[1], 2, B[3], yo ? C.mag : C.sun);
}
