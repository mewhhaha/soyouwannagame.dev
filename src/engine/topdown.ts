import { backdrop, courierBoot, courierTrouser, prop } from "./art";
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

export function courierLeg(c: Ctx, hipY: number, heelX: number, heelY: number, toeAngle: number, lift: number) {
  const hipX = -1.35;
  const kneeX = hipX + (heelX - hipX) * 0.34 + 1.15 * lift;
  const kneeY = hipY + (heelY - hipY) * 0.62;
  c.save();
  c.translate(kneeX, kneeY);
  c.rotate(Math.atan2(heelY - kneeY, heelX - kneeX));
  courierTrouser(c, Math.hypot(heelX - kneeX, heelY - kneeY), true);
  c.restore();
  c.save();
  c.translate(hipX, hipY);
  c.rotate(Math.atan2(kneeY - hipY, kneeX - hipX));
  courierTrouser(c, Math.hypot(kneeX - hipX, kneeY - hipY), false);
  c.restore();
  c.save();
  c.translate(heelX, heelY);
  c.rotate(toeAngle);
  courierBoot(c, lift);
  c.restore();
}

export function cabinet(c: Ctx, x: number, y: number, w: number, h: number) {
  prop(c, "chest", x, y, w, h);
}
