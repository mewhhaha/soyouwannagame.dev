// Scenery and input cues for the side-view platformer lessons.
import { C, rect, type Ctx } from "./engine";

export function ledge(c: Ctx, x: number, top: number, width: number, height = 100 - top) {
  rect(c, x, top, width, height, "#28434b");
  rect(c, x, top, width, 3, "#54d0ab");
  for (let i = 4; i < width - 3; i += 10) rect(c, x + i, top + 4, 3, 1, "#41656b");
}

export function jumpSignal(c: Ctx, active: boolean) {
  rect(c, 6, 6, 12, 12, active ? C.mag : C.line);
  rect(c, 11, 9, 2, 6, C.white);
  rect(c, 9, 11, 6, 1, C.white);
}

// Upward displacement from a launch point under constant gravity.
export const rise = (time: number, speed: number, gravity: number) =>
  speed * time - (gravity * time * time) / 2;
