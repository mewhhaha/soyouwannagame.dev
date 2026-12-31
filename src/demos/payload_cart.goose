namespace payload_cart_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The cart asks who is standing next to it. Friends push, and more of them push faster, up to
// three. One enemy stops it, and when nobody has been there for a while, it rolls back.

let LOOP = 32.0;
let NEAR = 15.0;
let TRACK = 260.0;

struct Man { x: f64 = 0, y: f64 = 0, yaw: f64 = 0, foot: f64 = 0, run: bool = false, down: f64 = -9, shot: f64 = -9, life: f64 = 3 }
struct World { s: f64 = 20, men: Man[8] = [Man {}; 8], alone: f64 = 0, push: i64 = 0, block_n: i64 = 0, speed: f64 = 0, gate: f64 = 0, wheel: f64 = 0, seed: i64 = 3, won: f64 = -9, face: f64 = 0 }
var w = World {};

fn rail(s: f64) -> f64, f64 {
    let u = clamp(s / TRACK, -0.1, 1.1);
    return 14 + 134 * u, 58 + 21 * sin(u * 7.2 + 0.4) * (0.6 + 0.4 * u);
}

fn start() {
    w = World {};
    for i in 4 { w.men[i] = Man { x: 6 - i * 1.0, y: 48 + i * 7.0, .. }; w.men[4 + i] = Man { x: 128 + (i % 2) * 14, y: 40 + i * 11.0, yaw: PI, .. }; }
}

fn step(ctrl: Pad, each: f64, wait: f64, heads: i64) {
    let now = sim_time();
    if w.won > 0 { if now - w.won > 3 { start(); } return; }
    let cx, cy = rail(w.s);
    w.push = 0; w.block_n = 0;
    for side in 2 {
        for i in 4 {
            var m .= w.men[side * 4 + i];
            if m.down > 0 {
                if now - m.down > (if side == 0 { 3.0 } else { 5.5 }) { m = if side == 0 { Man { x: 4, y: 44 + i * 8.0, .. } } else { Man { x: 156, y: 36 + i * 12.0, yaw: PI, .. } }; }
                continue;
            }
            var gx = 0.0; var gy = 0.0;
            let you = side == 0 && i == 0;
            if you { gx = ctrl.x * 10; gy = ctrl.y * 10; }
            else if side == 0 { let a = i * 2.1 + 2.2; let calls = i <= heads - 1; gx = (if calls { cx + 8 * cos(a) } else { 10.0 }) - m.x; gy = (if calls { cy + 7 * sin(a) } else { 84.0 }) - m.y; }
            else { let calls = now > 6 + i * 4.5; let a = i * 1.7; gx = (if calls { cx + 9 * cos(a) } else { 122.0 + (i % 2) * 16 }) - m.x; gy = (if calls { cy + 8 * sin(a) } else { 38 + i * 11.0 }) - m.y; }
            let d = hypot(gx, gy);
            m.run = d > 1.4;
            if m.run { let v = if you { 25.0 } else if side == 0 { 19.0 } else { 15.0 }; m.x = clamp(m.x + gx / d * v * STEP, 4, 156); m.y = clamp(m.y + gy / d * v * STEP, 22, 97); m.yaw += angle_delta(m.yaw, atan2(gy, gx)) * 9 * STEP; m.foot += v * STEP / 10; if you { w.face = m.yaw; } }
            if hypot(m.x - cx, m.y - cy) < NEAR { if side == 0 { w.push += 1; } else { w.block_n += 1; } }
            // Everyone shoots at the closest rival; you do it yourself.
            let fires = if you { ctrl.action || ctrl.jump } else { true };
            if !fires || now - m.shot < (if you { 0.28 } else { 1.1 }) { continue; }
            var best = 34.0; var pick = -1;
            for k in 4 { let o = w.men[(1 - side) * 4 + k]; if o.down < 0 { let e = hypot(o.x - m.x, o.y - m.y); if e < best { best = e; pick = k; } } }
            if pick < 0 { continue; }
            var o .= w.men[(1 - side) * 4 + pick];
            m.shot = now; m.yaw = atan2(o.y - m.y, o.x - m.x); m.run = false;
            o.life -= if you { 0.6 } else if side == 0 { 0.42 } else { 0.3 };
            if o.life <= 0 { o.down = now; }
        }
    }
    // The rule itself.
    let n = min(w.push, 3);
    var want = 0.0;
    if w.push > 0 { w.alone = 0; if w.block_n == 0 { want = each * (0.5 + 0.5 * n); } }
    else { w.alone += STEP; if w.alone > wait { want = -4.5; } }
    w.speed += (want - w.speed) * 4 * STEP;
    w.s += w.speed * STEP; w.wheel += w.speed * STEP / 2;
    // A checkpoint that was reached can't be lost again.
    for k in 3 { let g = TRACK * (k + 1) / 4 - 20; if w.s > g { w.gate = max(w.gate, g); } }
    if w.s < w.gate { w.s = w.gate; w.speed = max(w.speed, 0.0); }
    w.s = max(w.s, 12.0);
    if w.s > TRACK - 8 { w.won = now; }
}

fn pilot(t: f64) -> Input {
    let m = w.men[0];
    let x, y = rail(w.s);
    // Push, clear the cart when enemies come, and once walk away from it.
    let away = t > 15 && t < 20.5;
    let gx = (if away { 40.0 } else { x - 9 }) - m.x; let gy = (if away { 90.0 } else { y + 5 }) - m.y;
    let d = hypot(gx, gy);
    return Input { x: if d > 2 { gx / d } else { 0.0 }, y: if d > 2 { gy / d } else { 0.0 }, action: w.block_n > 0 && !away, .. };
}

fn soldier(m: Man, coat: const u8[:], cap: const u8[:], you: bool, t: f64) {
    let fall = if m.down > 0 { min(1.0, (t - m.down) * 4) } else { 0.0 };
    if m.down > 0 && t - m.down > 1.4 { return; }
    var p = Pose {}; p.stride = if m.run { 1.0 } else { 0.0 }; p.phase = m.foot; p.right = 1; p.left = 1; p.rx = 4; p.ry = 1; p.rz = 7; p.lx = 5.4; p.ly = -0.4; p.lz = 7.4;
    push3(m.x, m.y, 0.4 + 2 * fall, m.yaw, 0, -PI / 2 * fall, 1.0);
    traveller3(p, coat, "#fff0d6", cap); shape3(BALL, -0.3, 0, 14.4, 7.4, 7.4, 4.6, cap, METAL); shape3(BLOCK, 6, 0.4, 7.6, 9, 1.4, 1.8, "#39405e", METAL);
    if t - m.shot < 0.1 { shape3(GEM, 12, 0.4, 7.8, 5, 4, 4, "#ffe27a", NEON); }
    pop3();
    if you { shape3(CONE, m.x, m.y, 20 + sin(t * 5), 3.4, 3.4, 4, "#8fd0ff", NEON, 0, 0, PI); }
}

export "payload-cart" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let each = number_control("speed", 8);
    let wait = number_control("wait", 3);
    let heads = number_control("heads", 3) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), each, wait, heads); }
    let t = sim_time();
    scene3(t, 0, 0.92, 1.0, "#f0b070", "#ffe6b8", 80, 56, 2, 400);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.4, "#e0a865", GRAIN);
    for i in 26 { shape3(DRUM, -10 + 190 * scenic_seed(i * 3.0), 10 + 100 * scenic_seed(i * 3.0 + 1), -0.7, 16 + 14 * scenic_seed(i + 5.0), 10 + 9 * scenic_seed(i + 7.0), 0.5, "#d69c58"); }
    // A mining town: wooden fronts, mesas behind, cactus in between.
    for i in 6 { let s = scenic_seed(i + 40.0); shape3(BLOCK, -14 + i * 38.0, -34, 8 + 8 * s, 34, 22, 26 + 18 * s, "#c9704a", GRAIN); shape3(BLOCK, -14 + i * 38.0, -34, 16 + 12 * s, 36, 24, 4, "#dc8658", GRAIN); }
    for i in 5 { let x = 12 + i * 34.0; let c = ["#d8604a", "#e0b04a", "#5f9fa8", "#b8785a", "#8a9a5a"][i]; shape3(BLOCK, x, 13, 8, 25, 13, 17, c, GRAIN); shape3(BLOCK, x, 19.8, 14.6, 27, 1.4, 10, "#fff0d6", GRAIN); shape3(BLOCK, x, 23, 9.6, 26, 7, 1, "#8a5634", GRAIN); for k in 2 { rod3(x - 11 + k * 22, 26, 0, x - 11 + k * 22, 26, 9, 1.1, "#8a5634"); } shape3(BLOCK, x, 20, 4.4, 5, 1, 8, "#5a3428"); for k in 2 { shape3(BLOCK, x - 8 + k * 16, 20, 5, 4.4, 0.8, 4.4, "#ffe6a0", NEON); } }
    for k in 6 { let x = [8.0, 40.0, 96.0, 150.0, 66.0, 118.0][k]; let y = [90.0, 95.0, 93.0, 92.0, 34.0, 32.0][k]; rod3(x, y, 0, x, y, 11, 3.4, "#5fa050", GRAIN); rod3(x, y, 5, x + 4.4, y, 5, 2.2, "#5fa050"); rod3(x + 4.4, y, 5, x + 4.4, y, 9, 2.2, "#5fa050"); shape3(BALL, x, y, 11.6, 2.4, 2.4, 1.6, "#ff8ab0"); }
    // Rails, sleepers and checkpoints.
    for i in 64 { let s = i * TRACK / 63; let x, y = rail(s); let u, v = rail(s + 1); let a = atan2(v - y, u - x); shape3(BLOCK, x, y, 0, 1.7, 9.4, 1, "#8a5634", GRAIN, a); for k in 2 { let o = k * 5 - 2.5; shape3(BLOCK, x - o * sin(a), y + o * cos(a), 0.8, 4.6, 0.7, 0.8, "#9aa4bc", METAL, a); } }
    for k in 4 { let g = if k == 3 { TRACK - 4 } else { TRACK * (k + 1) / 4 - 6 }; let x, y = rail(g); let got = w.s > g - 14; for j in 2 { let q = y + j * 20 - 10.0; rod3(x, q, 0, x, q, 13, 1.2, "#5a3428"); shape3(CUBE, x + 3, q, 11.4, 5.4, 0.5, 4, if got { "#3f8bff" } else { "#ff4b4b" }); } }
    let x, y = rail(w.s);
    let u, v = rail(w.s + 1);
    let a = atan2(v - y, u - x);
    let col = if w.block_n > 0 && w.push > 0 { "#ffc93c" } else if w.block_n > 0 { "#ff5d4a" } else if w.push > 0 { "#5fb0ff" } else { "#ffffff" };
    ring3(x, y, 0.9, NEAR, 1, col);
    push3(x, y, 1, a, 0, 0, 1);
    for k in 4 { push3((k % 2) * 9 - 4.5, (k / 2) * 6.4 - 3.2, 1.6, 0, 0, w.wheel); shape3(DRUM, 0, 0, 0, 3.6, 3.6, 1.2, "#39405e", METAL, 0, PI / 2); shape3(CUBE, 0, 0, 0, 3, 1.5, 0.8, "#9aa4bc"); pop3(); }
    shape3(BLOCK, 0, 0, 3.6, 15, 8, 3, "#8a5634", GRAIN); shape3(BLOCK, 0, 0, 5.2, 16, 9, 0.9, "#39405e", METAL);
    shape3(DRUM, 0, 0, 8.6, 7.4, 7.4, 13, "#e84a3c", METAL, 0, 0, PI / 2); shape3(BALL, 6.6, 0, 8.6, 7.4, 7.4, 7.4, "#fff0d6", METAL); shape3(DRUM, -2, 0, 8.6, 7.9, 7.9, 1.6, "#ffd24a", METAL, 0, 0, PI / 2);
    for k in 2 { shape3(BLOCK, -7, k * 6 - 3.0, 8.6 + 0.0, 3.4, 3, 0.8, "#ffd24a", METAL, 0, 0.6); } shape3(BALL, 0, 0, 14.4 + 0.5 * sin(t * 6), 3, 3, 3, col, NEON);
    pop3();
    for i in 4 { soldier(w.men[i], if i == 0 { "#3f7bff" } else { "#5f94e0" }, "#2f5fc0", i == 0, t); soldier(w.men[4 + i], "#e0503f", "#a8302c", false, t); }
    if w.won > 0 && t - w.won < 1.2 { for k in 3 { burst3(x + k * 4, y, 8 + k * 6, (t - w.won) / 1.2, 26, if k == 0 { "#ff5d3d" } else { "#ffc93c" }, 18); } }
    finish3();
    counter("PUSHING", min(w.push, 3), 4, 3, 38, "#8fc0ff");
    counter("BLOCKING", w.block_n, 46, 3, 42, if w.block_n > 0 { "#ff8d98" } else { "#c9d2f4" });
    plate(if w.won > 0 { "DELIVERED" } else if w.block_n > 0 && w.push > 0 { "HELD UP" } else if w.speed > 0.4 { "ROLLING" } else if w.speed < -0.4 { "ROLLING BACK" } else { "WAITING" }, 110, 3, 46, if w.speed < -0.4 { "#ff8d98" } else if w.speed > 0.4 { "#7df7a8" } else { "#ffe27a" });
    round_rect(30, 90.6, 100, 5.4, 1.8, PANEL_INK); round_rect(32, 92, 96, 2.6, 1, "#3a4270"); round_rect(32, 92, max(1.0, 96 * w.s / TRACK), 2.6, 1, "#5fb0ff"); for k in 3 { rect(32 + 24 * (k + 1), 91, 0.8, 4.6, "#ffffff"); }
}
