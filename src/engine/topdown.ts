import { backdrop, courierFoot, courierTorso, prop } from "./art";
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
  for (const side of [-1, 1]) {
    const step = side * stride;
    c.save();
    c.translate(-0.5 + step, side * 3.7);
    c.rotate(side * 0.10);
    courierFoot(c);
    c.restore();
  }
  c.rotate(facing - travel);
  courierTorso(c);
  c.restore();
}

export function cabinet(c: Ctx, x: number, y: number, w: number, h: number) {
  prop(c, "chest", x, y, w, h);
}
