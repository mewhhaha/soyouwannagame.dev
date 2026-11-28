import { W, H, GY, mod, rect, ell, poly, tile, tree, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function parallax(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    sc = s.t * 46,
    f = (k: number) => (on ? k : 1);
  rect(c, 0, 0, W, H, "#353a85");
  for (let k = 0; k < 4; k++) {
    const x = mod(k * 80 - sc * f(0.12), 320) - 80;
    poly(
      c,
      [
        [x, GY],
        [x + 44, 22 + (k % 2) * 12],
        [x + 96, GY],
      ],
      "#454b9c",
    );
  }
  for (let k = 0; k < 5; k++) {
    const x = mod(k * 56 - sc * f(0.4), 280) - 50;
    ell(c, x, GY + 2, 36, 20 + (k % 3) * 4, "#5560c0");
  }
  for (let k = 0; k < 3; k++) tree(c, mod(k * 90 - sc, 270) - 30, GY, 2);
  const o = -mod(sc, 8);
  for (let i = 0; i < 22; i++) {
    c.drawImage(tile("grass"), Math.round(i * 8 + o), GY);
    c.drawImage(tile("dirt"), Math.round(i * 8 + o), GY + 8);
    c.drawImage(tile("dirt"), Math.round(i * 8 + o), GY + 16);
  }
  hero(c, walk(s.t), 60, GY, 2);
}
