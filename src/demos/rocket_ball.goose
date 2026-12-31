namespace rocket_ball_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// A real car would only nudge a ball this big. So the hit gets a second push, straight from the
// middle of the car to the middle of the ball, and that is why you can aim with your bonnet.

let LOOP = 28.0;
let W = 68.0;            // half the pitch
let H = 34.0;
let R = 7.5;

struct World { x: f64 = 34, y: f64 = 60, a: f64 = 0, v: f64 = 0, bx: f64 = 72, by: f64 = 55, bz: f64 = 7.5, vx: f64 = 0, vy: f64 = 0, vz: f64 = 0, boost: f64 = 100, fire: bool = false, hit: f64 = -9, hx: f64 = 0, hy: f64 = 0, goals: i64 = 0, scored: f64 = -9, force: f64 = 0, rx: f64 = 0, ry: f64 = 0, ghost: f64[2][14] = [[0.0; 2]; 14], real: f64[2][14] = [[0.0; 2]; 14], gn: i64 = 0, hits: i64 = 0, set: i64 = 0, began: f64 = 0, best: f64 = 0 }
var w = World {};
let SPOTS = [[34.0, 59.6, 74.0, 58.0], [44.0, 72.9, 84.0, 66.0], [36.0, 37.9, 76.0, 44.0], [60.0, 84.8, 92.0, 74.0]];

fn place() {
    let g = w.goals; let b = w.best; let n = w.set; let h = w.hits; let q = SPOTS[n % 4];
    w = World { x: q[0], y: q[1], bx: q[2], by: q[3], goals: g, hits: h, set: n, began: sim_time(), best: b, .. };
    w.a = atan2(w.by - w.y, w.bx - w.x);
}

// What would the ball do after this kick, with walls and friction?
fn path(vx0: f64, vy0: f64, k: i64) -> f64, f64 {
    var x = w.bx; var y = w.by; var vx = vx0; var vy = vy0;
    for n in k * 4 { x += vx * 0.04; y += vy * 0.04; vx *= 0.985; vy *= 0.985; if abs(y - 55) > H - R { y = 55 + (H - R) * (if y > 55 { 1.0 } else { -1.0 }); vy = -vy * 0.7; } if abs(x - 80) > W - R && abs(y - 55) > 13 { x = 80 + (W - R) * (if x > 80 { 1.0 } else { -1.0 }); vx = -vx * 0.7; } }
    return x, y;
}

fn step(ctrl: Pad, extra: f64, heavy: f64) {
    let now = sim_time();
    if w.scored > 0 && now - w.scored > 1.7 || now - w.began > 6 { w.set += 1; place(); return; }
    // The car: gas, steering that needs speed, and a rocket on the back.
    w.fire = (ctrl.action || ctrl.jump) && w.boost > 0;
    let gas = -ctrl.y;
    let top = if w.fire { 62.0 } else { 36.0 };
    w.v += clamp((if w.fire { top } else { gas * top }) - w.v, -46 * STEP, (if w.fire { 70.0 } else { 40.0 }) * STEP);
    w.a += ctrl.x * clamp(w.v / 14, -1, 1) * 2.7 * STEP;
    w.x = clamp(w.x + w.v * cos(w.a) * STEP, 80 - W + 6, 80 + W - 6); w.y = clamp(w.y + w.v * sin(w.a) * STEP, 55 - H + 5, 55 + H - 5);
    w.boost = clamp(w.boost + (if w.fire { -34.0 } else { 9.0 }) * STEP, 0, 100);
    // The ball: air, bounce, walls.
    w.vz -= 60 * STEP;
    w.bx += w.vx * STEP; w.by += w.vy * STEP; w.bz += w.vz * STEP;
    if w.bz < R { w.bz = R; w.vz = if w.vz < -6 { -w.vz * 0.6 } else { 0.0 }; }
    let slow = 1 - 0.38 * STEP; w.vx *= slow; w.vy *= slow; w.rx += w.vx * STEP / R; w.ry += w.vy * STEP / R;
    if abs(w.by - 55) > H - R { w.by = 55 + (H - R) * (if w.by > 55 { 1.0 } else { -1.0 }); w.vy = -w.vy * 0.7; }
    let mouth = abs(w.by - 55) < 13;
    if abs(w.bx - 80) > W - R && !mouth { w.bx = 80 + (W - R) * (if w.bx > 80 { 1.0 } else { -1.0 }); w.vx = -w.vx * 0.7; }
    if abs(w.bx - 80) > W + 6 { w.bx = 80 + (W + 6) * (if w.bx > 80 { 1.0 } else { -1.0 }); w.vx *= 0.8; if w.scored < 0 && w.bx > 80 { w.scored = now; w.goals += 1; } }
    // The hit. First ordinary physics, then the second push.
    let dx = w.bx - w.x; let dy = w.by - w.y; let d = hypot(dx, dy);
    if d > R + 5.4 || w.bz > R + 7 || d < 0.01 { return; }
    let nx = dx / d; let ny = dy / d;
    let close = (w.v * cos(w.a) - w.vx) * nx + (w.v * sin(w.a) - w.vy) * ny;
    w.bx = w.x + nx * (R + 5.5); w.by = w.y + ny * (R + 5.5);
    if close <= 1 { return; }
    // A light ball and a car: how much of the speed is handed on.
    let kick = close * 1.6 * 100 / (100 + heavy);
    let px = w.vx + nx * kick; let py = w.vy + ny * kick;
    let more = close * extra / 100;
    if now - w.hit > 0.4 {
        w.hits += 1; w.gn = 14; w.hx = w.bx; w.hy = w.by;
        for k in 14 { let x, y = path(px, py, k); w.ghost[k] = [x, y]; let u, v = path(px + nx * more, py + ny * more, k); w.real[k] = [u, v]; }
    }
    w.vx = px + nx * more; w.vy = py + ny * more; w.vz = 5 + more * 0.32;
    w.force = hypot(w.vx, w.vy); w.best = max(w.best, w.force); w.hit = now; w.v *= 0.72;
}

// Drives to a place behind the ball, seen from the goal, and then through it.
fn pilot(t: f64) -> Input {
    if t - w.began < 0.5 || w.scored > 0 { return Input {}; }
    let gx = 80 + W - w.bx; let gy = 55 - w.by; let g = hypot(gx, gy);
    let lx = w.bx + w.vx * 0.3; let ly = w.by + w.vy * 0.3;
    let back = if hypot(lx - w.x, ly - w.y) > 24 { 17.0 } else { 9.0 };
    let tx = lx - gx / g * back; let ty = ly - gy / g * back;
    let d = angle_delta(w.a, atan2(ty - w.y, tx - w.x));
    let lined = abs(angle_delta(atan2(w.by - w.y, w.bx - w.x), atan2(gy, gx))) < 0.35;
    let e = if lined { angle_delta(w.a, atan2(w.by - w.y - gy / g * 1.5, w.bx - w.x)) } else { d };
    return Input { x: clamp(e * 5, -1, 1), y: if abs(e) > 1.2 { -0.4 } else { -1.0 }, action: lined && abs(e) < 0.25 && t - w.hit > 0.8, .. };
}

export "rocket-ball" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let extra = number_control("extra", 65);
    let heavy = number_control("weight", 100);
    let lines = toggle("paths");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; place(); }
    for i in steps { step(tick(pilot(sim_time())), extra, heavy); }
    let t = sim_time();
    scene3(t, 0, 0.9, 1.0, "#141a48", "#5a3a8a", 80, 55, 3, 400);
    night3(0.5);
    shape3(BLOCK, 80, 50, -9, 700, 600, 8, "#232a5c", GRAIN);
    for i in 14 { shape3(CUBE, 80 - W + (i + 0.5) * W * 2 / 14, 55, -2, W * 2 / 14, H * 2, 4, if i % 2 == 0 { "#3f9a48" } else { "#48a650" }, GRAIN); }
    // Lines, big coloured halves, walls and goals.
    ring3(80, 55, 0.2, 15, 0.9, "#ffffff"); shape3(CUBE, 80, 55, 0.1, 0.9, H * 2, 0.2, "#ffffff");
    for s in 2 {
        let m = s * 2 - 1.0; let c = if s == 0 { "#3f9bff" } else { "#ff8a2a" };
        for k in 2 { let n = k * 2 - 1.0; shape3(BLOCK, 80 + m * (W + 1.5), 55 + n * 23.5, 4, 3, 21, 11, c, METAL); shape3(CUBE, 80 + m * (W + 1.5), 55 + n * 23.5, 10, 3.4, 21, 1, "#ffffff", NEON); }
        for k in 6 { rod3(80 + m * (W + 13), 43 + k * 4.8, 0, 80 + m * (W + 2), 43 + k * 4.8, 13, 0.5, "#dfe8ff"); } for k in 4 { let u = k / 3.0; rod3(80 + m * (W + 13 - 11 * u), 43, 13 * u, 80 + m * (W + 13 - 11 * u), 67, 13 * u, 0.5, "#dfe8ff"); }
        rod3(80 + m * (W + 1), 42.4, 0, 80 + m * (W + 1), 42.4, 14, 1.6, "#ffffff"); rod3(80 + m * (W + 1), 67.6, 0, 80 + m * (W + 1), 67.6, 14, 1.6, "#ffffff"); rod3(80 + m * (W + 1), 42.4, 14, 80 + m * (W + 1), 67.6, 14, 1.6, "#ffffff");
        shape3(BLOCK, 80 + m * (W + 8), 55, -1, 14, 25, 2, c);
        for k in 8 { shape3(BLOCK, 80 + m * (4.5 + k * 8.5), 55 - H - 1.5, 4, 8.2, 3, 11, c, METAL); shape3(CUBE, 80 + m * (4.5 + k * 8.5), 55 - H - 1.5, 10, 8.2, 3.4, 1, "#ffffff", NEON); shape3(BLOCK, 80 + m * (4.5 + k * 8.5), 55 + H + 1.5, 1, 8.2, 3, 4, c, METAL); }
        for r in 3 { for k in 10 { let hop = if w.scored > 0 { 3 * abs(sin(t * 8 + k + r)) } else { 0.3 }; shape3(BALL, 80 + m * (4 + k * 7.4), 14 - r * 6, 12 + r * 4.4 + hop, 5, 5, 6.4, if (k * 3 + r) % 4 == 0 { "#ffffff" } else { c }); } }
    }
    for k in 6 { let x = [26.0, 80.0, 134.0][k % 3]; let y = if k < 3 { 30.0 } else { 80.0 }; shape3(DRUM, x, y, 0.2, 6, 6, 0.6, "#ffc93c", METAL); shape3(BALL, x, y, 3 + 0.7 * sin(t * 3 + k), 3.4, 3.4, 3.4, "#ffb02a", NEON); }
    let since = t - w.hit;
    if lines && w.gn > 0 && since < 2.4 {
        // White: only physics. Orange: with the second push.
        for k in 13 { let g = w.ghost[k + 1]; let r = w.real[k + 1]; if k % 2 == 0 { shape3(BALL, g[0], g[1], 1, 2.2, 2.2, 1, "#ffffff", NEON); } shape3(BALL, r[0], r[1], 1.4, 2.8, 2.8, 1.2, "#ff9a2a", NEON); }
        ring3(w.ghost[13][0], w.ghost[13][1], 0.6, R, 0.9, "#ffffff");
    }
    // The car with its rocket.
    push3(w.x, w.y, 0.2, w.a);
    shape3(ROUND, 0, 0, 2.6, 12, 7, 3, "#3f7bff", METAL); shape3(BLOCK, 4.6, 0, 1.8, 4, 7.6, 1.8, "#ffd24a", METAL); shape3(BALL, -0.8, 0, 4.4, 7, 5.4, 4, "#22264a", METAL); shape3(BLOCK, -5, 0, 6.6, 2, 8, 0.8, "#ffd24a", METAL); for k in 2 { rod3(-5, k * 5 - 2.5, 4, -5, k * 5 - 2.5, 6.6, 0.7, "#22264a"); }
    for k in 4 { shape3(DRUM, (k % 2) * 7.4 - 3.7, (k / 2) * 7.4 - 3.7, 1.8, 3.8, 3.8, 2.2, "#22264a", 0, 0, PI / 2); }
    if w.fire { for k in 6 { let u = (t * 5 + k / 6.0) % 1; shape3(BALL, -7 - 11 * u, 0.8 * sin(k * 2.0 + t * 30), 3, 4 * (1 - u) + 0.6, 4 * (1 - u) + 0.6, 4 * (1 - u) + 0.6, if u < 0.4 { "#fff0a0" } else { "#ff8a2a" }, NEON); } }
    pop3();
    shape3(CONE, w.x, w.y, 15 + sin(t * 5), 3, 3, 3.6, "#8fc0ff", NEON, 0, 0, PI);
    if w.scored < 0 || t - w.scored > 1.7 {
        push3(w.bx, w.by, w.bz, 0, -w.ry, w.rx);
        shape3(BALL, 0, 0, 0, 2 * R, 2 * R, 2 * R, "#e8ecf8", METAL); for k in 3 { push3(0, 0, 0, k * 1.05, PI / 2); ring3(0, 0, 0, R * 0.99, 0.9, "#8f9bc8"); pop3(); } ring3(0, 0, 0, R * 0.99, 0.9, "#8f9bc8");
        pop3();
        ring3(w.bx, w.by, 0.4, R * 0.7, 0.7, "#ffffff");
    } else { for k in 3 { burst3(w.bx, w.by, 7 + k * 4, clamp((t - w.scored) / 1.2, 0, 1), 34, ["#ff8a2a", "#ffd24a", "#ffffff"][k], 16); } }
    if since < 0.3 { burst3(w.hx - 5, w.hy, 7, since / 0.3, 16, "#fff0b0", 12); }
    for k in 3 { torch3(40.0 + k * 40, 55, 60, 0, 2 * PI, 130, "#fff0e0", 0.35); }
    finish3();
    counter("GOALS", w.goals, 4, 3, 32, "#7df7a8");
    counter("HIT SPEED", w.force * 3.6, 40, 3, 46, "#ffb46a");
    gauge("ROCKET", w.boost / 100, 112, 3, 44, "#ffc93c");
}
