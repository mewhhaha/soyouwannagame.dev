import { type Character, studioFloor, explorer, prop, terrainTile } from "./art";
// Demo engine: a 160 × 100 logical stage rendered at HD backing resolution (960 × 600).
export const W = 160;
export const H = 100;
export const SCALE = 6;
export const GY = 78;

export type Ctx = CanvasRenderingContext2D;
export type Img = HTMLCanvasElement;

export const C = {
  bg: "#0a0a0a",
  bg2: "#171717",
  line: "#333333",
  ink: "#0e0f26",
  white: "#f3f4ff",
  mag: "#ff2bd6",
  sun: "#ffd447",
  moss: "#3ed598",
  sky: "#6fa8ff",
  red: "#ff5d6c",
  dirt: "#9a6348",
  dirt2: "#7c4c3a",
  stone: "#8d93b8",
  stone2: "#6d7299",
  leaf: "#2aa877",
  water: "#3f7fe0",
};

export const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
export const mod = (a: number, n: number) => ((a % n) + n) % n;
export const pingpong = (t: number) => {
  const f = t % 2;
  return f < 1 ? f : 2 - f;
};
export const ease = {
  linear: (t: number) => t,
  inOut: (t: number) => (t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) ** 2 / 2),
  out: (t: number) => 1 - (1 - t) ** 3,
  back: (t: number) => 1 + 2.7 * (t - 1) ** 3 + 1.7 * (t - 1) ** 2,
};

export function canvasOf(w: number, h: number): Img {
  const c = document.createElement("canvas");
  c.width = w;
  c.height = h;
  return c;
}
export function ctxOf(cv: Img): Ctx {
  const x = cv.getContext("2d");
  if (!x) throw new Error("2D canvas is not available");
  return x;
}

/* ---------- the monkey ---------- */
export type Costume = Character | "plain" | "runner" | "director" | "knight";
type Swatch = { k: string; y: string; w: string; p: string };
export const PALS = {
  base: { k: "#392431", y: "#a55e37", w: "#ffe2a2", p: "#168983" },
  moss: { k: C.ink, y: C.moss, w: "#d9ffe9", p: C.sun },
  sky: { k: C.ink, y: C.sky, w: C.white, p: C.mag },
  rose: { k: "#3a0f2e", y: "#ff7aa8", w: "#ffe3ee", p: C.white },
  shade: { k: C.ink, y: C.ink, w: C.ink, p: C.ink },
  white: { k: C.white, y: C.white, w: C.white, p: C.white },
} satisfies Record<string, Swatch>;
export type Pal = keyof typeof PALS;

const baked = new Map<string, Img>();
// Each frame occupies a 12-unit game-space square, independent of texture resolution.
export function monkey(frame = 0, pal: Pal = "base", costume: Costume = "plain", lowRes = false): Img {
  const key = [frame, pal, costume, lowRes].join("/");
  const hit = baked.get(key);
  if (hit) return hit;
  const size = lowRes ? 16 : 192;
  const cv = canvasOf(size, size);
  const c = ctxOf(cv);
  explorer(c, frame, size, costume);
  if (pal !== "base") {
    const rgba = c.getImageData(0, 0, size, size);
    const ramp = PALS[pal];
    const rgb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
    const [dark, mid, light, accent] = [ramp.k, ramp.y, ramp.w, ramp.p].map(rgb);
    for (let i = 0; i < rgba.data.length; i += 4) {
      const r = rgba.data[i],
        g = rgba.data[i + 1],
        b = rgba.data[i + 2];
      const value = (0.3 * r + 0.59 * g + 0.11 * b) / 255;
      const tint = g > r && g > b * 0.85 ? accent : mid;
      const from = value < 0.5 ? dark : tint;
      const to = value < 0.5 ? tint : light;
      const t = value < 0.5 ? value * 2 : value * 2 - 1;
      for (let k = 0; k < 3; k++) rgba.data[i + k] = lerp(from[k], to[k], t);
    }
    c.putImageData(rgba, 0, 0);
  }
  baked.set(key, cv);
  return cv;
}

/* ---------- drawing helpers ---------- */
export function rect(c: Ctx, x: number, y: number, w: number, h: number, col: string) {
  c.fillStyle = col;
  c.fillRect(x, y, w, h);
}
export function box(c: Ctx, x: number, y: number, w: number, h: number, col: string) {
  c.strokeStyle = col;
  c.lineWidth = 1;
  c.strokeRect(x + 0.5, y + 0.5, Math.max(0, w - 1), Math.max(0, h - 1));
}
export function line(
  c: Ctx,
  x1: number,
  y1: number,
  x2: number,
  y2: number,
  col: string,
  dash: number[] = [],
  width = 1,
) {
  c.strokeStyle = col;
  c.lineWidth = width;
  c.lineCap = "round";
  c.setLineDash(dash);
  c.beginPath();
  c.moveTo(x1, y1);
  c.lineTo(x2, y2);
  c.stroke();
  c.setLineDash([]);
  c.lineCap = "butt";
}
export function ell(c: Ctx, cx: number, cy: number, rx: number, ry: number, col: string) {
  c.fillStyle = col;
  c.beginPath();
  c.ellipse(cx, cy, Math.max(0.1, rx), Math.max(0.1, ry), 0, 0, Math.PI * 2);
  c.fill();
}
export function ring(c: Ctx, cx: number, cy: number, r: number, col: string, dash: number[] = [], width = 1) {
  c.strokeStyle = col;
  c.lineWidth = width;
  c.setLineDash(dash);
  c.beginPath();
  c.arc(cx, cy, Math.max(0.1, r), 0, Math.PI * 2);
  c.stroke();
  c.setLineDash([]);
}
export function arcStroke(
  c: Ctx,
  cx: number,
  cy: number,
  r: number,
  a0: number,
  a1: number,
  col: string,
  width = 1,
) {
  c.strokeStyle = col;
  c.lineWidth = width;
  c.lineCap = "butt";
  c.beginPath();
  c.arc(cx, cy, Math.max(0.1, r), a0, a1);
  c.stroke();
}
export function arcFill(c: Ctx, cx: number, cy: number, r: number, a0: number, a1: number, col: string) {
  c.fillStyle = col;
  c.beginPath();
  c.moveTo(cx, cy);
  c.arc(cx, cy, Math.max(0.1, r), a0, a1);
  c.closePath();
  c.fill();
}
export function roundRect(c: Ctx, x: number, y: number, w: number, h: number, r: number, col: string) {
  c.fillStyle = col;
  c.beginPath();
  c.roundRect(x, y, w, h, Math.max(0, r));
  c.fill();
}
export function gradRect(
  c: Ctx,
  x: number,
  y: number,
  w: number,
  h: number,
  c0: string,
  c1: string,
  horiz = false,
) {
  const g = horiz ? c.createLinearGradient(x, y, x + w, y) : c.createLinearGradient(x, y, x, y + h);
  g.addColorStop(0, c0);
  g.addColorStop(1, c1);
  c.fillStyle = g;
  c.fillRect(x, y, w, h);
}
export function radialGlow(c: Ctx, x: number, y: number, r: number, colIn: string, colOut: string) {
  const rad = Math.max(0.1, r);
  const g = c.createRadialGradient(x, y, 0, x, y, rad);
  g.addColorStop(0, colIn);
  g.addColorStop(1, colOut);
  c.fillStyle = g;
  c.beginPath();
  c.arc(x, y, rad, 0, Math.PI * 2);
  c.fill();
}
export type Pt = readonly [number, number];
export function poly(c: Ctx, pts: readonly Pt[], col: string) {
  c.fillStyle = col;
  c.beginPath();
  pts.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  c.closePath();
  c.fill();
}
/** The grey checkerboard image editors use to mean "transparent". */
export function checker(c: Ctx, x: number, y: number, w: number, h: number, s = 8) {
  for (let j = 0; j < h; j += s)
    for (let i = 0; i < w; i += s)
      rect(
        c,
        x + i,
        y + j,
        Math.min(s, w - i),
        Math.min(s, h - j),
        ((i + j) / s) % 2 ? "#35495a" : "#293a49",
      );
}
export function cross(c: Ctx, x: number, y: number, col = C.mag, r = 3) {
  rect(c, x - r, y, r * 2 + 1, 1, col);
  rect(c, x, y - r, 1, r * 2 + 1, col);
}
export function ground(c: Ctx, y = GY) {
  studioFloor(c, y);
  rect(c, 0, y, W, 1, "#ae8f73");
}

export type SprOpts = {
  scale?: number;
  sx?: number;
  sy?: number;
  flip?: boolean;
  alpha?: number;
  rot?: number;
  /** Destination width and height in game units before scaling. */
  extent?: number;
  /** Pivot in the same units. */
  ox?: number;
  oy?: number;
};
/** Draw an image around its pivot, preserving fractional positions during movement. */
export function spr(c: Ctx, img: Img, x: number, y: number, o: SprOpts = {}) {
  const sx = o.sx ?? o.scale ?? 1;
  const sy = o.sy ?? o.scale ?? 1;
  c.save();
  if (o.alpha != null) c.globalAlpha *= o.alpha;
  c.translate(x, y);
  if (img.width >= 96 && o.extent === 12) c.imageSmoothingEnabled = true;
  if (o.rot) c.rotate(o.rot);
  c.scale(o.flip ? -sx : sx, sy);
  c.drawImage(img, -(o.ox ?? 0), -(o.oy ?? 0), o.extent ?? img.width, o.extent ?? img.height);
  c.restore();
}

/* ---------- tiles ---------- */
export type TileKind = "grass" | "dirt" | "stone" | "water";
const tileCache = new Map<TileKind, Img>();
/** An 8 × 8 tile, drawn once and cached. */
export function tile(kind: TileKind): Img {
  const hit = tileCache.get(kind);
  if (hit) return hit;
  const cv = canvasOf(32, 32);
  terrainTile(ctxOf(cv), ["grass", "dirt", "stone", "water"].indexOf(kind), 0, 0, 32, 32);
  tileCache.set(kind, cv);
  return cv;
}
export function tree(c: Ctx, x: number, y: number, s = 1, dim?: string | null) {
  c.save();
  if (dim) c.globalAlpha *= 0.22;
  prop(c, "fir", x - 7 * s, y - 20 * s, 14 * s, 20 * s);
  c.restore();
}

/** A side-on strip of world, WORLD px wide, used by the camera demos. */
export const WORLD = 420;
export const TREES = [30, 95, 150, 215, 262, 330, 395];
export function drawWorld(c: Ctx, gy = GY, cull?: (x: number) => boolean) {
  for (let i = 0; i < WORLD; i += 8) {
    c.drawImage(tile("grass"), i, gy, 8, 8);
    c.drawImage(tile("dirt"), i, gy + 8, 8, 8);
    c.drawImage(tile("dirt"), i, gy + 16, 8, 8);
  }
  TREES.forEach((x, i) => tree(c, x, gy, 1 + (i % 2), !cull || cull(x) ? null : C.line));
  [60, 180, 300, 360].forEach((x) => {
    if (cull && !cull(x)) return;
    rect(c, x, gy - 3, 5, 3, C.stone);
    rect(c, x + 1, gy - 4, 3, 1, C.stone);
  });
}
