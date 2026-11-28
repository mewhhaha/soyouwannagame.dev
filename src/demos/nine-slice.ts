import { C, canvasOf, ctxOf, lerp, line, type Ctx, type Img } from "../engine/engine";
import { flag, type DemoState } from "../engine/runner";

let panelImg: Img | undefined;
/** An 18 × 18 panel: dark border, rounded corners, a stud in each corner. */
function panel(): Img {
  if (panelImg) return panelImg;
  const cv = canvasOf(18, 18),
    x = ctxOf(cv);
  x.fillStyle = C.ink;
  x.fillRect(0, 0, 18, 18);
  for (const [a, b] of [
    [0, 0],
    [16, 0],
    [0, 16],
    [16, 16],
  ])
    x.clearRect(a, b, 2, 2);
  x.fillStyle = "#dfe4ff";
  x.fillRect(2, 2, 14, 14);
  x.fillStyle = C.ink;
  for (const [a, b] of [
    [2, 2],
    [14, 2],
    [2, 14],
    [14, 14],
  ])
    x.fillRect(a, b, 2, 2);
  x.fillStyle = C.mag;
  for (const [a, b] of [
    [4, 4],
    [11, 4],
    [4, 11],
    [11, 11],
  ])
    x.fillRect(a, b, 3, 3);
  return (panelImg = cv);
}
/** Draw img into a w × h box: corners stay, edges stretch one way, the middle stretches both. */
function nine(c: Ctx, img: Img, x: number, y: number, w: number, h: number, b = 7) {
  const S = img.width,
    m = S - 2 * b;
  const xs = [
    [0, b, x, b],
    [b, m, x + b, w - 2 * b],
    [S - b, b, x + w - b, b],
  ];
  const ys = [
    [0, b, y, b],
    [b, m, y + b, h - 2 * b],
    [S - b, b, y + h - b, b],
  ];
  for (const [sx, sw, dx, dw] of xs)
    for (const [sy, sh, dy, dh] of ys) c.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh);
}

export default function nineSlice(c: Ctx, s: DemoState) {
  const on = flag(s, "on");
  const w = Math.round(lerp(26, 120, (Math.sin(s.t * 1.1) + 1) / 2)),
    h = Math.round(lerp(24, 70, (Math.cos(s.t * 0.8) + 1) / 2));
  const x = 80 - (w >> 1),
    y = 50 - (h >> 1);
  if (on) {
    nine(c, panel(), x, y, w, h);
    for (const gx of [x + 7, x + w - 7]) line(c, gx + 0.5, y - 5, gx + 0.5, y + h + 5, C.mag, [2, 2]);
    for (const gy of [y + 7, y + h - 7]) line(c, x - 5, gy + 0.5, x + w + 5, gy + 0.5, C.mag, [2, 2]);
  } else c.drawImage(panel(), x, y, w, h);
}
