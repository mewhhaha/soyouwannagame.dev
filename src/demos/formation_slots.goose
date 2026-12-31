namespace formation_slots_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Every enemy owns a numbered slot in a formation that sways and breathes. It never stores where
// the slot is. It asks, on every step, and so it finds its way home from anywhere.

let LOOP = 30.0;
let MANY = 24;
let COLS = 8;

struct Bug { mode: i64 = 0, u: f64 = 0, x: f64 = -30, y: f64 = 40, yaw: f64 = 0, ax: f64 = 0, home_x: f64 = 0, home_y: f64 = 0, dead: f64 = -9 }  // 0 waits, 1 flies in, 2 homes, 3 sits, 4 dives
struct Shot { x: f64 = 0, y: f64 = -99 }
struct World { all: Bug[24] = [Bug {}; 24], shots: Shot[4] = [Shot {}; 4], next: i64 = 0, x: f64 = 80, vx: f64 = 0, dive: f64 = 9, seed: i64 = 7, score: i64 = 0, hit: f64 = -9, hits: i64 = 0, wave: i64 = 0, began: f64 = 0 }
var w = World {};

fn slot(i: i64, t: f64, breathe: f64) -> f64, f64 {
    let c = i % COLS - 3.5;
    let r = i / COLS;
    let open = 1 + breathe / 100 * (0.5 + 0.5 * sin(t * 1.7));
    return 80 + 9 * sin(t * 0.6) + c * 10.4 * open, 21 + r * 9.6 * (0.75 + 0.25 * open);
}

fn step(ctrl: Pad, breathe: f64, dives: f64, asks: bool) {
    let now = sim_time();
    w.vx += clamp(ctrl.x * 62 - w.vx, -420 * STEP, 420 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 12, 148);
    if ctrl.action_pressed || ctrl.jump_pressed { for &s in w.shots { if s.y < -10 { s = Shot { w.x, 86 }; break; } } }
    for &s in w.shots { if s.y > -10 { s.y -= 125 * STEP; } }
    w.dive -= STEP;
    var alive = 0;
    for i in MANY {
        var b .= w.all[i];
        if b.dead > 0 { continue; }
        alive += 1;
        let sx, sy = slot(i, now, breathe);
        let old = [b.x, b.y];
        if b.mode == 0 && now - w.began > 0.5 + (i % 4) * 0.22 + (i / 4) * 1.1 { b.mode = 1; b.u = 0; b.ax = if (i / 4) % 2 == 0 { -1.0 } else { 1.0 }; }
        if b.mode == 1 {
            // One path for the whole group, mirrored for every second one: down, round a loop, up.
            b.u += STEP / 1.9;
            let k = b.u;
            if k < 0.4 { let v = k / 0.4; b.x = 80 + b.ax * (92 - 64 * v); b.y = 52 + 14 * v; }
            else { let a = PI / 2 - (k - 0.4) / 0.6 * 1.6 * PI; b.x = 80 + b.ax * (28 - 14 * cos(a)); b.y = 52 + 14 * sin(a); }
            if b.u >= 1 { b.mode = 2; b.home_x = sx; b.home_y = sy; }
        } else if b.mode == 2 {
            // Asks where the slot is now, or flies to where it once was.
            let tx = if asks { sx } else { b.home_x };
            let ty = if asks { sy } else { b.home_y };
            let d = hypot(tx - b.x, ty - b.y);
            let go = min(d, 66 * STEP);
            if d > 0.01 { b.x += (tx - b.x) / d * go; b.y += (ty - b.y) / d * go; }
            if d < 0.8 && asks { b.mode = 3; }
            if d < 0.8 && !asks { b.mode = 5; }
        } else if b.mode == 3 { b.x = sx; b.y = sy; }
        else if b.mode == 4 {
            b.u += STEP;
            let v = b.u;
            if v < 0.7 { b.x = b.home_x + b.ax * 9 * (1 - cos(v / 0.7 * PI)); b.y = b.home_y - 7 * sin(v / 0.7 * PI); }
            else { b.y += 50 * STEP; b.x += (22 * sin(v * 3.2) * b.ax + clamp(w.x - b.x, -16, 16)) * STEP; }
            if hypot(b.x - w.x, b.y - 90) < 7 && now - w.hit > 1.5 { w.hit = now; w.hits += 1; }
            // Out at the bottom, in at the top, and back to the slot.
            if b.y > 112 { b.y = -12; b.mode = 2; if asks { b.home_x = sx; b.home_y = sy; } }
        }
        let vx = b.x - old[0];
        let vy = b.y - old[1];
        let want = if b.mode == 3 || b.mode == 5 || hypot(vx, vy) < 0.02 { PI / 2 } else { atan2(vy, vx) };
        b.yaw += angle_delta(b.yaw, want) * 9 * STEP;
        for &s in w.shots { if s.y > -10 && abs(s.x - b.x) < 4.4 && abs(s.y - b.y) < 4.6 { s.y = -99; b.dead = now; w.score += if b.mode == 4 { 2 } else { 1 }; } }
        if w.dive <= 0 && (b.mode == 3 || b.mode == 5) && roll_dice(w.seed) < 0.09 { b.mode = 4; b.u = 0; b.home_x = b.x; b.home_y = b.y; b.ax = if b.x < 80 { -1.0 } else { 1.0 }; w.dive = 60 / dives; }
    }
    if alive == 0 && now - w.began > 5 { let s = w.score; let h = w.hits; let x = w.x; w = World { x: x, score: s, hits: h, began: now, .. }; }
}

fn pilot(t: f64) -> Input {
    // Stay out of the way of divers, then line up with somebody.
    var way = 0.0;
    for b in w.all { if b.dead < 0 && b.mode == 4 && b.y > 52 && abs(b.x - w.x) < 13 { way = if b.x > w.x { -1.0 } else { 1.0 }; } }
    if w.x < 20 { way = 1; } if w.x > 140 { way = -1; }
    let aim = 80 + 40 * sin(t * 0.8);
    if way == 0 && abs(aim - w.x) > 3 { way = if aim > w.x { 1.0 } else { -1.0 }; }
    return Input { x: way, action: t > 8.5 && (t % 0.55) < 0.1, .. };
}

let SHELL = ["#3fdc8a", "#ff5d6c", "#ffc02e"];

fn bug3(x: f64, y: f64, z: f64, yaw: f64, kind: i64, flap: f64) {
    push3(x, y, z, yaw, 0, 0, 1);
    let c = SHELL[kind];
    shape3(BALL, 0, 0, 0, 7, 5.6, 4, c, METAL); shape3(BALL, 3, 0, 0.2, 3.6, 4.4, 3.4, "#2b2f5e", METAL);
    for k in 2 { let m = k * 2 - 1.0; push3(-0.4, m * 1.8, 0.8, 0, m * 0.5 * flap); shape3(BLOCK, -0.8, m * 2.6, 0, 3.4, 5, 0.5, if kind == 0 { "#c8ffe4" } else if kind == 1 { "#ffd0d8" } else { "#fff0b8" }, METAL, m * 0.4); pop3(); shape3(BALL, 4, m * 1.3, 1, 1.5, 1.5, 1.5, "#fff6c4", NEON); rod3(4, m * 0.8, 1, 6.4, m * 2, 2.4, 0.4, c); }
    pop3();
}

export "formation-slots" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let breathe = number_control("breathe", 35);
    let dives = number_control("dives", 60);
    let asks = toggle("asks");
    let shown = toggle("slots");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), breathe, dives, asks); }
    let t = sim_time();
    scene3(t, 0, 1.12, 1.0, "#0b0a26", "#2b1650", 80, 50, 6, 420);
    // Deep space: stars that drift by and two planets.
    for i in 90 { let d = scenic_seed(i * 3.0); shape3(BALL, -30 + 220 * scenic_seed(i * 3.0 + 1), -30 + (190 * scenic_seed(i * 3.0 + 2) + t * (4 + 12 * d)) % 190, -40 + 20 * d, 0.6 + 0.9 * d, 0.6 + 0.9 * d, 0.6, if i % 5 == 0 { "#ffd9a0" } else { "#cfe0ff" }, NEON); }
    push3(148, 78, -50, t * 0.05, 0.3); shape3(BALL, 0, 0, 0, 62, 62, 62, "#d8638a", PLANET); pop3();
    push3(6, 6, -52, t * 0.04, 0.2); shape3(BALL, 0, 0, 0, 40, 40, 40, "#4f8fd8", PLANET); pop3();
    for i in MANY {
        let sx, sy = slot(i, t, breathe);
        if shown { for k in 2 { let m = k * 2 - 1.0; shape3(CUBE, sx + m * 4.2, sy, -1, 0.5, 7, 0.4, "#5fd8ff", NEON); shape3(CUBE, sx, sy + m * 3.6, -1, 8, 0.5, 0.4, "#5fd8ff", NEON); } }
        let b = w.all[i];
        if b.dead > 0 { if t - b.dead < 0.5 { burst3(b.x, b.y, 4, (t - b.dead) / 0.5, 13, SHELL[i / COLS], 12); } continue; }
        if b.mode == 0 { continue; }
        if shown && b.mode == 2 { let hx = if asks { sx } else { b.home_x }; let hy = if asks { sy } else { b.home_y }; for k in 7 { let u = (k + (t * 3) % 1) / 7; shape3(BALL, b.x + (hx - b.x) * u, b.y + (hy - b.y) * u, 1, 1, 1, 1, "#ffe27a", NEON); } }
        bug3(b.x, b.y, 4, b.yaw, i / COLS, sin(t * 16 + i));
    }
    for s in w.shots { if s.y > -10 { shape3(ROUND, s.x, s.y, 3, 1.6, 6, 1.6, "#8ff7ff", NEON); } }
    if t - w.hit > 1.5 || sin(t * 40) > 0 {
        push3(w.x, 90, 4, 0, w.vx * -0.007);
        shape3(ROUND, 0, 0, 0, 4.4, 12, 4, "#f4f6ff", METAL); shape3(CONE, 0, -7.6, 0, 3.8, 3.8, 6, "#ff4b5c", METAL, 0, PI / 2);
        for k in 2 { let m = k * 2 - 1.0; shape3(BLOCK, m * 4.6, 2.6, -0.4, 6, 5, 1.2, "#3f8bff", METAL, m * 0.35); shape3(ROUND, m * 7, 1, 0, 1.6, 7, 1.6, "#ff4b5c"); }
        shape3(BALL, 0, -1.4, 1.8, 2.6, 4, 2.2, "#7fe8ff", METAL);
        shape3(CONE, 0, 8.4 + sin(t * 50), 0, 2.6, 2.6, 5, "#ff9a3d", NEON, 0, -PI / 2);
        pop3();
    }
    if t - w.hit < 0.6 { burst3(w.x, 90, 5, (t - w.hit) / 0.6, 18, "#ffb93f", 14); }
    finish3();
    counter("SCORE", w.score, 4, 3, 34);
    var sit = 0;
    for b in w.all { if b.dead < 0 && b.mode == 3 { sit += 1; } }
    counter("IN THEIR SLOTS", sit, 100, 3, 56, "#8fe8ff");
}
