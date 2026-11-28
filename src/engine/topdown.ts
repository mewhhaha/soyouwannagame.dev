// Overhead drawings use radians measured clockwise from the right edge of the stage.
import { box, ell, line, rect, ring, type Ctx } from "./engine";

export const plum = "#36243e",
  floor = "#2b3544",
  grid = "#374858";
export const mint = "#8ae2cf",
  pink = "#ff769d",
  gold = "#ffda83";

export function tiles(c: Ctx, width = 160, height = 100) {
  rect(c, 0, 0, width, height, floor);
  for (let x = 0; x < width; x += 16) line(c, x, 0, x, height, grid);
  for (let y = 0; y < height; y += 16) line(c, 0, y, width, y, grid);
}

export function lightCone(c: Ctx, x: number, y: number, angle: number, spread: number, radius: number) {
  c.beginPath();
  c.moveTo(x, y);
  c.arc(x, y, radius, angle - spread / 2, angle + spread / 2);
  c.closePath();
  c.fillStyle = "rgba(217,249,122,0.23)";
  c.fill();
  c.strokeStyle = "#a8c888";
  c.lineWidth = 0.7;
  c.stroke();
}

export function key(c: Ctx, x: number, y: number, lit: boolean) {
  const colour = lit ? gold : "#838d9a";
  ring(c, x - 2, y, 2.4, colour);
  rect(c, x, y - 1, 6, 2, colour);
  rect(c, x + 3, y, 2, 3, colour);
}

// Feet follow travel, while the shoulders, ears and handheld lamp follow facing.
export function courier(c: Ctx, x: number, y: number, travel: number, facing: number, stride = 0) {
  c.save();
  c.translate(x, y);
  c.rotate(travel);
  // The boots project beyond the jacket so their axis stays legible from above.
  for (const side of [-1, 1]) {
    const step = side * stride;
    rect(c, -6 + step, side * 4 - 1, 9, 3, "#2a1e31");
    rect(c, -4 + step, side * 4 - 1, 5, 2, "#c48150");
    rect(c, 1 + step, side * 4 - 1, 3, 2, "#ffdf9b");
  }
  c.rotate(facing - travel);
  ell(c, 0, 0, 4.3, 6.2, "#bd5071");
  rect(c, -2, -4, 3, 8, "#56bcb1");
  ell(c, 0, -4.3, 2, 1.6, "#c0875a");
  ell(c, 0, 4.3, 2, 1.6, "#c0875a");
  ell(c, 0.5, 0, 3.8, 3.6, "#94532f");
  ell(c, 2.7, 0, 2.3, 2.5, "#ffda91");
  rect(c, 3, -1.5, 1, 1, "#392533");
  rect(c, 3, 0.9, 1, 1, "#392533");
  rect(c, 3, 3, 4, 2, "#ffda91");
  rect(c, 6, 3, 4, 2, "#6b5363");
  rect(c, 9, 2, 2, 4, gold);
  c.restore();
}

export function cabinet(c: Ctx, x: number, y: number, w: number, h: number) {
  rect(c, x, y, w, h, "#825b59");
  box(c, x, y, w, h, "#cc9a7b");
  line(c, x + 2, y + h / 2, x + w - 2, y + h / 2, plum);
}
