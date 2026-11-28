import { terrainTile } from "./art";
// Scenery and input cues for the side-view platformer lessons.
import { C, rect, type Ctx } from "./engine";

export function ledge(c: Ctx, x: number, top: number, width: number, height = 100 - top) {
  c.save();
  c.beginPath();
  c.rect(x, top, width, height);
  c.clip();
  for (let y = 0; y < height; y += 26) {
    for (let col = 0; col < width; col += 38) terrainTile(c, y === 0 ? 0 : 1, x + col, top + y, 38, 26);
  }
  c.restore();
}

export function jumpSignal(c: Ctx, active: boolean) {
  rect(c, 6, 6, 12, 12, active ? C.mag : C.line);
  rect(c, 11, 9, 2, 6, C.white);
  rect(c, 9, 11, 6, 1, C.white);
}

// Upward displacement from a launch point under constant gravity.
export const rise = (time: number, speed: number, gravity: number) =>
  speed * time - (gravity * time * time) / 2;
