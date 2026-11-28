import { W, H, C, rect, line, ell, tree, type Ctx } from "../engine/engine";
import { walk, hero } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

export default function ySort(c: Ctx, s: DemoState) {
  const on = flag(s, "on");
  rect(c, 0, 0, W, H, "#2f7d62");
  for (let i = 0; i < 24; i++) rect(c, (i * 37) % W, (i * 53) % H, 2, 1, C.moss);
  const x = s.hover ? s.px : 80 + Math.cos(s.t) * 34,
    y = s.hover ? s.py + 12 : 60 + Math.sin(s.t) * 18;
  const T = () => {
    ell(c, 80, 60, 12, 4, "rgba(14,15,38,.35)");
    tree(c, 80, 60, 2);
  };
  const K = () => {
    ell(c, x, y, 9, 3, "rgba(14,15,38,.35)");
    hero(c, walk(s.t), x, y, 2, Math.sin(s.t) > 0);
  };
  if (on && y < 60) {
    K();
    T();
  } else {
    T();
    K();
  }
  if (on) {
    line(c, 60, 60.5, 100, 60.5, C.mag, [2, 2]);
    rect(c, x - 3, y, 7, 1, C.mag);
  }
}
