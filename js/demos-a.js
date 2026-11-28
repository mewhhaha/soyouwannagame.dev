// Demos: sprites, tiles, shadows, light.
import { W, H, GY, C, clamp, lerp, canvasOf, critter, rect, box, line, ell, ring, poly, checker, cross, ground, spr, tile, tree, register } from './engine.js';

export const buf = (s, k, w = W, h = H) => (s.m[k] ||= (() => { const cv = canvasOf(w, h); return { cv, x: cv.getContext('2d') }; })());
export const walk = (t, pal) => critter(Math.floor(t * 8) % 4, pal);
export const mod = (a, n) => ((a % n) + n) % n;
// critter centred on x, standing on feetY
export function hero(c, img, x, feetY, scale = 2, flip = false, o = {}) {
  spr(c, img, x + (flip ? 6 : -6) * scale, feetY - 12 * scale, { scale, flip, ...o });
}

/* ---------- tiles ---------- */
const MAP = [
  '....................',
  '....................',
  '..............ss....',
  '.....gg......ssss...',
  '....gddg...........g',
  'ggggddddgg..wwww.ggd',
  'ddddddddddwwwwwwdddd',
];
const KIND = { g: 'grass', d: 'dirt', s: 'stone', w: 'water' };
const KINDS = ['grass', 'dirt', 'stone', 'water'];
const MY = H - MAP.length * 8;
const CELLS = [];
MAP.forEach((row, j) => [...row].forEach((ch, i) => { if (ch !== '.') CELLS.push([i, j, KIND[ch]]); }));
function drawMap(c, n = Infinity, alphaFor) {
  CELLS.forEach(([i, j, k], idx) => {
    if (idx >= n) return;
    if (alphaFor) c.globalAlpha = alphaFor(k);
    c.drawImage(tile(k), i * 8, MY + j * 8);
  });
  c.globalAlpha = 1;
}
function gridLines(c, a = .35) {
  c.globalAlpha = a;
  for (let x = 0; x <= W; x += 8) rect(c, x, 0, 1, H, C.line);
  for (let y = MY % 8; y <= H; y += 8) rect(c, 0, y, W, 1, C.line);
  c.globalAlpha = 1;
}

/* ---------- nine-slice ---------- */
let panelImg;
function panel() {
  if (panelImg) return panelImg;
  const cv = canvasOf(18, 18), x = cv.getContext('2d');
  x.fillStyle = C.ink; x.fillRect(0, 0, 18, 18);
  [[0, 0], [16, 0], [0, 16], [16, 16]].forEach(([a, b]) => x.clearRect(a, b, 2, 2));
  x.fillStyle = '#dfe4ff'; x.fillRect(2, 2, 14, 14);
  x.fillStyle = C.ink; [[2, 2], [14, 2], [2, 14], [14, 14]].forEach(([a, b]) => x.fillRect(a, b, 2, 2));
  x.fillStyle = C.mag; [[4, 4], [11, 4], [4, 11], [11, 11]].forEach(([a, b]) => x.fillRect(a, b, 3, 3));
  return (panelImg = cv);
}
function nine(c, img, x, y, w, h, b = 7) {
  const S = img.width, m = S - 2 * b;
  const xs = [[0, b, x, b], [b, m, x + b, w - 2 * b], [S - b, b, x + w - b, b]];
  const ys = [[0, b, y, b], [b, m, y + b, h - 2 * b], [S - b, b, y + h - b, b]];
  for (const [sx, sw, dx, dw] of xs) for (const [sy, sh, dy, dh] of ys) c.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh);
}

/* ---------- shadows ---------- */
const SHADE = 'rgba(14,15,38,.82)';
function castShadows(c, boxes, lx, ly, col = SHADE) {
  for (const [x, y, w, h] of boxes) {
    const pts = [[x, y], [x + w, y], [x + w, y + h], [x, y + h]];
    for (let i = 0; i < 4; i++) {
      const a = pts[i], b = pts[(i + 1) % 4], k = 30;
      poly(c, [a, b, [b[0] + (b[0] - lx) * k, b[1] + (b[1] - ly) * k], [a[0] + (a[0] - lx) * k, a[1] + (a[1] - ly) * k]], col);
    }
  }
}
function litFloor(c, lx, ly) {
  const g = c.createRadialGradient(lx, ly, 2, lx, ly, 120);
  g.addColorStop(0, '#99a2f2'); g.addColorStop(1, '#2f3370');
  c.fillStyle = g; c.fillRect(0, 0, W, H);
}
function blocks(c, boxes) { for (const [x, y, w, h] of boxes) { rect(c, x, y, w, h, C.stone); box(c, x, y, w, h, C.ink); rect(c, x + 2, y + 2, w - 4, 2, '#b9bedb'); } }
function lamp(c, x, y) { ell(c, x, y, 3, 3, C.sun); ring(c, x, y, 6, C.sun, [2, 2]); }

/* ---------- light ---------- */
function litScene(c, s) {
  rect(c, 0, 0, W, H, '#5d6fd6');
  ell(c, 34, 22, 14, 5, '#8fa0f0'); ell(c, 118, 14, 18, 5, '#8fa0f0');
  drawMap(c);
  tree(c, 146, MY + 32, 2);
  hero(c, walk(s.t), 16, MY + 40, 2);
}
function darkness(c, s, alpha, lights) {
  const b = buf(s, 'dark'), x = b.x;
  x.globalCompositeOperation = 'source-over';
  x.clearRect(0, 0, W, H);
  x.fillStyle = `rgba(8,8,26,${alpha})`; x.fillRect(0, 0, W, H);
  x.globalCompositeOperation = 'destination-out';
  for (const [lx, ly, r] of lights) {
    const g = x.createRadialGradient(lx, ly, 0, lx, ly, r);
    g.addColorStop(0, 'rgba(0,0,0,1)'); g.addColorStop(.5, 'rgba(0,0,0,.8)'); g.addColorStop(1, 'rgba(0,0,0,0)');
    x.fillStyle = g; x.fillRect(0, 0, W, H);
  }
  c.drawImage(b.cv, 0, 0);
  c.globalCompositeOperation = 'lighter';
  for (const [lx, ly, r] of lights) {
    const g = c.createRadialGradient(lx, ly, 0, lx, ly, r);
    g.addColorStop(0, 'rgba(255,212,71,.28)'); g.addColorStop(1, 'rgba(255,212,71,0)');
    c.fillStyle = g; c.fillRect(0, 0, W, H);
  }
  c.globalCompositeOperation = 'source-over';
}
let heightMap;
function heights() {
  if (heightMap) return heightMap;
  const hm = new Float32Array(W * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const row = Math.floor(y / 16), bx = mod(x + (row % 2) * 16, 32), by = y % 16;
    const d = Math.min(bx, 31 - bx, by, 15 - by);
    const n = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
    hm[y * W + x] = d < 1 ? 0 : Math.min(1, d / 3) + (n - Math.floor(n)) * .12;
  }
  return (heightMap = hm);
}

register({
  'sprite'(c, s) {
    checker(c, 0, 0, W, H, 10);
    const x = s.hover ? s.px - 24 : 56, y = s.hover ? s.py - 24 : 26 + Math.round(Math.sin(s.t * 3) * 2);
    spr(c, critter(0), x, y, { scale: 4 });
    box(c, x - 2, y - 2, 52, 52, C.mag);
  },
  'sprite-sheet'(c, s) {
    const f = Math.floor(s.t * 6) % 4;
    checker(c, 12, 22, 56, 56, 7);
    for (let i = 0; i < 4; i++) {
      const cx = 12 + (i % 2) * 28, cy = 22 + (i >> 1) * 28;
      spr(c, critter(i), cx + 2, cy + 2, { scale: 2 });
      box(c, cx, cy, 28, 28, C.line);
    }
    box(c, 12 + (f % 2) * 28, 22 + (f >> 1) * 28, 28, 28, C.mag);
    rect(c, 76, 49, 10, 2, C.white); poly(c, [[86, 46], [91, 50], [86, 54]], C.white);
    spr(c, critter(f), 100, 26, { scale: 4 });
  },
  'animation-frame'(c, s) {
    const fps = s.v.fps ?? 4, p = s.t * fps, f = Math.floor(p) % 4;
    spr(c, critter(f), 56, 6, { scale: 4 });
    for (let i = 0; i < 4; i++) {
      const x = 20 + i * 32;
      rect(c, x - 2, 64, 28, 28, i === f ? '#3a3e7c' : C.bg2);
      spr(c, critter(i), x, 66, { scale: 2 });
      if (i === f) { box(c, x - 2, 64, 28, 28, C.mag); rect(c, x - 2, 94, 28 * (p % 1), 2, C.mag); }
    }
  },
  'texture-atlas'(c, s) {
    const P = [
      [critter(0), 3, 0, 0], [critter(1), 2, 36, 0], [tile('grass'), 3, 36, 24], [tile('stone'), 3, 0, 36],
      [critter(3, 'moss'), 1, 60, 0], [tile('water'), 1, 60, 12], [tile('dirt'), 1, 24, 36], [tile('water'), 1, 24, 44],
    ];
    const X = 10, Y = 20;
    checker(c, X, Y, 72, 60, 6);
    P.forEach(([img, sc, x, y]) => spr(c, img, X + x, Y + y, { scale: sc }));
    const [img, sc, x, y] = P[Math.floor(s.t / 1.2) % 4], sz = img.width * sc;
    box(c, X + x, Y + y, sz, sz, C.mag);
    line(c, X + x + sz, Y + y + sz / 2, 108, 50, C.mag, [2, 2]);
    spr(c, img, 126 - img.width * 2, 50 - img.width * 2, { scale: 4 });
  },
  'pivot'(c, s) {
    ground(c);
    const feet = s.v.feet ?? true, rot = Math.sin(s.t * 2.2) * .7;
    const x = 80, y = feet ? GY : GY - 24;
    spr(c, critter(0), x, y, { scale: 4, rot, ox: 6, oy: feet ? 12 : 6 });
    ring(c, x, y, 6, C.mag); cross(c, x, y, C.mag, 4);
  },
  'nine-slice'(c, s) {
    const on = s.v.on ?? true;
    const w = Math.round(lerp(26, 120, (Math.sin(s.t * 1.1) + 1) / 2)), h = Math.round(lerp(24, 70, (Math.cos(s.t * .8) + 1) / 2));
    const x = 80 - (w >> 1), y = 50 - (h >> 1);
    if (on) {
      nine(c, panel(), x, y, w, h);
      for (const gx of [x + 7, x + w - 7]) line(c, gx + .5, y - 5, gx + .5, y + h + 5, C.mag, [2, 2]);
      for (const gy of [y + 7, y + h - 7]) line(c, x - 5, gy + .5, x + w + 5, gy + .5, C.mag, [2, 2]);
    } else c.drawImage(panel(), x, y, w, h);
  },
  'alpha'(c, s) {
    const a = s.v.alpha ?? .5;
    rect(c, 0, 0, W, H, '#5d6fd6'); drawMap(c);
    tree(c, 60, MY + 32, 2);
    const x = s.hover ? s.px : 48 + Math.sin(s.t) * 22;
    hero(c, walk(s.t), x, MY + 40, 3, false, { alpha: a });
    checker(c, 118, 8, 34, 12, 6); rect(c, 118, 8, 34, 12, `rgba(255,212,71,${a})`); box(c, 118, 8, 34, 12, C.ink);
  },
  'palette-swap'(c, s) {
    const pals = ['base', 'moss', 'sky', 'rose'], k = Math.floor(s.t / .9) % 4;
    ground(c, 62);
    hero(c, walk(s.t, pals[k]), 80, 62, 4);
    pals.forEach((p, i) => {
      const x = 26 + i * 30;
      ['k', 'y', 'w', 'p'].forEach((ch, j) => rect(c, x + j * 6, 76, 6, 8, ({ base: [C.ink, C.sun, C.white, '#ff7aa8'], moss: [C.ink, C.moss, '#d9ffe9', C.sun], sky: [C.ink, C.sky, C.white, C.mag], rose: ['#3a0f2e', '#ff7aa8', '#ffe3ee', C.white] })[p][j]));
      box(c, x - 1, 75, 26, 10, i === k ? C.mag : C.line);
    });
  },
  'texture-filtering'(c, s) {
    const f = Math.floor(s.t * 3) % 4;
    spr(c, critter(f), 10, 20, { scale: 5 });
    c.imageSmoothingEnabled = true; c.imageSmoothingQuality = 'high';
    spr(c, critter(f), 90, 20, { scale: 5 });
    c.imageSmoothingEnabled = false;
    line(c, 80.5, 8, 80.5, 92, C.line, [2, 2]);
  },

  'tile'(c, s) {
    rect(c, 0, 0, W, H, '#5d6fd6'); drawMap(c); gridLines(c);
    const i = clamp(Math.floor(s.px / 8), 0, 19), j = clamp(Math.floor((s.py - MY) / 8), 0, MAP.length - 1);
    const ch = MAP[j][i];
    box(c, i * 8 - 1, MY + j * 8 - 1, 10, 10, C.mag);
    checker(c, 6, 6, 32, 32, 8);
    if (ch !== '.') spr(c, tile(KIND[ch]), 6, 6, { scale: 4 });
    box(c, 5, 5, 34, 34, C.mag);
  },
  'tileset'(c, s) {
    const k = Math.floor(s.t / 1.3) % 4;
    rect(c, 0, 0, W, H, '#5d6fd6');
    drawMap(c, Infinity, kind => (kind === KINDS[k] ? 1 : .3));
    CELLS.forEach(([i, j, kind]) => { if (kind === KINDS[k]) box(c, i * 8, MY + j * 8, 8, 8, C.mag); });
    rect(c, 4, 4, 84, 24, C.ink);
    KINDS.forEach((kind, i) => { spr(c, tile(kind), 8 + i * 20, 8, { scale: 2 }); if (i === k) box(c, 7 + i * 20, 7, 18, 18, C.mag); });
  },
  'tilemap'(c, s) {
    const total = CELLS.length, n = Math.min(total, Math.floor((s.t % (total / 14 + 2.5)) * 14));
    rect(c, 0, 0, W, H, '#353a85'); gridLines(c, .6);
    drawMap(c, n);
    if (n < total) { const [i, j] = CELLS[n]; box(c, i * 8 - 1, MY + j * 8 - 1, 10, 10, C.mag); }
  },
  'autotile'(c, s) {
    const on = s.v.on ?? true, t = s.t * .6;
    rect(c, 0, 0, W, H, '#5d6fd6');
    for (let i = 0; i < 20; i++) {
      let h = 4 + 2 * Math.sin(i * .6 + t) + 1.5 * Math.sin(i * .23 - t * .7);
      if (s.hover) h += Math.max(0, 4 - Math.abs(i - s.px / 8)) * (1 - s.py / H) * 2;
      h = clamp(Math.round(h), 1, 11);
      for (let j = 0; j < h; j++) c.drawImage(tile(on && j === h - 1 ? 'grass' : 'dirt'), i * 8, H - 8 - j * 8);
    }
  },
  'parallax'(c, s) {
    const on = s.v.on ?? true, sc = s.t * 46, f = k => (on ? k : 1);
    rect(c, 0, 0, W, H, '#353a85');
    for (let k = 0; k < 4; k++) { const x = mod(k * 80 - sc * f(.12), 320) - 80; poly(c, [[x, GY], [x + 44, 22 + (k % 2) * 12], [x + 96, GY]], '#454b9c'); }
    for (let k = 0; k < 5; k++) { const x = mod(k * 56 - sc * f(.4), 280) - 50; ell(c, x, GY + 2, 36, 20 + (k % 3) * 4, '#5560c0'); }
    for (let k = 0; k < 3; k++) tree(c, mod(k * 90 - sc, 270) - 30, GY, 2);
    const o = -mod(sc, 8);
    for (let i = 0; i < 22; i++) { c.drawImage(tile('grass'), Math.round(i * 8 + o), GY); c.drawImage(tile('dirt'), Math.round(i * 8 + o), GY + 8); c.drawImage(tile('dirt'), Math.round(i * 8 + o), GY + 16); }
    hero(c, walk(s.t), 60, GY, 2);
  },
  'y-sort'(c, s) {
    const on = s.v.on ?? true;
    rect(c, 0, 0, W, H, '#2f7d62');
    for (let i = 0; i < 24; i++) rect(c, (i * 37) % W, (i * 53) % H, 2, 1, C.moss);
    const x = s.hover ? s.px : 80 + Math.cos(s.t) * 34, y = s.hover ? s.py + 12 : 60 + Math.sin(s.t) * 18;
    const T = () => { ell(c, 80, 60, 12, 4, 'rgba(14,15,38,.35)'); tree(c, 80, 60, 2); };
    const K = () => { ell(c, x, y, 9, 3, 'rgba(14,15,38,.35)'); hero(c, walk(s.t), x, y, 2, Math.sin(s.t) > 0); };
    if (on && y < 60) { K(); T(); } else { T(); K(); }
    if (on) { line(c, 60, 60.5, 100, 60.5, C.mag, [2, 2]); rect(c, x - 3, y, 7, 1, C.mag); }
  },
  'draw-order'(c, s) {
    const cols = [C.sun, C.moss, C.sky], k = Math.floor(s.t / 1.4) % 3;
    for (let n = 0; n < 3; n++) {
      const i = (n + k) % 3, x = 38 + i * 20, y = 20 + i * 13;
      rect(c, x + 3, y + 3, 46, 34, 'rgba(14,15,38,.5)');
      rect(c, x, y, 46, 34, cols[i]); box(c, x, y, 46, 34, C.ink);
      for (let p = 0; p <= n; p++) rect(c, x + 4 + p * 6, y + 4, 4, 4, C.ink);
    }
  },
  'isometric'(c, s) {
    const tw = 22, th = 11, ox = 80, oy = 16, N = 6;
    const at = (i, j) => [ox + (i - j) * tw / 2, oy + (i + j) * th / 2];
    const dia = (x, y, col) => poly(c, [[x, y], [x + tw / 2, y + th / 2], [x, y + th], [x - tw / 2, y + th / 2]], col);
    const u = (s.px - ox) / (tw / 2), v = (s.py - oy) / (th / 2);
    const hi = clamp(Math.floor((u + v) / 2), 0, N - 1), hj = clamp(Math.floor((v - u) / 2), 0, N - 1);
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
      const [x, y] = at(i, j);
      dia(x, y, i === hi && j === hj ? C.mag : (i + j) % 2 ? C.moss : C.leaf);
      if (i === 4 && j === 1) {
        poly(c, [[x - tw / 2, y + th / 2 - 10], [x, y + th - 10], [x, y + th], [x - tw / 2, y + th / 2]], C.stone2);
        poly(c, [[x + tw / 2, y + th / 2 - 10], [x, y + th - 10], [x, y + th], [x + tw / 2, y + th / 2]], '#55597f');
        dia(x, y - 10, C.stone);
      }
      if (i === hi && j === hj) spr(c, critter(0), x - 6, y + th / 2 - 11);
    }
  },

  'shadow'(c, s) {
    rect(c, 0, 0, W, H, '#3a3f8c');
    const h = Math.abs(Math.sin(s.t * 2.5)) * 24;
    ell(c, 40, 82, 11 - h * .2, 3.5 - h * .06, 'rgba(14,15,38,.55)');
    hero(c, critter(0), 40, 84 - h, 2);
    hero(c, critter(0), 120, 84 - h, 2);
    line(c, 80.5, 8, 80.5, 92, C.line, [2, 2]);
  },
  'blob-shadow'(c, s) {
    ground(c, 62);
    const h = s.hover ? clamp(78 - s.py, 0, 44) : Math.abs(Math.sin(s.t * 2)) * 40, k = 1 - h / 70;
    ell(c, 80, 80, 17 * k, 4.5 * k, `rgba(14,15,38,${.35 + .4 * k})`);
    hero(c, critter(0), 80, 81 - h, 3);
  },
  'drop-shadow'(c, s) {
    rect(c, 0, 0, W, H, '#4a50a8');
    const dx = Math.round(s.hover ? (s.px - 80) / 9 : 4 + Math.cos(s.t) * 3), dy = Math.round(s.hover ? (s.py - 50) / 7 : 4 + Math.sin(s.t) * 2);
    rect(c, 18 + dx, 34 + dy, 54, 32, 'rgba(14,15,38,.5)');
    rect(c, 18, 34, 54, 32, '#dfe4ff'); box(c, 18, 34, 54, 32, C.ink); rect(c, 24, 42, 30, 3, C.ink); rect(c, 24, 50, 42, 3, C.stone); rect(c, 24, 57, 20, 3, C.stone);
    spr(c, critter(0, 'shade'), 94 + dx, 30 + dy, { scale: 4, alpha: .5 });
    spr(c, critter(0), 94, 30, { scale: 4 });
  },
  'cast-shadow'(c, s) {
    ground(c, 62);
    const lx = s.hover ? s.px : 80 + Math.sin(s.t * .7) * 66, ly = s.hover ? Math.min(s.py, 52) : 14 + Math.abs(Math.sin(s.t * .7)) * 16;
    const fx = 80, fy = 70, hl = Math.max(10, fy - ly), sk = clamp((fx - lx) / hl, -2.2, 2.2), len = clamp(26 / hl, .25, .8);
    c.save(); c.globalAlpha = .55;
    c.transform(3, 0, -3 * sk * len, -3 * len, fx - 18 + 36 * sk * len, fy + 36 * len - 1);
    c.drawImage(critter(0, 'shade'), 0, 0);
    c.restore();
    hero(c, critter(0), fx, fy, 3);
    lamp(c, lx, ly);
  },
  'shadow-casting'(c, s) {
    const B = [[38, 22, 18, 18], [100, 16, 14, 28], [66, 62, 30, 12], [24, 64, 12, 12], [126, 62, 14, 14]];
    litFloor(c, s.px, s.py); castShadows(c, B, s.px, s.py); blocks(c, B); lamp(c, s.px, s.py);
  },
  'soft-shadow'(c, s) {
    const on = s.v.on ?? true, B = [[66, 38, 26, 22]], R = 9;
    const lx = s.hover ? s.px : 80 + Math.cos(s.t * .8) * 50, ly = s.hover ? s.py : 50 + Math.sin(s.t * .8) * 30;
    litFloor(c, lx, ly);
    if (on) for (let i = 0; i < 14; i++) castShadows(c, B, lx + Math.cos(i * .449) * R, ly + Math.sin(i * .449) * R, 'rgba(14,15,38,.13)');
    else castShadows(c, B, lx, ly);
    blocks(c, B);
    ell(c, lx, ly, on ? R : 2, on ? R : 2, C.sun);
  },

  'point-light'(c, s) {
    litScene(c, s);
    darkness(c, s, .93, [[s.px, s.py, 44 + Math.sin(s.t * 13) * 1.5]]);
  },
  'ambient-light'(c, s) {
    const a = s.v.ambient ?? .3;
    litScene(c, s);
    rect(c, 103, MY + 14, 2, 10, C.dirt2); rect(c, 102, MY + 10, 4, 4, C.sun);
    darkness(c, s, .95 * (1 - a), [[104, MY + 12, 30 + Math.sin(s.t * 11) * 1.5]]);
  },
  'normal-map'(c, s) {
    const on = s.v.on ?? true, b = buf(s, 'n'), hm = heights();
    const img = (s.m.img ||= b.x.createImageData(W, H)), d = img.data, lx = s.px, ly = s.py, lz = 22;
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const i = y * W + x, h = hm[i];
      let nx = 0, ny = 0;
      if (on) { nx = (hm[i - (x > 0)] - hm[i + (x < W - 1)]) * 2.4; ny = (hm[i - (y > 0) * W] - hm[i + (y < H - 1) * W]) * 2.4; }
      const nl = Math.hypot(nx, ny, 1), dx = lx - x, dy = ly - y, dl = Math.hypot(dx, dy, lz);
      const I = .16 + Math.max(0, (nx * dx + ny * dy + lz) / (nl * dl)) * clamp(1.25 - dl / 110) * 1.25;
      const m = h < .2 ? [84, 80, 112] : [196, 104, 80], o = i * 4;
      d[o] = m[0] * I; d[o + 1] = m[1] * I; d[o + 2] = m[2] * I; d[o + 3] = 255;
    }
    b.x.putImageData(img, 0, 0);
    c.drawImage(b.cv, 0, 0);
    lamp(c, lx, ly);
  },
  'additive-blending'(c, s) {
    const on = s.v.on ?? true;
    rect(c, 0, 0, W, H, '#14152f');
    c.globalCompositeOperation = on ? 'lighter' : 'source-over';
    [['255,93,108', 0], ['62,213,152', 2.09], ['111,168,255', 4.19]].forEach(([rgb, ph]) => {
      const r = 15 + Math.sin(s.t * .9) * 9, x = 80 + Math.cos(s.t * .8 + ph) * r * 1.3, y = 50 + Math.sin(s.t * .8 + ph) * r;
      const g = c.createRadialGradient(x, y, 0, x, y, 30);
      g.addColorStop(0, `rgba(${rgb},1)`); g.addColorStop(.55, `rgba(${rgb},.85)`); g.addColorStop(1, `rgba(${rgb},0)`);
      c.fillStyle = g; c.fillRect(0, 0, W, H);
    });
    c.globalCompositeOperation = 'source-over';
  },
  'bloom'(c, s) {
    const on = s.v.on ?? true, L = [26, 80, 134];
    rect(c, 0, 0, W, H, '#14152f');
    for (let i = 0; i < 16; i++) rect(c, (i * 47) % W, (i * 29) % 56, 1, 1, C.white);
    ground(c);
    const glow = x => { L.forEach((lx, i) => { rect(x, lx - 3, 34, 7, 8, i === 1 ? C.mag : C.sun); }); rect(x, 118, 10, 8, 8, C.white); };
    if (on) {
      const b = buf(s, 'b', 40, 25);
      b.x.setTransform(1, 0, 0, 1, 0, 0); b.x.clearRect(0, 0, 40, 25); b.x.setTransform(.25, 0, 0, .25, 0, 0);
      glow(b.x);
      c.save(); c.imageSmoothingEnabled = true; c.imageSmoothingQuality = 'high'; c.globalCompositeOperation = 'lighter';
      c.globalAlpha = .85 + Math.sin(s.t * 5) * .1;
      c.drawImage(b.cv, -6, -6, W + 12, H + 12); c.drawImage(b.cv, -18, -14, W + 36, H + 28);
      c.restore();
    }
    L.forEach(lx => { rect(c, lx, 42, 1, GY - 42, C.stone2); });
    glow(c);
    hero(c, walk(s.t), 54, GY, 2);
  },
});
