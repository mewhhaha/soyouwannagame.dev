import { W, H, clamp, mod, type Ctx } from "../engine/engine";
import { buf, lamp } from "../engine/scene";
import { flag, type DemoState } from "../engine/runner";

let heightMap: Float32Array | undefined;
/** A brick wall as a height map: 0 in the mortar, rising to 1 across each brick, plus grain. */
function heights() {
  if (heightMap) return heightMap;
  const hm = new Float32Array(W * H);
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const row = Math.floor(y / 16),
        bx = mod(x + (row % 2) * 16, 32),
        by = y % 16;
      const d = Math.min(bx, 31 - bx, by, 15 - by);
      const n = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
      hm[y * W + x] = d < 1 ? 0 : Math.min(1, d / 3) + (n - Math.floor(n)) * 0.12;
    }
  return (heightMap = hm);
}

export default function normalMap(c: Ctx, s: DemoState) {
  const on = flag(s, "on"),
    b = buf(s, "n"),
    hm = heights();
  const img = (s.m.img ||= b.x.createImageData(W, H)),
    d = img.data,
    lx = s.px,
    ly = s.py,
    lz = 22;
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const i = y * W + x,
        h = hm[i];
      let nx = 0,
        ny = 0;
      if (on) {
        nx = (hm[i - Number(x > 0)] - hm[i + Number(x < W - 1)]) * 2.4;
        ny = (hm[i - Number(y > 0) * W] - hm[i + Number(y < H - 1) * W]) * 2.4;
      }
      const nl = Math.hypot(nx, ny, 1),
        dx = lx - x,
        dy = ly - y,
        dl = Math.hypot(dx, dy, lz);
      const I = 0.16 + Math.max(0, (nx * dx + ny * dy + lz) / (nl * dl)) * clamp(1.25 - dl / 110) * 1.25;
      const m = h < 0.2 ? [84, 80, 112] : [196, 104, 80],
        o = i * 4;
      d[o] = m[0] * I;
      d[o + 1] = m[1] * I;
      d[o + 2] = m[2] * I;
      d[o + 3] = 255;
    }
  b.x.putImageData(img, 0, 0);
  c.drawImage(b.cv, 0, 0);
  lamp(c, lx, ly);
}
