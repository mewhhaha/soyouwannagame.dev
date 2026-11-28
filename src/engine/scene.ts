// Scene helpers shared by several demos: the little tile level, shadows, darkness, cameras.
import {
  C,
  GY,
  H,
  W,
  WORLD,
  canvasOf,
  monkey,
  ctxOf,
  lerp,
  mod,
  poly,
  rect,
  box,
  ell,
  ring,
  spr,
  tile,
  tree,
  clamp,
  type Costume,
  type Ctx,
  type Img,
  type Pal,
  type Pt,
  type SprOpts,
  type TileKind,
} from "./engine";
import type { DemoState } from "./runner";

/** An offscreen canvas kept in the demo's scratch memory. */
export function buf(s: DemoState, key: string, w = W, h = H): { cv: Img; x: Ctx } {
  if (!s.m[key]) {
    const cv = canvasOf(w, h);
    s.m[key] = { cv, x: ctxOf(cv) };
  }
  return s.m[key];
}
/** The monkey's walk cycle at 8 frames per second. */
export const walk = (t: number, pal?: Pal, costume?: Costume) => monkey(Math.floor(t * 8) % 4, pal, costume);
/** Draw the monkey centred on x, standing on feetY. */
export function hero(c: Ctx, img: Img, x: number, feetY: number, scale = 2, flip = false, o: SprOpts = {}) {
  spr(c, img, x + (flip ? 6 : -6) * scale, feetY - 12 * scale, { scale, flip, ...o });
}

/* ---------- the little level ---------- */
export const MAP = [
  "....................",
  "....................",
  "..............ss....",
  ".....gg......ssss...",
  "....gddg...........g",
  "ggggddddgg..wwww.ggd",
  "ddddddddddwwwwwwdddd",
];
const KIND: Record<string, TileKind> = { g: "grass", d: "dirt", s: "stone", w: "water" };
export const KINDS: TileKind[] = ["grass", "dirt", "stone", "water"];
export const MY = H - MAP.length * 8;
export const CELLS: [number, number, TileKind][] = [];
MAP.forEach((row, j) => [...row].forEach((ch, i) => ch !== "." && CELLS.push([i, j, KIND[ch]])));
export const kindAt = (i: number, j: number): TileKind | null => KIND[MAP[j]?.[i]] ?? null;

export function drawMap(c: Ctx, n = Infinity, alphaFor?: (k: TileKind) => number) {
  CELLS.forEach(([i, j, k], idx) => {
    if (idx >= n) return;
    if (alphaFor) c.globalAlpha = alphaFor(k);
    c.drawImage(tile(k), i * 8, MY + j * 8);
  });
  c.globalAlpha = 1;
}
export function gridLines(c: Ctx, a = 0.35) {
  c.globalAlpha = a;
  for (let x = 0; x <= W; x += 8) rect(c, x, 0, 1, H, C.line);
  for (let y = MY % 8; y <= H; y += 8) rect(c, 0, y, W, 1, C.line);
  c.globalAlpha = 1;
}

/* ---------- shadows ---------- */
export type Box = readonly [number, number, number, number];
export const SHADE = "rgba(14,15,38,.82)";
/** Stretch every edge of every box away from the light and fill the wedge. */
export function castShadows(c: Ctx, boxes: readonly Box[], lx: number, ly: number, col = SHADE) {
  for (const [x, y, w, h] of boxes) {
    const pts: Pt[] = [
      [x, y],
      [x + w, y],
      [x + w, y + h],
      [x, y + h],
    ];
    for (let i = 0; i < 4; i++) {
      const a = pts[i],
        b = pts[(i + 1) % 4],
        k = 30;
      poly(
        c,
        [
          a,
          b,
          [b[0] + (b[0] - lx) * k, b[1] + (b[1] - ly) * k],
          [a[0] + (a[0] - lx) * k, a[1] + (a[1] - ly) * k],
        ],
        col,
      );
    }
  }
}
export function litFloor(c: Ctx, lx: number, ly: number) {
  const g = c.createRadialGradient(lx, ly, 2, lx, ly, 120);
  g.addColorStop(0, "#99a2f2");
  g.addColorStop(1, "#2f3370");
  c.fillStyle = g;
  c.fillRect(0, 0, W, H);
}
export function blocks(c: Ctx, boxes: readonly Box[]) {
  for (const [x, y, w, h] of boxes) {
    rect(c, x, y, w, h, C.stone);
    box(c, x, y, w, h, C.ink);
    rect(c, x + 2, y + 2, w - 4, 2, "#b9bedb");
  }
}
export function lamp(c: Ctx, x: number, y: number) {
  ell(c, x, y, 3, 3, C.sun);
  ring(c, x, y, 6, C.sun, [2, 2]);
}

/* ---------- light ---------- */
export function litScene(c: Ctx, s: DemoState) {
  rect(c, 0, 0, W, H, "#5d6fd6");
  ell(c, 34, 22, 14, 5, "#8fa0f0");
  ell(c, 118, 14, 18, 5, "#8fa0f0");
  drawMap(c);
  tree(c, 146, MY + 32, 2);
  hero(c, walk(s.t), 16, MY + 40, 2);
}
/** Cover the scene in darkness, cut soft holes for each light, then add a warm glow. */
export function darkness(
  c: Ctx,
  s: DemoState,
  alpha: number,
  lights: readonly (readonly [number, number, number])[],
) {
  const { cv, x } = buf(s, "dark");
  x.globalCompositeOperation = "source-over";
  x.clearRect(0, 0, W, H);
  x.fillStyle = `rgba(8,8,26,${alpha})`;
  x.fillRect(0, 0, W, H);
  x.globalCompositeOperation = "destination-out";
  for (const [lx, ly, r] of lights) {
    const g = x.createRadialGradient(lx, ly, 0, lx, ly, r);
    g.addColorStop(0, "rgba(0,0,0,1)");
    g.addColorStop(0.5, "rgba(0,0,0,.8)");
    g.addColorStop(1, "rgba(0,0,0,0)");
    x.fillStyle = g;
    x.fillRect(0, 0, W, H);
  }
  c.drawImage(cv, 0, 0);
  c.globalCompositeOperation = "lighter";
  for (const [lx, ly, r] of lights) {
    const g = c.createRadialGradient(lx, ly, 0, lx, ly, r);
    g.addColorStop(0, "rgba(255,212,71,.28)");
    g.addColorStop(1, "rgba(255,212,71,0)");
    c.fillStyle = g;
    c.fillRect(0, 0, W, H);
  }
  c.globalCompositeOperation = "source-over";
}

/* ---------- camera ---------- */
export const SKY = "#5d6fd6";
/** Draw world-space things through a camera at camX, clipped to the area below y0. */
export function view(c: Ctx, camX: number, y0: number, fn: () => void) {
  c.save();
  c.beginPath();
  c.rect(0, y0, W, H - y0);
  c.clip();
  rect(c, 0, y0, W, H - y0, SKY);
  c.translate(-Math.round(camX), 0);
  fn();
  c.restore();
}

/* ---------- maths ---------- */
export const hitRect = (a: Box, b: Box) =>
  a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3];
export const mix = (a: readonly number[], b: readonly number[], t: number) =>
  `rgb(${a.map((v, i) => Math.round(lerp(v, b[i], t))).join(",")})`;
export const camClamp = (x: number) => clamp(x, 0, WORLD - W);
export { GY, clamp, mod };
