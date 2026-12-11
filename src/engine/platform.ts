import { cliff, type Material, terrainTile } from "./art";
// Scenery and input cues for the side-view platformer lessons.
import { C, poly, rect, type Ctx } from "./engine";

export function ledge(
  c: Ctx,
  x: number,
  top: number,
  width: number,
  height = 100 - top,
  material?: Material,
) {
  c.save();
  c.beginPath();
  c.rect(x, top, width, height);
  c.clip();
  if (material) {
    c.translate(x, top);
    cliff(c, material, width, height);
    c.restore();
    return;
  }
  for (let y = 0; y < height; y += 26) {
    for (let col = 0; col < width; col += 38) {
      c.save();
      const mirrored = col % 76 !== 0;
      c.translate(x + col + (mirrored ? 38 : 0), top + y);
      if (mirrored) c.scale(-1, 1);
      terrainTile(c, y === 0 ? 0 : 1, 0, 0, 38, 26);
      c.restore();
    }
  }
  c.restore();
}

export function jumpSignal(c: Ctx, active: boolean) {
  const y = active ? 6 : 5;
  rect(c, 5, 5, 13, 13, "#192537");
  rect(c, 6, y, 11, 10, active ? "#a73d73" : "#46576e");
  rect(c, 6, y, 11, 1, active ? "#ed94af" : "#9eaab8");
  poly(
    c,
    [
      [8, y + 6],
      [11.5, y + 2],
      [15, y + 6],
    ],
    C.white,
  );
  rect(c, 11, y + 5, 2, 3, C.white);
}

// Upward displacement from a launch point under constant gravity.
export const rise = (time: number, speed: number, gravity: number) =>
  speed * time - (gravity * time * time) / 2;
