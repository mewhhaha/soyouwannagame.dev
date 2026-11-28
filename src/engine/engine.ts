// Pixel-demo engine: a 160 × 100 logical stage and the drawing helpers every demo uses.
export const W = 160;
export const H = 100;
export const SCALE = 2;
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
// The tail curls up on the left. Keep the feet on the last row so every
// costume shares the same pivot, shadow silhouette, and animation bounds.
const BODY = [
  ".......yy...",
  ".....yyyyy..",
  "....yywwwwy.",
  "...ywywkwwk.",
  "yy.yywwwwww.",
  "y.y..ywwky..",
  "y.yy..pppp..",
  "y....pyyyyw.",
  ".yyyyyywyy..",
  ".....yyyyy..",
];
const LEGS = [
  [".....yy.yy..", "....www.www."],
  ["....yy...yy.", "...www....ww"],
  ["......yyyy..", ".....ww.ww.."],
  [".......yyy..", "......ww.www"],
];
export type Costume = "plain" | "runner" | "director" | "knight";
const HATS: Record<Exclude<Costume, "plain">, { colour: string; rows: string[] }> = {
  runner: { colour: "#f65388", rows: ["", "...aa.aaaa", "..aa.aaaaaa"] },
  director: { colour: "#435da4", rows: ["......aaaa", ".....aawaaa", ".....aaaaaaa"] },
  knight: { colour: "#869ab4", rows: ["......paak", ".....awaakk", "....aawaaaa", "....aa"] },
};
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
/** The 12 × 12 monkey, walk-cycle frame 0–3, in any palette. */
export function monkey(frame = 0, pal: Pal = "base", costume: Costume = "plain"): Img {
  const key = [frame % 4, pal, costume].join("/");
  const hit = baked.get(key);
  if (hit) return hit;
  const rows = [...BODY, ...LEGS[frame % 4]];
  const cv = canvasOf(12, 12);
  const x = ctxOf(cv);
  const p: Swatch = PALS[pal];
  rows.forEach((row, j) =>
    [...row].forEach((ch, i) => {
      if (ch === ".") return;
      x.fillStyle = p[ch as keyof Swatch];
      x.fillRect(i, j, 1, 1);
    }),
  );
  if (costume !== "plain") {
    const hat = HATS[costume];
    hat.rows.forEach((row, j) =>
      [...row].forEach((ch, i) => {
        if (ch === ".") return;
        x.fillStyle = ch === "a" ? (pal === "base" ? hat.colour : p.y) : p[ch as keyof Swatch];
        x.fillRect(i, j, 1, 1);
      }),
    );
  }
  baked.set(key, cv);
  return cv;
}

/* ---------- drawing helpers ---------- */
export function rect(c: Ctx, x: number, y: number, w: number, h: number, col: string) {
  c.fillStyle = col;
  c.fillRect(Math.round(x), Math.round(y), Math.round(w), Math.round(h));
}
export function box(c: Ctx, x: number, y: number, w: number, h: number, col: string) {
  c.strokeStyle = col;
  c.lineWidth = 1;
  c.strokeRect(Math.round(x) + 0.5, Math.round(y) + 0.5, Math.round(w) - 1, Math.round(h) - 1);
}
export function line(
  c: Ctx,
  x1: number,
  y1: number,
  x2: number,
  y2: number,
  col: string,
  dash: number[] = [],
) {
  c.strokeStyle = col;
  c.lineWidth = 1;
  c.setLineDash(dash);
  c.beginPath();
  c.moveTo(x1, y1);
  c.lineTo(x2, y2);
  c.stroke();
  c.setLineDash([]);
}
export function ell(c: Ctx, cx: number, cy: number, rx: number, ry: number, col: string) {
  c.fillStyle = col;
  c.beginPath();
  c.ellipse(cx, cy, Math.max(0.1, rx), Math.max(0.1, ry), 0, 0, 7);
  c.fill();
}
export function ring(c: Ctx, cx: number, cy: number, r: number, col: string, dash: number[] = []) {
  c.strokeStyle = col;
  c.lineWidth = 1;
  c.setLineDash(dash);
  c.beginPath();
  c.arc(cx, cy, Math.max(0.1, r), 0, 7);
  c.stroke();
  c.setLineDash([]);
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
        ((i + j) / s) % 2 ? "#2a2a2a" : "#1c1c1c",
      );
}
export function cross(c: Ctx, x: number, y: number, col = C.mag, r = 3) {
  rect(c, x - r, y, r * 2 + 1, 1, col);
  rect(c, x, y - r, 1, r * 2 + 1, col);
}
export function ground(c: Ctx, y = GY) {
  rect(c, 0, y, W, H - y, C.bg2);
  rect(c, 0, y, W, 1, C.line);
}

export type SprOpts = {
  scale?: number;
  sx?: number;
  sy?: number;
  flip?: boolean;
  alpha?: number;
  rot?: number;
  /** pivot, in source pixels */
  ox?: number;
  oy?: number;
};
/** Draw an image at whole-pixel positions, optionally scaled, flipped, rotated around a pivot. */
export function spr(c: Ctx, img: CanvasImageSource, x: number, y: number, o: SprOpts = {}) {
  const sx = o.sx ?? o.scale ?? 1;
  const sy = o.sy ?? o.scale ?? 1;
  c.save();
  if (o.alpha != null) c.globalAlpha *= o.alpha;
  c.translate(Math.round(x), Math.round(y));
  if (o.rot) c.rotate(o.rot);
  c.scale(o.flip ? -sx : sx, sy);
  c.drawImage(img, -(o.ox ?? 0), -(o.oy ?? 0));
  c.restore();
}

/* ---------- tiles ---------- */
export type TileKind = "grass" | "dirt" | "stone" | "water";
const tileCache = new Map<TileKind, Img>();
/** An 8 × 8 tile, drawn once and cached. */
export function tile(kind: TileKind): Img {
  const hit = tileCache.get(kind);
  if (hit) return hit;
  const cv = canvasOf(8, 8);
  const x = ctxOf(cv);
  const f = (col: string, a: number, b: number, w = 1, h = 1) => {
    x.fillStyle = col;
    x.fillRect(a, b, w, h);
  };
  if (kind === "grass") {
    f(C.dirt, 0, 0, 8, 8);
    f(C.dirt2, 1, 5);
    f(C.dirt2, 5, 4);
    f(C.dirt2, 3, 7);
    f(C.moss, 0, 0, 8, 3);
    f(C.leaf, 0, 2, 8, 1);
    f(C.moss, 1, 3);
    f(C.moss, 4, 3);
    f(C.moss, 6, 3);
  } else if (kind === "dirt") {
    f(C.dirt, 0, 0, 8, 8);
    f(C.dirt2, 1, 1);
    f(C.dirt2, 5, 2);
    f(C.dirt2, 2, 5);
    f(C.dirt2, 6, 6);
  } else if (kind === "stone") {
    f(C.stone, 0, 0, 8, 8);
    f(C.stone2, 0, 3, 8, 1);
    f(C.stone2, 0, 7, 8, 1);
    f(C.stone2, 3, 0, 1, 3);
    f(C.stone2, 6, 4, 1, 3);
  } else {
    f(C.water, 0, 0, 8, 8);
    f(C.sky, 1, 2, 3, 1);
    f(C.sky, 5, 5, 2, 1);
  }
  tileCache.set(kind, cv);
  return cv;
}
export function tree(c: Ctx, x: number, y: number, s = 1, dim?: string | null) {
  rect(c, x - 1 * s, y - 6 * s, 3 * s, 6 * s, dim || C.dirt2);
  rect(c, x - 5 * s, y - 14 * s, 11 * s, 9 * s, dim || C.leaf);
  rect(c, x - 3 * s, y - 17 * s, 7 * s, 4 * s, dim || C.leaf);
  if (!dim) {
    rect(c, x - 3 * s, y - 13 * s, 3 * s, 2 * s, C.moss);
    rect(c, x + 1 * s, y - 16 * s, 2 * s, 1 * s, C.moss);
  }
}

/** A side-on strip of world, WORLD px wide, used by the camera demos. */
export const WORLD = 420;
export const TREES = [30, 95, 150, 215, 262, 330, 395];
export function drawWorld(c: Ctx, gy = GY, cull?: (x: number) => boolean) {
  for (let i = 0; i < WORLD; i += 8) {
    c.drawImage(tile("grass"), i, gy);
    c.drawImage(tile("dirt"), i, gy + 8);
    c.drawImage(tile("dirt"), i, gy + 16);
  }
  TREES.forEach((x, i) => tree(c, x, gy, 1 + (i % 2), !cull || cull(x) ? null : C.line));
  [60, 180, 300, 360].forEach((x) => {
    if (cull && !cull(x)) return;
    rect(c, x, gy - 3, 5, 3, C.stone);
    rect(c, x + 1, gy - 4, 3, 1, C.stone);
  });
}
