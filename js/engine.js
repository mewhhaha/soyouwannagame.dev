// Tiny pixel-demo engine: a 160x100 logical stage, one shared animation loop,
// and a handful of drawing helpers every demo uses.
export const W = 160, H = 100, SCALE = 2, GY = 78;

export const C = {
  bg: '#20224a', bg2: '#2b2e63', line: '#41468a', ink: '#0e0f26', white: '#f3f4ff',
  mag: '#ff2bd6', sun: '#ffd447', moss: '#3ed598', sky: '#6fa8ff', red: '#ff5d6c',
  dirt: '#9a6348', dirt2: '#7c4c3a', stone: '#8d93b8', stone2: '#6d7299', leaf: '#2aa877', water: '#3f7fe0',
};

export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
export const lerp = (a, b, t) => a + (b - a) * t;
export const ease = {
  linear: t => t,
  inOut: t => (t < .5 ? 2 * t * t : 1 - (-2 * t + 2) ** 2 / 2),
  out: t => 1 - (1 - t) ** 3,
  back: t => 1 + 2.7 * (t - 1) ** 3 + 1.7 * (t - 1) ** 2,
};
export const pingpong = t => { const f = t % 2; return f < 1 ? f : 2 - f; };

export function canvasOf(w, h) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  return c;
}

/* ---------- the critter ---------- */
const BODY = [
  '..kk....kk..',
  '.kyyk..kyyk.',
  '.kyyykkyyyk.',
  '.kyyyyyyyyk.',
  'kyyyyyyyyyyk',
  'kywkyyyywkyk',
  'kyyyyyyyyyyk',
  'kyyyyppyyyyk',
  '.kyyyyyyyyk.',
  '.kywwwwwwyk.',
];
const LEGS = [
  ['..kyk..kyk..', '..kkk..kkk..'],
  ['.kyk....kyk.', '.kkk....kkk.'],
  ['..kyk..kyk..', '..kkk..kkk..'],
  ['...kyk.kyk..', '...kkk.kkk..'],
];
export const PALS = {
  base: { k: C.ink, y: C.sun, w: C.white, p: '#ff7aa8' },
  moss: { k: C.ink, y: C.moss, w: '#d9ffe9', p: C.sun },
  sky: { k: C.ink, y: C.sky, w: C.white, p: C.mag },
  rose: { k: '#3a0f2e', y: '#ff7aa8', w: '#ffe3ee', p: C.white },
  shade: { k: C.ink, y: C.ink, w: C.ink, p: C.ink },
  white: { k: C.white, y: C.white, w: C.white, p: C.white },
  mag: { k: C.mag, y: C.mag, w: C.mag, p: C.mag },
};
const baked = new Map();
export function critter(frame = 0, pal = 'base') {
  const key = frame + pal;
  if (baked.has(key)) return baked.get(key);
  const rows = [...BODY, ...LEGS[frame % 4]];
  const cv = canvasOf(12, 12), x = cv.getContext('2d'), p = PALS[pal];
  rows.forEach((row, j) => [...row].forEach((ch, i) => {
    if (ch !== '.') { x.fillStyle = p[ch]; x.fillRect(i, j, 1, 1); }
  }));
  baked.set(key, cv);
  return cv;
}

/* ---------- drawing helpers ---------- */
export function rect(c, x, y, w, h, col) { c.fillStyle = col; c.fillRect(Math.round(x), Math.round(y), Math.round(w), Math.round(h)); }
export function box(c, x, y, w, h, col) {
  c.strokeStyle = col; c.lineWidth = 1;
  c.strokeRect(Math.round(x) + .5, Math.round(y) + .5, Math.round(w) - 1, Math.round(h) - 1);
}
export function line(c, x1, y1, x2, y2, col, dash) {
  c.strokeStyle = col; c.lineWidth = 1; c.setLineDash(dash || []);
  c.beginPath(); c.moveTo(x1, y1); c.lineTo(x2, y2); c.stroke(); c.setLineDash([]);
}
export function ell(c, cx, cy, rx, ry, col) {
  c.fillStyle = col; c.beginPath(); c.ellipse(cx, cy, Math.max(.1, rx), Math.max(.1, ry), 0, 0, 7); c.fill();
}
export function ring(c, cx, cy, r, col, dash) {
  c.strokeStyle = col; c.lineWidth = 1; c.setLineDash(dash || []);
  c.beginPath(); c.arc(cx, cy, Math.max(.1, r), 0, 7); c.stroke(); c.setLineDash([]);
}
export function poly(c, pts, col) {
  c.fillStyle = col; c.beginPath();
  pts.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  c.closePath(); c.fill();
}
export function checker(c, x, y, w, h, s = 8) {
  for (let j = 0; j < h; j += s) for (let i = 0; i < w; i += s)
    rect(c, x + i, y + j, Math.min(s, w - i), Math.min(s, h - j), ((i + j) / s) % 2 ? '#3a3e7c' : '#30336c');
}
export function cross(c, x, y, col = C.mag, r = 3) { rect(c, x - r, y, r * 2 + 1, 1, col); rect(c, x, y - r, 1, r * 2 + 1, col); }
export function ground(c, y = GY) { rect(c, 0, y, W, H - y, C.bg2); rect(c, 0, y, W, 1, C.line); }

// Draw an image scaled in whole pixels. o: scale, sx, sy, flip, alpha, rot, ox, oy (pivot in source pixels)
export function spr(c, img, x, y, o = {}) {
  const sx = (o.sx ?? o.scale ?? 1), sy = (o.sy ?? o.scale ?? 1);
  const ox = o.ox ?? 0, oy = o.oy ?? 0;
  c.save();
  if (o.alpha != null) c.globalAlpha *= o.alpha;
  c.translate(Math.round(x), Math.round(y));
  if (o.rot) c.rotate(o.rot);
  c.scale(o.flip ? -sx : sx, sy);
  c.drawImage(img, -ox, -oy);
  c.restore();
}

/* ---------- tiles ---------- */
const tileCache = {};
export function tile(kind) {
  if (tileCache[kind]) return tileCache[kind];
  const cv = canvasOf(8, 8), x = cv.getContext('2d');
  const f = (col, a, b, w = 1, h = 1) => { x.fillStyle = col; x.fillRect(a, b, w, h); };
  if (kind === 'grass') {
    f(C.dirt, 0, 0, 8, 8); f(C.dirt2, 1, 5); f(C.dirt2, 5, 4); f(C.dirt2, 3, 7);
    f(C.moss, 0, 0, 8, 3); f(C.leaf, 0, 2, 8, 1); f(C.moss, 1, 3); f(C.moss, 4, 3); f(C.moss, 6, 3);
  } else if (kind === 'dirt') {
    f(C.dirt, 0, 0, 8, 8); f(C.dirt2, 1, 1); f(C.dirt2, 5, 2); f(C.dirt2, 2, 5); f(C.dirt2, 6, 6);
  } else if (kind === 'stone') {
    f(C.stone, 0, 0, 8, 8); f(C.stone2, 0, 3, 8, 1); f(C.stone2, 0, 7, 8, 1); f(C.stone2, 3, 0, 1, 3); f(C.stone2, 6, 4, 1, 3);
  } else if (kind === 'water') {
    f(C.water, 0, 0, 8, 8); f(C.sky, 1, 2, 3, 1); f(C.sky, 5, 5, 2, 1);
  }
  return (tileCache[kind] = cv);
}
export function tree(c, x, y, s = 1, dim) {
  rect(c, x - 1 * s, y - 6 * s, 3 * s, 6 * s, dim || C.dirt2);
  rect(c, x - 5 * s, y - 14 * s, 11 * s, 9 * s, dim || C.leaf);
  rect(c, x - 3 * s, y - 17 * s, 7 * s, 4 * s, dim || C.leaf);
  if (!dim) { rect(c, x - 3 * s, y - 13 * s, 3 * s, 2 * s, C.moss); rect(c, x + 1 * s, y - 16 * s, 2 * s, 1 * s, C.moss); }
}

// A side-on strip of world, WORLD px wide, used by the camera demos.
export const WORLD = 420;
export const TREES = [30, 95, 150, 215, 262, 330, 395];
export function drawWorld(c, gy = GY, cull) {
  for (let i = 0; i < WORLD; i += 8) { c.drawImage(tile('grass'), i, gy); c.drawImage(tile('dirt'), i, gy + 8); c.drawImage(tile('dirt'), i, gy + 16); }
  TREES.forEach((x, i) => {
    const seen = !cull || cull(x);
    tree(c, x, gy, 1 + (i % 2), seen ? null : C.line);
  });
  [60, 180, 300, 360].forEach(x => { if (!cull || cull(x)) { rect(c, x, gy - 3, 5, 3, C.stone); rect(c, x + 1, gy - 4, 3, 1, C.stone); } });
}

/* ---------- runner ---------- */
const DEMOS = {};
export function register(map) { Object.assign(DEMOS, map); }
export const hasDemo = id => id in DEMOS;

const live = new Set();
let raf = 0, last = 0;
export const errors = [];

function frame(now) {
  raf = 0;
  const dt = Math.min(.05, (now - last) / 1000 || 0);
  last = now;
  for (const inst of live) { inst.t += dt; inst.draw(dt); }
  if (live.size) raf = requestAnimationFrame(frame);
}
function kick() { if (!raf && live.size) { last = performance.now(); raf = requestAnimationFrame(frame); } }

const motionOK = () => !matchMedia('(prefers-reduced-motion: reduce)').matches;

export function mount(canvas, id, { values = {}, start = 0 } = {}) {
  canvas.width = W * SCALE; canvas.height = H * SCALE;
  const ctx = canvas.getContext('2d');
  const state = { t: start, dt: 0, px: W / 2, py: H / 2, hover: false, v: values, m: {} };
  let visible = false, playing = motionOK(), dead = false;

  const inst = {
    get t() { return state.t; }, set t(v) { state.t = v; },
    draw(dt = 0) {
      state.dt = dt;
      if (!state.hover) { // a gentle default path so every demo moves without a pointer
        state.px = W / 2 + Math.cos(state.t * .7) * 52;
        state.py = H / 2 + Math.sin(state.t * 1.1) * 26;
      }
      ctx.setTransform(SCALE, 0, 0, SCALE, 0, 0);
      ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
      ctx.imageSmoothingEnabled = false;
      rect(ctx, 0, 0, W, H, C.bg);
      try { DEMOS[id](ctx, state); }
      catch (e) {
        if (!inst.failed) { inst.failed = true; errors.push(`${id}: ${e.message}`); console.error(id, e); }
        ctx.setTransform(SCALE, 0, 0, SCALE, 0, 0); rect(ctx, 0, 0, W, 4, C.red);
      }
    },
  };
  const sync = () => {
    if (!dead && visible && playing) { live.add(inst); kick(); } else live.delete(inst);
  };
  const point = e => {
    const r = canvas.getBoundingClientRect();
    state.px = clamp((e.clientX - r.left) / r.width) * W;
    state.py = clamp((e.clientY - r.top) / r.height) * H;
    state.hover = true;
    if (!playing) inst.draw(0);
  };
  canvas.addEventListener('pointermove', point);
  canvas.addEventListener('pointerdown', point);
  canvas.addEventListener('pointerleave', () => { state.hover = false; });

  inst.draw(0);
  return {
    setVisible(v) { visible = v; sync(); },
    setPlaying(v) { playing = v; sync(); if (!v) inst.draw(0); },
    get playing() { return playing; },
    set(key, val) { state.v[key] = val; if (!playing) inst.draw(0); },
    destroy() { dead = true; sync(); },
  };
}
