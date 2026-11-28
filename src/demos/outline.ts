import { critter, spr, tile, type Ctx } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

export default function outline(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    f = Math.floor(s.t * 6) % 4;
  for (let j = 0; j < 7; j++)
    for (let i = 0; i < 10; i++)
      spr(c, tile((i * 7 + j * 3) % 5 ? "grass" : "dirt"), i * 16, j * 16 - 6, { scale: 2 });
  const x = (s.hover ? s.px : 80 + Math.sin(s.t * 0.8) * 36) - 24,
    y = (s.hover ? s.py : 50) - 24;
  if (on)
    for (const [dx, dy] of [
      [-4, 0],
      [4, 0],
      [0, -4],
      [0, 4],
    ])
      spr(c, critter(f, "white"), x + dx, y + dy, { scale: 4 });
  spr(c, critter(f, "moss"), x, y, { scale: 4 });
}
