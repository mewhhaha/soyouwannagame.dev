import { backdrop, prop } from "./art";
// Overhead drawings use radians measured clockwise from the right edge of the stage.
import { rect, ring, type Ctx } from "./engine";

export const plum = "#36243e",
  floor = "#2b3544",
  grid = "#374858";
export const mint = "#8ae2cf",
  pink = "#ff769d",
  gold = "#ffda83";

export function tiles(c: Ctx, width = 160, height = 100) {
  backdrop(c, "slate", 0, 0, width, height);
}

export function lightCone(c: Ctx, x: number, y: number, angle: number, spread: number, radius: number) {
  c.beginPath();
  c.moveTo(x, y);
  c.arc(x, y, radius, angle - spread / 2, angle + spread / 2);
  c.closePath();
  c.fillStyle = "rgba(161,249,221,0.31)";
  c.fill();
  c.strokeStyle = "#b8ffe1";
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
  prop(c, "courier", -6, -6, 18, 12);
  c.restore();
}

export function cabinet(c: Ctx, x: number, y: number, w: number, h: number) {
  prop(c, "chest", x, y, w, h);
}
