// Demos: camera, motion, collision, pixel look.
import { W, H, GY, C, clamp, lerp, ease, pingpong, critter, rect, box, line, ell, ring, poly, cross, ground, spr, tile, drawWorld, WORLD, TREES, register } from './engine.js';
import { buf, walk, mod, hero } from './demos-a.js';

const SKY = '#5d6fd6';
// Draw world-space things through a camera at camX, clipped to the area below y0.
function view(c, camX, y0, fn) {
  c.save(); c.beginPath(); c.rect(0, y0, W, H - y0); c.clip();
  rect(c, 0, y0, W, H - y0, SKY);
  c.translate(-Math.round(camX), 0); fn(); c.restore();
}
const camClamp = x => clamp(x, 0, WORLD - W);
const hitRect = (a, b) => a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3];
const mix = (a, b, t) => `rgb(${a.map((v, i) => Math.round(lerp(v, b[i], t))).join(',')})`;

register({
  'camera'(c, s) {
    const wx = WORLD / 2 + Math.sin(s.t * .5) * 170, flip = Math.cos(s.t * .5) < 0, cam = camClamp(wx - 80);
    c.save(); c.translate(10, 6); c.scale(1 / 3, 1 / 3);
    rect(c, 0, 0, WORLD, 84, SKY); drawWorld(c, 60); hero(c, critter(0), wx, 60, 3, flip);
    c.restore();
    box(c, 10 + cam / 3, 6, W / 3, 28, C.mag);
    line(c, 10 + cam / 3, 34, 0, 42, C.mag, [2, 2]); line(c, 10 + cam / 3 + W / 3, 34, W, 42, C.mag, [2, 2]);
    view(c, cam, 42, () => { drawWorld(c, 80); hero(c, walk(s.t), wx, 80, 2, flip); });
    box(c, 0, 42, W, 58, C.mag);
  },
  'camera-follow'(c, s) {
    const smooth = s.v.smooth ?? true, stops = [120, 300, 190, 330, 90];
    const m = s.m, target = stops[Math.floor(s.t / 1.7) % stops.length];
    m.x ??= stops[0]; m.cam ??= m.x - 80;
    const step = clamp(target - m.x, -170 * s.dt, 170 * s.dt);
    m.x += step; if (step) m.flip = step < 0;
    m.cam = smooth ? lerp(m.cam, m.x - 80, 1 - Math.exp(-s.dt * 3.5)) : m.x - 80;
    view(c, camClamp(m.cam), 0, () => { drawWorld(c); hero(c, step ? walk(s.t * 2) : critter(0), m.x, GY, 2, m.flip); });
    line(c, 80.5, 10, 80.5, GY, C.mag, [2, 2]);
  },
  'dead-zone'(c, s) {
    const m = s.m, x = 210 + Math.sin(s.t * .9) * 70 + Math.sin(s.t * .37) * 60, L = 52, R = 108;
    m.cam ??= x - 80;
    if (x - m.cam < L) m.cam = x - L;
    if (x - m.cam > R) m.cam = x - R;
    const flip = Math.cos(s.t * .9) * 63 + Math.cos(s.t * .37) * 22 < 0;
    view(c, camClamp(m.cam), 0, () => { drawWorld(c); hero(c, walk(s.t), x, GY, 2, flip); });
    const edge = x - m.cam <= L + .5 || x - m.cam >= R - .5;
    c.globalAlpha = .18; rect(c, L, 36, R - L, GY - 36, edge ? C.mag : C.white); c.globalAlpha = 1;
    c.strokeStyle = C.mag; c.setLineDash([3, 2]); c.strokeRect(L + .5, 36.5, R - L - 1, GY - 37); c.setLineDash([]);
  },
  'screen-shake'(c, s) {
    const k = s.v.strength ?? 4, tl = s.t % 1.6, air = .8;
    const h = tl < air ? 46 * 4 * (tl / air) * (1 - tl / air) : 0;
    const amp = tl >= air ? k * Math.exp(-(tl - air) * 6) : 0;
    c.save(); c.translate(Math.round(Math.sin(s.t * 91) * amp), Math.round(Math.cos(s.t * 73) * amp));
    view(c, 130, -10, () => {
      rect(c, 120, -10, 180, 10, SKY); drawWorld(c);
      hero(c, critter(0), 210, GY - h, 3);
      if (tl >= air && tl < air + .3) { const d = (tl - air) * 60; rect(c, 190 - d, GY - 3, 4, 3, C.white); rect(c, 226 + d, GY - 3, 4, 3, C.white); }
    });
    c.restore();
  },
  'culling'(c, s) {
    const k = W / WORLD, cam = s.hover ? camClamp(s.px / k - 80) : (WORLD - W) * pingpong(s.t * .22);
    const seen = x => x > cam - 8 && x < cam + W + 8;
    c.save(); c.translate(0, 14); c.scale(k, k);
    rect(c, 0, 0, WORLD, 150, '#2a2d60'); rect(c, cam, 0, W, 150, SKY);
    drawWorld(c, 110, seen);
    hero(c, walk(s.t), cam + 80, 110, 2);
    c.restore();
    box(c, cam * k, 14, W * k, 150 * k, C.mag);
    TREES.forEach((x, i) => rect(c, 50 + i * 9, 84, 6, 6, seen(x) ? C.moss : C.line));
  },

  'delta-time'(c, s) {
    const tt = s.t % 4, cyc = Math.floor(s.t / 4), slow = tt >= 2;
    const frames = cyc * 144 + Math.floor(slow ? 120 + (tt - 2) * 12 : tt * 60);
    const tq = slow ? cyc * 4 + Math.floor(tt * 12) / 12 : s.t;
    const tri = v => 126 - Math.abs(mod(v, 252) - 126);
    rect(c, 0, 0, W, 10, C.ink);
    for (let i = 0; i < (slow ? 12 : 60); i++) rect(c, 4 + i * (slow ? 12.6 : 2.52), 3, slow ? 9 : 1.6, 4, slow ? C.red : C.moss);
    rect(c, 0, 48, W, 1, C.line); rect(c, 0, 90, W, 1, C.line);
    hero(c, critter(Math.floor(frames / 8) % 4, 'rose'), 16 + tri(frames * .55), 48, 2);
    hero(c, critter(Math.floor(tq * 7.5) % 4, 'moss'), 16 + tri(tq * 33), 90, 2);
  },
  'lerp'(c, s) {
    const A = [24, 62], B = [136, 30], t = s.hover ? clamp((s.px - 24) / 112) : ease.inOut(pingpong(s.t * .45));
    line(c, A[0], A[1], B[0], B[1], C.line, [3, 3]);
    ring(c, A[0], A[1], 5, C.sky); ring(c, B[0], B[1], 5, C.sky);
    spr(c, critter(0), lerp(A[0], B[0], t) - 12, lerp(A[1], B[1], t) - 12, { scale: 2 });
    rect(c, 24, 87, 112, 2, C.line); rect(c, 24, 87, 112 * t, 2, C.mag); rect(c, 22 + 112 * t, 83, 4, 10, C.mag);
  },
  'easing'(c, s) {
    const u = clamp((s.t % 2.6) / 1.9);
    [[ease.linear, C.sun], [ease.inOut, C.moss], [ease.back, C.sky]].forEach(([f, col], i) => {
      const y = 20 + i * 30;
      rect(c, 6, y - 10, 26, 20, C.bg2);
      for (let k = 0; k <= 24; k++) rect(c, 7 + k, y + 7 - f(k / 24) * 13, 1, 1, C.white);
      rect(c, 7 + u * 24, y - 10, 1, 20, C.mag);
      rect(c, 44, y, 106, 1, C.line);
      ell(c, 46 + f(u) * 96, y, 5, 5, col);
    });
  },
  'tween'(c, s) {
    const raw = clamp((s.t % 3.2) / 2.2), u = ease.inOut(raw);
    const sq = (x, y, sz, rot, col, stroke) => {
      c.save(); c.translate(x, y); c.rotate(rot);
      if (stroke) { c.strokeStyle = col; c.setLineDash([2, 2]); c.strokeRect(-sz / 2, -sz / 2, sz, sz); c.setLineDash([]); }
      else { c.fillStyle = col; c.fillRect(-sz / 2, -sz / 2, sz, sz); }
      c.restore();
    };
    sq(28, 58, 12, 0, C.line, true); sq(124, 36, 30, Math.PI / 2, C.line, true);
    sq(lerp(28, 124, u), lerp(58, 36, u), lerp(12, 30, u), u * Math.PI / 2, mix([111, 168, 255], [255, 212, 71], u));
    rect(c, 24, 88, 112, 1, C.line); rect(c, 22, 85, 4, 7, C.white); rect(c, 134, 85, 4, 7, C.white);
    rect(c, 23 + raw * 112, 83, 2, 11, C.mag);
  },
  'squash-and-stretch'(c, s) {
    const on = s.v.on ?? true, tt = s.t % 1, h = 46 * 4 * tt * (1 - tt), near = Math.min(tt, 1 - tt) / .1;
    let sy = 1;
    if (on) sy = near < 1 ? lerp(.6, 1.22, near) : lerp(1.22, .96, 1 - Math.abs(1 - 2 * tt) / .8);
    ground(c, 66);
    ell(c, 80, 82, 16 * (1 - h / 90), 4 * (1 - h / 90), 'rgba(14,15,38,.55)');
    spr(c, critter(0), 80, 83 - h, { sx: 3 / sy, sy: 3 * sy, ox: 6, oy: 12 });
  },
  'gravity'(c, s) {
    const g = s.v.g ?? 600, v0 = 150, air = 2 * v0 / g, T = air + .5, tt = s.t % T, vx = 84 / air;
    const at = t => [34 + vx * t, GY - (v0 * t - g * t * t / 2)];
    ground(c);
    for (let k = 0; k <= 16; k++) { const [x, y] = at(air * k / 16); rect(c, x, y - 12, 1, 1, C.line); }
    const t = Math.min(tt, air), [x, y] = at(t);
    hero(c, critter(0), x, y, 2);
    if (tt < air) {
      const vy = v0 - g * t, ex = x + vx * .1, ey = y - 12 - vy * .14;
      line(c, x, y - 12, ex, ey, C.mag); rect(c, ex - 1, ey - 1, 3, 3, C.mag);
    }
  },
  'coyote-time'(c, s) {
    const on = s.v.on ?? true, t = s.t % 3.2, x = 8 + 50 * t, EDGE = 1.08, PRESS = 1.2, AIR = .8;
    rect(c, 0, 60, 60, 40, C.bg2); rect(c, 0, 60, 60, 1, C.line); rect(c, 104, 60, 56, 40, C.bg2); rect(c, 104, 60, 56, 1, C.line);
    let y = 60;
    if (on) { const j = t - PRESS; if (j > 0 && j < AIR) y = 60 - (110 * j - 137.5 * j * j); }
    else if (t > EDGE) y = 60 + 320 * (t - EDGE) ** 2;
    hero(c, y === 60 && t < 2.9 ? walk(s.t) : critter(1), x, y, 2);
    if (on && t > EDGE && t < EDGE + .2) { rect(c, x - 10, y - 32, 20, 3, C.ink); rect(c, x - 10, y - 32, 20 * (1 - (t - EDGE) / .2), 3, C.moss); }
    rect(c, 6, 6, 12, 12, t > PRESS && t < PRESS + .25 ? C.mag : C.line); box(c, 6, 6, 12, 12, C.white);
    line(c, 60.5, 60, 60.5, 100, C.mag, [2, 2]);
  },
  'hit-stop'(c, s) {
    const on = s.v.on ?? true, tl = s.t % 2.4, F = .22, frozen = on && tl >= 1 && tl < 1 + F;
    const te = on ? (tl < 1 ? tl : tl < 1 + F ? 1 : tl - F) : tl, a = Math.max(0, te - 1);
    ground(c);
    const ax = te < 1 ? 20 + 54 * te ** 3 : Math.max(58, 74 - a * 40);
    hero(c, critter(te < 1 ? 1 : 0, frozen ? 'white' : 'base'), ax, GY, 2);
    hero(c, critter(0, frozen ? 'white' : 'rose'), 98 + a * 110, GY - Math.max(0, 70 * a - 120 * a * a), 2, true, { rot: 0 });
    if (frozen) { cross(c, 86, GY - 12, C.mag, 9); cross(c, 86, GY - 12, C.white, 5); }
  },
  'particles'(c, s) {
    const p = (s.m.p ||= []), ex = s.hover ? s.px : 80 + Math.sin(s.t) * 30, ey = s.hover ? s.py : 66;
    const step = dt => {
      for (let i = 0; i < 3; i++) p.push({ x: ex, y: ey, vx: Math.random() * 60 - 30, vy: -50 - Math.random() * 50, life: 1 });
      for (const q of p) { q.vy += 170 * dt; q.x += q.vx * dt; q.y += q.vy * dt; q.life -= dt * .9; }
      for (let i = p.length - 1; i >= 0; i--) if (p[i].life <= 0) p.splice(i, 1);
    };
    if (s.dt) step(s.dt); else if (!p.length) for (let i = 0; i < 40; i++) step(.03);
    for (const q of p) { c.globalAlpha = clamp(q.life * 1.5); rect(c, q.x, q.y, 2, 2, q.life > .65 ? C.white : q.life > .35 ? C.sun : C.mag); }
    c.globalAlpha = 1;
    ring(c, ex, ey, 5, C.line, [2, 2]); cross(c, Math.round(ex), Math.round(ey), C.white, 2);
  },
  'trail'(c, s) {
    const h = (s.m.h ||= []);
    const pos = t => (s.hover ? [s.px, s.py] : [80 + Math.cos(t * 2) * 54, 50 + Math.sin(t * 3.1) * 30]);
    if (s.dt) h.push(pos(s.t)); else if (!h.length) for (let i = 16; i > 0; i--) h.push(pos(s.t - i * .016));
    while (h.length > 16) h.shift();
    h.forEach(([x, y], i) => { const k = i / h.length; c.globalAlpha = k * .7; rect(c, x - 2 - k * 3, y - 2 - k * 3, 4 + k * 6, 4 + k * 6, k > .6 ? C.sun : C.mag); });
    c.globalAlpha = 1;
    const [x, y] = h[h.length - 1];
    spr(c, critter(0), x - 6, y - 6);
  },

  'hitbox'(c, s) {
    const tl = s.t % 1.5, atk = tl > .55 && tl < .85, lunge = atk ? 6 : 0;
    ground(c, 70);
    const hurtA = [22 + lunge, 46, 30, 34], hurtB = [102, 46, 30, 34], hit = [56 + lunge, 54, 50, 14];
    const struck = atk && hitRect(hit, hurtB);
    hero(c, critter(atk ? 1 : 0), 37 + lunge, 82, 3);
    hero(c, critter(0, struck ? 'white' : 'rose'), 117 + (struck ? 3 : 0), 82, 3, true);
    if (atk) { poly(c, [[58 + lunge, 50], [100 + lunge, 60], [58 + lunge, 72], [72 + lunge, 60]], C.white); c.globalAlpha = .4; rect(c, ...hit, C.red); c.globalAlpha = 1; box(c, ...hit, C.red); }
    box(c, ...hurtA, C.moss); box(c, hurtB[0] + (struck ? 3 : 0), hurtB[1], hurtB[2], hurtB[3], C.moss);
  },
  'aabb'(c, s) {
    const A = [52, 32, 40, 32], B = [Math.round(s.px - 14), Math.round(s.py - 11), 28, 22], hit = hitRect(A, B);
    const xo = A[0] < B[0] + B[2] && B[0] < A[0] + A[2], yo = A[1] < B[1] + B[3] && B[1] < A[1] + A[3];
    c.globalAlpha = .3; rect(c, ...A, C.sky); rect(c, ...B, C.sun); c.globalAlpha = 1;
    if (hit) { const x = Math.max(A[0], B[0]), y = Math.max(A[1], B[1]); rect(c, x, y, Math.min(A[0] + A[2], B[0] + B[2]) - x, Math.min(A[1] + A[3], B[1] + B[3]) - y, C.mag); }
    box(c, ...A, C.sky); box(c, ...B, C.sun);
    rect(c, A[0], 93, A[2], 2, xo ? C.mag : C.sky); rect(c, B[0], 96, B[2], 2, xo ? C.mag : C.sun);
    rect(c, 3, A[1], 2, A[3], yo ? C.mag : C.sky); rect(c, 6, B[1], 2, B[3], yo ? C.mag : C.sun);
  },
  'circle-collider'(c, s) {
    const ax = 62, ay = 50, ar = 21, br = 13, bx = s.px, by = s.py, d = Math.hypot(bx - ax, by - ay) || 1, hit = d < ar + br;
    const ux = (bx - ax) / d, uy = (by - ay) / d;
    ell(c, ax, ay, ar, ar, hit ? 'rgba(255,43,214,.35)' : 'rgba(111,168,255,.3)'); ell(c, bx, by, br, br, hit ? 'rgba(255,43,214,.35)' : 'rgba(255,212,71,.3)');
    ring(c, ax, ay, ar, C.sky); ring(c, bx, by, br, C.sun);
    line(c, ax, ay, bx, by, C.line, [2, 2]);
    line(c, ax, ay, ax + ux * ar, ay + uy * ar, hit ? C.mag : C.sky); line(c, bx, by, bx - ux * br, by - uy * br, hit ? C.mag : C.sun);
    rect(c, ax - 1, ay - 1, 3, 3, C.white); rect(c, bx - 1, by - 1, 3, 3, C.white);
  },
  'raycast'(c, s) {
    const Wl = [[70, 8, 10, 36], [112, 38, 12, 44], [58, 72, 30, 8], [140, 6, 8, 30]], ox = 22, oy = 50;
    const d = Math.hypot(s.px - ox, s.py - oy) || 1, ux = (s.px - ox) / d, uy = (s.py - oy) / d;
    let k = 0, x = ox, y = oy;
    for (; k < 240; k += .5) { x = ox + ux * k; y = oy + uy * k; if (x < 0 || y < 0 || x > W || y > H || Wl.some(([a, b, w, h]) => x >= a && x < a + w && y >= b && y < b + h)) break; }
    for (const [a, b, w, h] of Wl) { rect(c, a, b, w, h, C.stone); box(c, a, b, w, h, C.ink); }
    line(c, x, y, ox + ux * 240, oy + uy * 240, C.line, [2, 3]);
    line(c, ox, oy, x, y, C.white);
    rect(c, x - 2, y - 2, 5, 5, C.mag);
    spr(c, critter(0), ox - 6, oy - 6);
  },
  'trigger'(c, s) {
    const x = s.hover ? s.px : 80 + Math.sin(s.t * .9) * 68, inside = x > 58 && x < 104;
    ground(c);
    c.globalAlpha = inside ? .3 : .1; rect(c, 58, 34, 46, GY - 34, C.moss); c.globalAlpha = 1;
    c.strokeStyle = C.moss; c.setLineDash([3, 2]); c.strokeRect(58.5, 34.5, 45, GY - 35); c.setLineDash([]);
    rect(c, 134, 40, 2, GY - 40, C.stone2); rect(c, 130, 30, 10, 10, inside ? C.sun : C.line); box(c, 130, 30, 10, 10, C.ink);
    if (inside) ring(c, 135, 35, 10 + Math.sin(s.t * 8), C.sun, [2, 2]);
    hero(c, walk(s.t), x, GY, 2, !s.hover && Math.cos(s.t * .9) < 0);
  },

  'dithering'(c, s) {
    const b = buf(s, 'd');
    if (!s.m.done) {
      const B = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
      for (let y = 0; y < H; y += 2) for (let x = 0; x < W; x += 2) {
        const v = x / W, bx = x >> 1, by = y >> 1;
        const lit = y < 50 ? v > .5 : v > (B[(by % 4) * 4 + bx % 4] + .5) / 16;
        b.x.fillStyle = lit ? C.sun : '#3a2a7a'; b.x.fillRect(x, y, 2, 2);
      }
      s.m.done = true;
    }
    c.drawImage(b.cv, 0, 0);
    rect(c, 0, 49, W, 2, C.ink);
    const x = Math.round(s.px);
    rect(c, x, 0, 1, H, C.mag);
  },
  'outline'(c, s) {
    const on = s.v.on ?? true, f = Math.floor(s.t * 6) % 4;
    for (let j = 0; j < 7; j++) for (let i = 0; i < 10; i++) spr(c, tile((i * 7 + j * 3) % 5 ? 'grass' : 'dirt'), i * 16, j * 16 - 6, { scale: 2 });
    const x = (s.hover ? s.px : 80 + Math.sin(s.t * .8) * 36) - 24, y = (s.hover ? s.py : 50) - 24;
    if (on) for (const [dx, dy] of [[-4, 0], [4, 0], [0, -4], [0, 4]]) spr(c, critter(f, 'white'), x + dx, y + dy, { scale: 4 });
    spr(c, critter(f, 'moss'), x, y, { scale: 4 });
  },
  'anti-aliasing'(c, s) {
    const S = 5, r = 6 + Math.sin(s.t * .9) * 1.6, cx = 8 + Math.cos(s.t * .5) * .8, cy = 10;
    for (let half = 0; half < 2; half++) for (let j = 0; j < 20; j++) for (let i = 0; i < 16; i++) {
      let n = 0;
      for (let a = 0; a < 4; a++) for (let b2 = 0; b2 < 4; b2++) if (Math.hypot(i + (a + .5) / 4 - cx, j + (b2 + .5) / 4 - cy) < r) n++;
      const cov = half ? n / 16 : (Math.hypot(i + .5 - cx, j + .5 - cy) < r ? 1 : 0);
      if (cov) { c.globalAlpha = cov; rect(c, half * 80 + i * S, j * S, S, S, C.white); }
    }
    c.globalAlpha = .25;
    for (let i = 0; i <= 32; i++) rect(c, i * S, 0, 1, H, C.line);
    for (let j = 0; j <= 20; j++) rect(c, 0, j * S, W, 1, C.line);
    c.globalAlpha = 1;
    rect(c, 79, 0, 2, H, C.mag);
  },
});
