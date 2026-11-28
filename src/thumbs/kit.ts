// Drawing kit for the still thumbnails: a 320 × 180 poster, drawn once per card.
import {
  C,
  canvasOf,
  ctxOf,
  tile,
  tree,
  type Ctx,
  type Img,
  type Pal,
  type Pt,
  type TileKind,
} from "../engine/engine";
import type { AreaId } from "../data/terms";
import { face, type Mood, type MoodName } from "./face";

export const TW = 320;
export const TH = 180;
export const INK = C.ink;
export const HOT = "#ff2e4f";
export const SUN = C.sun;
export const MOSS = C.moss;
export const PAPER = "#ffffff";

/** Each area's poster colours: the field, a lighter stripe for rays, and a deep shade. */
export const FIELD: Record<AreaId, readonly [base: string, lift: string, deep: string]> = {
  sprites: ["#f59e0b", "#fbb424", "#b45309"],
  tiles: ["#16a34a", "#22b455", "#0d5c2c"],
  shadows: ["#c9cfe4", "#dde2f2", "#8089b0"],
  light: ["#1a1b47", "#262a66", "#0c0d28"],
  camera: ["#2563eb", "#3b76f2", "#173a9c"],
  motion: ["#db2777", "#e84a90", "#8c1450"],
  collision: ["#dc2626", "#e94444", "#8a1414"],
  look: ["#7c3aed", "#8f55f3", "#4a1fa3"],
};

/* ---------- fields ---------- */
export function fill(c: Ctx, col: string, x = 0, y = 0, w = TW, h = TH) {
  c.fillStyle = col;
  c.fillRect(x, y, w, h);
}
/** A sunburst: n wedges fanning out from a point. */
export function rays(c: Ctx, cx: number, cy: number, col: string, n = 12, rot = 0) {
  const step = (Math.PI * 2) / n,
    R = 420;
  c.fillStyle = col;
  for (let i = 0; i < n; i++) {
    const a = rot + i * step;
    c.beginPath();
    c.moveTo(cx, cy);
    c.lineTo(cx + Math.cos(a) * R, cy + Math.sin(a) * R);
    c.lineTo(cx + Math.cos(a + step / 2) * R, cy + Math.sin(a + step / 2) * R);
    c.fill();
  }
}
/** Halftone dots that shrink with distance from a corner. */
export function halftone(c: Ctx, col: string, cx: number, cy: number, reach: number, step = 9) {
  c.fillStyle = col;
  for (let j = 0; j * step < TH + step; j++)
    for (let i = 0; i * step < TW + step; i++) {
      const x = i * step + (j % 2 ? step / 2 : 0),
        y = j * step;
      const r = (1 - Math.hypot(x - cx, y - cy) / reach) * step * 0.62;
      if (r < 0.4) continue;
      c.beginPath();
      c.arc(x, y, r, 0, 7);
      c.fill();
    }
}
/** Speed lines streaking across the poster. */
export function streaks(c: Ctx, col: string, y0 = 0, y1 = TH, n = 14, seed = 7) {
  c.fillStyle = col;
  for (let i = 0; i < n; i++) {
    const r = (k: number) => {
      const v = Math.sin((i + 1) * k * seed) * 43758.5453;
      return v - Math.floor(v);
    };
    const w = 40 + r(1.3) * 120;
    c.fillRect(r(2.1) * (TW + 60) - 60, y0 + r(3.7) * (y1 - y0), w, 1.5 + r(5.3) * 2.5);
  }
}
/** A soft round glow, added on top of whatever is there. */
export function glow(c: Ctx, x: number, y: number, r: number, rgb = "255,212,71", a = 0.9) {
  const g = c.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, `rgba(${rgb},${a})`);
  g.addColorStop(1, `rgba(${rgb},0)`);
  c.save();
  c.globalCompositeOperation = "lighter";
  c.fillStyle = g;
  c.fillRect(x - r, y - r, r * 2, r * 2);
  c.restore();
}
/** Run `fn` clipped to one side of a leaning line, for before/after posters. `x` is where it crosses mid-height. */
export function side(c: Ctx, which: "left" | "right", x: number, lean: number, fn: () => void) {
  c.save();
  const p = new Path2D();
  if (which === "right") {
    p.moveTo(x + lean, 0);
    p.lineTo(TW, 0);
    p.lineTo(TW, TH);
    p.lineTo(x - lean, TH);
  } else {
    p.moveTo(0, 0);
    p.lineTo(x + lean, 0);
    p.lineTo(x - lean, TH);
    p.lineTo(0, TH);
  }
  c.clip(p);
  fn();
  c.restore();
}
/** The leaning white bar between the two halves. */
export function seam(c: Ctx, x: number, lean = 26, w = 5, col = PAPER) {
  c.lineCap = "butt";
  c.strokeStyle = INK;
  c.lineWidth = w + 4;
  c.beginPath();
  c.moveTo(x + lean * 1.1, -10);
  c.lineTo(x - lean * 1.1, TH + 10);
  c.stroke();
  c.strokeStyle = col;
  c.lineWidth = w;
  c.stroke();
}
export function checks(c: Ctx, x: number, y: number, w: number, h: number, s: number, a: string, b: string) {
  c.save();
  c.beginPath();
  c.rect(x, y, w, h);
  c.clip();
  for (let j = 0; j * s < h; j++)
    for (let i = 0; i * s < w; i++) {
      c.fillStyle = (i + j) % 2 ? a : b;
      c.fillRect(x + i * s, y + j * s, s, s);
    }
  c.restore();
}

/* ---------- cut-outs ---------- */
const tints = new WeakMap<object, Map<string, Img>>();
/** The silhouette of an image in one flat colour. */
export function tinted(img: Img, col: string): Img {
  let m = tints.get(img);
  if (!m) tints.set(img, (m = new Map()));
  const hit = m.get(col);
  if (hit) return hit;
  const cv = canvasOf(img.width, img.height),
    x = ctxOf(cv);
  x.drawImage(img, 0, 0);
  x.globalCompositeOperation = "source-in";
  x.fillStyle = col;
  x.fillRect(0, 0, cv.width, cv.height);
  m.set(col, cv);
  return cv;
}
export type Stick = {
  /** whole-number scale */
  s?: number;
  sx?: number;
  sy?: number;
  flip?: boolean;
  rot?: number;
  /** width of the white sticker edge; 0 for none */
  edge?: number;
  edgeCol?: string;
  /** offset of the hard shadow; 0 for none */
  drop?: number;
  alpha?: number;
};
const RING = Array.from({ length: 16 }, (_, i) => [Math.cos((i * Math.PI) / 8), Math.sin((i * Math.PI) / 8)]);
/** Draw pixel art as a cut-out sticker: hard shadow, white edge, then the art. (x, y) is its top-left. */
export function sticker(c: Ctx, img: Img, x: number, y: number, o: Stick = {}) {
  const sx = o.sx ?? o.s ?? 1,
    sy = o.sy ?? o.s ?? 1,
    w = img.width * sx,
    h = img.height * sy,
    e = o.edge ?? 3,
    d = o.drop ?? 3;
  c.save();
  c.imageSmoothingEnabled = false;
  c.translate(x + w / 2, y + h / 2);
  if (o.rot) c.rotate(o.rot);
  if (o.flip) c.scale(-1, 1);
  if (o.alpha != null) c.globalAlpha *= o.alpha;
  const put = (im: Img, dx = 0, dy = 0) => c.drawImage(im, -w / 2 + dx, -h / 2 + dy, w, h);
  // the shadow falls down-right on the poster, whichever way the sticker is turned
  const r = -(o.rot ?? 0),
    lx = (Math.cos(r) * d - Math.sin(r) * d * 1.3) * (o.flip ? -1 : 1),
    ly = Math.sin(r) * d + Math.cos(r) * d * 1.3;
  if (e) {
    if (d) for (const [ux, uy] of RING) put(tinted(img, INK), lx + ux * e, ly + uy * e);
    for (const [ux, uy] of RING) put(tinted(img, o.edgeCol ?? PAPER), ux * e, uy * e);
    if (e > 3) for (const [ux, uy] of RING) put(tinted(img, o.edgeCol ?? PAPER), ux * e * 0.5, uy * e * 0.5);
  } else if (d) put(tinted(img, INK), lx, ly);
  put(img);
  c.restore();
}
/** The close-up critter as a sticker, wearing a mood. */
export function host(
  c: Ctx,
  mood: MoodName | Mood,
  x: number,
  y: number,
  s = 5,
  o: Stick & { pal?: Pal; look?: readonly [number, number] } = {},
) {
  sticker(c, face(mood, o.pal, o.look), x, y, { s, ...o });
}
/** Plain pixel art, no sticker edge. (x, y) is its top-left. */
export function art(c: Ctx, img: Img, x: number, y: number, o: Stick = {}) {
  sticker(c, img, x, y, { edge: 0, drop: 0, ...o });
}
/** Draw rows of characters as blocks of colour. */
export function pixels(c: Ctx, rows: string[], x: number, y: number, s: number, pal: Record<string, string>) {
  rows.forEach((row, j) =>
    [...row].forEach((ch, i) => {
      const col = pal[ch];
      if (!col) return;
      c.fillStyle = col;
      c.fillRect(x + i * s, y + j * s, s, s);
    }),
  );
}

/** Draw something see-through as one piece, so its overlapping parts don't show through each other. */
export function layer(c: Ctx, alpha: number, fn: (x: Ctx) => void) {
  const cv = canvasOf(c.canvas.width, c.canvas.height),
    x = ctxOf(cv);
  x.setTransform(c.getTransform());
  x.imageSmoothingEnabled = false;
  fn(x);
  c.save();
  c.setTransform(1, 0, 0, 1, 0, 0);
  c.globalAlpha = alpha;
  c.drawImage(cv, 0, 0);
  c.restore();
}
/** Pixel art blown up with smoothing on: the mush you get from linear filtering. */
export function mush(c: Ctx, img: Img, x: number, y: number, s: number) {
  const pad = canvasOf(img.width + 2, img.height + 2);
  ctxOf(pad).drawImage(img, 1, 1);
  c.save();
  c.imageSmoothingEnabled = true;
  c.imageSmoothingQuality = "high";
  c.drawImage(pad, x - s, y - s, pad.width * s, pad.height * s);
  c.restore();
}
/** A row of one kind of tile. */
export function tiles(c: Ctx, kind: TileKind, x: number, y: number, n: number, s: number) {
  c.imageSmoothingEnabled = false;
  for (let i = 0; i < n; i++) c.drawImage(tile(kind), x + i * 8 * s, y, 8 * s, 8 * s);
}

/** Grass on top, dirt all the way down. */
export function land(c: Ctx, y: number, s = 3, x0 = 0, x1 = TW) {
  const n = Math.ceil((x1 - x0) / (8 * s));
  tiles(c, "grass", x0, y, n, s);
  for (let row = y + 8 * s; row < TH; row += 8 * s) tiles(c, "dirt", x0, row, n, s);
}
let treeImg: Img | undefined;
/** The engine's tree as an 11 × 17 image, so it can be a sticker. */
export function treeArt(): Img {
  if (treeImg) return treeImg;
  treeImg = canvasOf(11, 17);
  tree(ctxOf(treeImg), 5, 17);
  return treeImg;
}
export function cloud(c: Ctx, x: number, y: number, w: number, col = "#8fa0f0") {
  oval(c, x, y, w, w * 0.3, col);
  oval(c, x - w * 0.35, y + w * 0.12, w * 0.6, w * 0.22, col);
  oval(c, x + w * 0.4, y + w * 0.1, w * 0.55, w * 0.2, col);
}

/* ---------- marks ---------- */
export type ArrowOpts = { bend?: number; col?: string; w?: number };
/** A fat curved arrow with an ink edge. */
export function arrow(c: Ctx, from: Pt, to: Pt, o: ArrowOpts = {}) {
  const w = o.w ?? 8,
    col = o.col ?? HOT,
    dx = to[0] - from[0],
    dy = to[1] - from[1];
  const cx = (from[0] + to[0]) / 2 - dy * (o.bend ?? 0.25),
    cy = (from[1] + to[1]) / 2 + dx * (o.bend ?? 0.25);
  const a = Math.atan2(to[1] - cy, to[0] - cx),
    hl = w * 2.3,
    hw = w * 1.7;
  const bx = to[0] - Math.cos(a) * hl,
    by = to[1] - Math.sin(a) * hl,
    nx = -Math.sin(a) * hw,
    ny = Math.cos(a) * hw;
  const shaft = () => {
    c.beginPath();
    c.moveTo(from[0], from[1]);
    c.quadraticCurveTo(cx, cy, bx, by);
    c.stroke();
  };
  const head = () => {
    c.beginPath();
    c.moveTo(to[0], to[1]);
    c.lineTo(bx + nx, by + ny);
    c.lineTo(bx - nx, by - ny);
    c.closePath();
  };
  c.save();
  c.lineCap = "round";
  c.lineJoin = "round";
  c.strokeStyle = c.fillStyle = INK;
  c.translate(1.5, 2.5);
  c.lineWidth = w + 5;
  shaft();
  head();
  c.lineWidth = 5;
  c.stroke();
  c.fill();
  c.translate(-1.5, -2.5);
  c.lineWidth = w + 5;
  shaft();
  head();
  c.lineWidth = 5;
  c.stroke();
  c.fill();
  c.strokeStyle = c.fillStyle = col;
  c.lineWidth = w;
  shaft();
  head();
  c.fill();
  c.restore();
}
/** A marker-pen ring around the thing that matters. */
export function loop(c: Ctx, cx: number, cy: number, rx: number, ry: number, col = HOT, w = 5, rot = -0.08) {
  c.save();
  c.lineCap = "round";
  const draw = () => {
    c.beginPath();
    c.ellipse(cx, cy, rx, ry, rot, 0.25, 6.6);
    c.stroke();
  };
  c.strokeStyle = INK;
  c.lineWidth = w + 4;
  draw();
  c.strokeStyle = col;
  c.lineWidth = w;
  draw();
  c.restore();
}
/** A spiky comic burst. */
export function burst(c: Ctx, cx: number, cy: number, r: number, col: string, n = 12, inner = 0.6, rot = 0) {
  const path = () => {
    c.beginPath();
    for (let i = 0; i < n * 2; i++) {
      const a = rot + (i * Math.PI) / n,
        k = i % 2 ? r * inner : r;
      c.lineTo(cx + Math.cos(a) * k, cy + Math.sin(a) * k);
    }
    c.closePath();
  };
  c.save();
  c.lineJoin = "round";
  c.fillStyle = c.strokeStyle = INK;
  c.lineWidth = 5;
  c.translate(1.5, 2.5);
  path();
  c.fill();
  c.stroke();
  c.translate(-1.5, -2.5);
  path();
  c.stroke();
  c.fillStyle = col;
  path();
  c.fill();
  c.restore();
}
/** A flat card with an ink edge and a hard shadow. */
export function card(c: Ctx, x: number, y: number, w: number, h: number, col: string, lw = 3, drop = 4) {
  if (drop) fill(c, INK, x + drop, y + drop, w, h);
  fill(c, INK, x - lw, y - lw, w + lw * 2, h + lw * 2);
  fill(c, col, x, y, w, h);
}
/** An ink-edged line of any colour. */
export function stroke(c: Ctx, pts: Pt[], col: string, w = 4, dash: number[] = [], edge = 3) {
  c.save();
  c.lineCap = "round";
  c.lineJoin = "round";
  const draw = () => {
    c.beginPath();
    pts.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
    c.stroke();
  };
  if (edge) {
    c.strokeStyle = INK;
    c.lineWidth = w + edge;
    draw();
  }
  c.setLineDash(dash);
  c.strokeStyle = col;
  c.lineWidth = w;
  draw();
  c.restore();
}
/** An ink-edged rectangle outline, like the debug boxes in the demos but poster-sized. */
export function frame(
  c: Ctx,
  x: number,
  y: number,
  w: number,
  h: number,
  col: string,
  lw = 4,
  dash: number[] = [],
  halo = 0,
) {
  c.save();
  c.lineJoin = "miter";
  if (halo) {
    c.strokeStyle = PAPER;
    c.lineWidth = lw + 3 + halo * 2;
    c.strokeRect(x, y, w, h);
  }
  c.strokeStyle = INK;
  c.lineWidth = lw + 3;
  c.strokeRect(x, y, w, h);
  c.setLineDash(dash);
  c.strokeStyle = col;
  c.lineWidth = lw;
  c.strokeRect(x, y, w, h);
  c.restore();
}
export function disc(c: Ctx, x: number, y: number, r: number, col: string, edge = 3) {
  if (edge) {
    c.fillStyle = INK;
    c.beginPath();
    c.arc(x, y, r + edge, 0, 7);
    c.fill();
  }
  c.fillStyle = col;
  c.beginPath();
  c.arc(x, y, r, 0, 7);
  c.fill();
}
export function oval(c: Ctx, x: number, y: number, rx: number, ry: number, col: string) {
  c.fillStyle = col;
  c.beginPath();
  c.ellipse(x, y, rx, ry, 0, 0, 7);
  c.fill();
}
export function shape(c: Ctx, pts: Pt[], col: string, edge = 0) {
  c.save();
  c.lineJoin = "round";
  c.beginPath();
  pts.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  c.closePath();
  if (edge) {
    c.strokeStyle = INK;
    c.lineWidth = edge * 2;
    c.stroke();
  }
  c.fillStyle = col;
  c.fill();
  c.restore();
}

/* ---------- little emotes around the critter ---------- */
/** A bead of sweat. */
export function sweat(c: Ctx, x: number, y: number, s = 1, flip = false) {
  c.save();
  c.translate(x, y);
  c.scale(flip ? -s : s, s);
  c.rotate(0.35);
  const drop = () => {
    c.beginPath();
    c.moveTo(0, -9);
    c.bezierCurveTo(7, 0, 6, 8, 0, 8);
    c.bezierCurveTo(-6, 8, -7, 0, 0, -9);
    c.closePath();
  };
  c.lineJoin = "round";
  c.strokeStyle = INK;
  c.lineWidth = 4;
  drop();
  c.stroke();
  c.fillStyle = "#8fd3ff";
  c.fill();
  fill(c, PAPER, -2.5, 1, 2, 3);
  c.restore();
}
/** A four-point sparkle. */
export function sparkle(c: Ctx, x: number, y: number, r: number, col = PAPER, edge = 2) {
  const k = r * 0.22;
  shape(
    c,
    [
      [x, y - r],
      [x + k, y - k],
      [x + r, y],
      [x + k, y + k],
      [x, y + r],
      [x - k, y + k],
      [x - r, y],
      [x - k, y - k],
    ],
    col,
    edge,
  );
}
/** Short shock lines radiating from a point, over part of a circle. */
export function shock(
  c: Ctx,
  cx: number,
  cy: number,
  r0: number,
  r1: number,
  a0: number,
  a1: number,
  n = 5,
  col = PAPER,
  w = 4,
) {
  for (let i = 0; i < n; i++) {
    const a = a0 + ((a1 - a0) * i) / Math.max(1, n - 1);
    stroke(
      c,
      [
        [cx + Math.cos(a) * r0, cy + Math.sin(a) * r0],
        [cx + Math.cos(a) * r1, cy + Math.sin(a) * r1],
      ],
      col,
      w,
    );
  }
}
/** A mouse pointer, pixel-style. */
export function pointer(c: Ctx, x: number, y: number, s = 3) {
  const rows = [
    "k..........",
    "kk.........",
    "kwk........",
    "kwwk.......",
    "kwwwk......",
    "kwwwwk.....",
    "kwwwwwk....",
    "kwwwwwwk...",
    "kwwwwwwwk..",
    "kwwwwwwwwk.",
    "kwwwwwkkkkk",
    "kwwkwwk....",
    "kwk.kwwk...",
    "kk..kwwk...",
    "k....kwwk..",
    ".....kwwk..",
    "......kk...",
  ];
  pixels(c, rows, x + 2, y + 3, s, { k: "rgba(14,15,38,.45)", w: "rgba(14,15,38,.45)" });
  pixels(c, rows, x, y, s, { k: INK, w: PAPER });
}

/* ---------- a 3 × 5 pixel font for numbers inside the art ---------- */
const GLYPHS: Record<string, string[]> = {
  "0": ["www", "w.w", "w.w", "w.w", "www"],
  "1": [".w.", "ww.", ".w.", ".w.", "www"],
  "2": ["www", "..w", "www", "w..", "www"],
  "3": ["www", "..w", "www", "..w", "www"],
  "4": ["w.w", "w.w", "www", "..w", "..w"],
  "5": ["www", "w..", "www", "..w", "www"],
  "6": ["www", "w..", "www", "w.w", "www"],
  "7": ["www", "..w", ".w.", ".w.", ".w."],
  "8": ["www", "w.w", "www", "w.w", "www"],
  "9": ["www", "w.w", "www", "..w", "www"],
};
export function digits(c: Ctx, text: string, x: number, y: number, s: number, col: string) {
  [...text].forEach((ch, i) => {
    const g = GLYPHS[ch];
    if (g) pixels(c, g, x + i * s * 4, y, s, { w: col });
  });
}
