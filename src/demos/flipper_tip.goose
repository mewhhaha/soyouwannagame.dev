namespace flipper_tip_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The button is on or off, and still you can aim. The ball rolls along the flipper, and where it is
// when you press decides the angle: near the hinge it goes back over, near the tip it goes across.

let LOOP = 24.0;
let PX = 57.0;           // hinge
let PY = 84.0;
let LONG = 19.0;
let REST = 0.42;         // the flipper hangs down this much
let LANES = 5;

struct World { phase: i64 = 0, u: f64 = 0, began: f64 = 0, x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, flip: f64 = 0, lit: bool[5] = [false; 5], hit: f64[5] = [-9.0; 5], hits: i64 = 0, lost: i64 = 0, spot: f64 = 0, balls: i64 = 0, bump: f64 = -9, bi: i64 = 0, sets: i64 = 0 }
var w = World {};

fn target_x(i: i64) -> f64 { return 47 + i * 16.5; }
fn target_y(i: i64) -> f64 { return 17 + 0.018 * (target_x(i) - 80) * (target_x(i) - 80); }
// Which way does the ball leave, for a spot from 0 (hinge) to 1 (tip)?
fn leave(u: f64, spread: f64) -> f64 { return (u - 0.42) * spread; }

fn serve() { w.phase = 0; w.u = -0.5; w.began = sim_time(); w.balls += 1; }

fn step(ctrl: Pad, roll: f64, spread: f64) {
    let now = sim_time();
    let held = ctrl.action || ctrl.jump;
    w.flip = clamp(w.flip + (if held { 14.0 } else { -7.0 }) * STEP, 0, 1);
    if w.phase == 0 {
        // Down the guide first, then along the flipper.
        w.u += STEP / roll * (if w.u < 0 { 0.8 } else { 1.0 });
        if w.u < 0 { let v = -w.u * 2; w.x = PX - 21 * v; w.y = PY - 4 - 24 * v; }
        else { w.x = PX + LONG * w.u * cos(REST) + 2.6 * sin(REST); w.y = PY + LONG * w.u * sin(REST) - 4.6 * cos(REST); }
        if w.u > 0.02 && w.u < 1.02 && (ctrl.action_pressed || ctrl.jump_pressed) {
            let a = leave(w.u, spread * PI / 180);
            w.spot = w.u; w.vx = 105 * sin(a); w.vy = -105 * cos(a); w.phase = 1; w.began = now;
        }
        if w.u > 1.05 { w.phase = 2; w.vx = 12; w.vy = 14; w.lost += 1; w.began = now; }
        return;
    }
    w.vy += 34 * STEP;
    w.x += w.vx * STEP; w.y += w.vy * STEP;
    if w.x < 37 { w.x = 37; w.vx = abs(w.vx) * 0.6; }
    if w.x > 123 { w.x = 123; w.vx = -abs(w.vx) * 0.6; }
    if w.phase == 1 {
        for i in LANES {
            if hypot(w.x - target_x(i), w.y - target_y(i)) < 8.2 && w.vy < 0 {
                if !w.lit[i] { w.lit[i] = true; }
                w.hit[i] = now; w.hits += 1; w.vy = 26; w.vx *= -0.2; w.phase = 3; w.began = now;
                var all = true;
                for k in w.lit { if !k { all = false; } }
                if all { w.sets += 1; w.lit = [false; 5]; for &h in w.hit { h = now; } }
            }
        }
        if w.y < 12 { w.vy = abs(w.vy) * 0.4; w.phase = 3; w.began = now; }
    }
    // Two bumpers in the middle keep it lively.
    for k in 2 {
        let bx = 66 + k * 28.0; let by = 47 - k * 5.0;
        let d = hypot(w.x - bx, w.y - by);
        if w.phase == 3 && d < 8.4 { w.vx = (w.x - bx) / d * 42; w.vy = (w.y - by) / d * 42; w.bump = now; w.bi = k; }
    }
    if (w.phase > 0 && w.y > 100) || (w.phase == 3 && (now - w.began > 1.5 || w.y > 76)) { serve(); }
}

let AIMS = [0.86, 0.1, 0.44, 1.2, 0.63, 0.27, 0.44, 0.86];
fn pilot(t: f64) -> Input {
    if w.phase == 0 { return Input { action: w.u >= AIMS[(w.balls + 7) % 8] && w.u < 1.05 }; }
    return Input { action: w.phase == 1 && t - w.began < 0.35 };
}

let GLOW = ["#ff5d8a", "#ffb93f", "#7df7a8", "#5fd8ff", "#c08bff"];

export "flipper-tip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let roll = number_control("roll", 1);
    let spread = number_control("spread", 75);
    let fan = toggle("fan");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; serve(); }
    for i in steps { step(tick(pilot(sim_time())), roll, spread); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#170f33", "#3a1f5c", 80, 53, 0, 420);
    night3(0.72);
    for i in 7 { shape3(BLOCK, -10 + i * 30.0, 50, -10, 30, 300, 4, if i % 2 == 0 { "#3a2460" } else { "#33205a" }, GRAIN); }
    // The cabinet and its painted floor: a night sky with a planet.
    shape3(BLOCK, 80, 55, -4, 104, 106, 8, "#8a3a4e", GRAIN);
    shape3(BLOCK, 80, 55, -0.6, 94, 98, 1.8, "#27307c");
    shape3(DRUM, 96, 60, 0.4, 40, 40, 0.2, "#4a4fb0"); shape3(DRUM, 98, 58, 0.5, 30, 30, 0.2, "#6b62d0"); ring3(97, 59, 0.6, 26, 1, "#ff9ad0");
    for i in 40 { shape3(DRUM, 36 + 88 * scenic_seed(i * 3.0), 10 + 88 * scenic_seed(i * 3.0 + 1), 0.4, 0.8 + scenic_seed(i + 9.0), 0.8 + scenic_seed(i + 9.0), 0.2, "#fff6c4", NEON); }
    for s in 2 { shape3(BLOCK, 80 + (s * 2 - 1) * 49.0, 55, 3, 5, 104, 9, "#c94a5e", METAL); shape3(BLOCK, 80 + (s * 2 - 1) * 46.0, 55, 5, 1, 98, 1.6, "#ffd24a", METAL); }
    shape3(BLOCK, 80, 5, 4, 102, 5, 11, "#c94a5e", METAL);
    for i in 11 { shape3(BALL, 36 + i * 8.8, 8, 7.6, 2.4, 2.4, 2.4, if ((t * 5) as i64 + i) % 3 == 0 { "#fff0a0" } else { "#8a6a3a" }, if ((t * 5) as i64 + i) % 3 == 0 { NEON } else { 0.0 }); }
    // Guides and flippers.
    for s in 2 { let m = s * 2 - 1.0; let hx = 80 + m * 23; rod3(80 + m * 45, 57, 2.4, hx + m * 2, PY - 1.6, 2.4, 1.8, "#c9d2e6", METAL); rod3(80 + m * 45, 57, 0.6, hx + m * 2, PY - 1.6, 0.6, 1.8, "#ff9ad0"); }
    if fan {
        // One stripe on the flipper for every lane, in the same colour.
        for i in LANES {
            var u = 0.0;
            // Find the spot on the flipper that hits this lane.
            var best = 99.0;
            for k in 41 { let v = k / 40.0; let x0 = PX + LONG * v * cos(REST); let y0 = PY + LONG * v * sin(REST) - 4; let a = leave(v, spread * PI / 180); let e = abs(x0 + (y0 - target_y(i)) * tan(a) - target_x(i)); if e < best { best = e; u = v; } }
            if best > 6 { continue; }
            let x0 = PX + LONG * u * cos(REST); let y0 = PY + LONG * u * sin(REST) - 4;
            for k in 15 { let v = (k + (t * 1.4) % 1) / 15; shape3(BALL, x0 + (target_x(i) - x0) * v, y0 + (target_y(i) - y0) * v, 1, 1.3, 1.3, 0.8, GLOW[i], NEON); }
        }
    }
    for s in 2 {
        let m = 1 - s * 2.0; let hx = 80 - m * 23;
        let a = (REST - 0.95 * w.flip) * m;
        push3(hx, PY, 2.2, if s == 0 { a } else { PI + a });
        shape3(DRUM, 0, 0, 0, 7, 7, 4, "#fff6e6"); shape3(BLOCK, LONG * 0.46, 0, 0, LONG * 0.9, 4.4, 3.6, "#ffffff"); shape3(DRUM, LONG * 0.92, 0, 0, 4.6, 4.6, 3.6, "#ffffff"); shape3(BLOCK, LONG * 0.46, 2.1, 0, LONG * 0.9, 1, 3.8, "#ff4b5c");
        if s == 0 && fan { for i in LANES { for k in 41 { let v = k / 40.0; let x0 = PX + LONG * v * cos(REST); let y0 = PY + LONG * v * sin(REST) - 4; let e = abs(x0 + (y0 - target_y(i)) * tan(leave(v, spread * PI / 180)) - target_x(i)); if e < 1.6 { shape3(BLOCK, LONG * v, 0, 1.9, 2.4, 4.2, 0.4, GLOW[i], NEON); break; } } } }
        shape3(DRUM, 0, 0, 2.2, 3.4, 3.4, 0.8, "#ffd24a", METAL);
        pop3();
    }
    for i in LANES {
        // A lane is a little gate with a lamp.
        let fresh = t - w.hit[i];
        let on = w.lit[i] || (fresh < 1 && sin(t * 30) > 0);
        push3(target_x(i), target_y(i), 0.4, 0, 0, 0, 1 + 0.15 * max(0.0, 1 - fresh * 3));
        shape3(DRUM, 0, 0, 0.2, 13, 13, 0.5, if on { GLOW[i] } else { "#1d2360" }, if on { NEON } else { 0.0 });
        shape3(BLOCK, 0, -4, 4.4, 11, 2.4, 9, if on { GLOW[i] } else { "#59629c" }, if on { NEON } else { METAL });
        shape3(DRUM, 0, -2.6, 5, 6.4, 6.4, 1, "#ffffff", 0, 0, PI / 2);
        shape3(DRUM, 0, -2.2, 5, 3.4, 3.4, 1.1, GLOW[i], 0, 0, PI / 2);
        pop3();
        if fresh < 0.6 { burst3(target_x(i), target_y(i) + 3, 6, fresh / 0.6, 14, GLOW[i], 12); }
    }
    for k in 2 {
        let bx = 66 + k * 28.0; let by = 47 - k * 5.0;
        let kick = if w.bi == k { max(0.0, 1 - (t - w.bump) / 0.25) } else { 0.0 };
        shape3(DRUM, bx, by, 2, 9, 9, 4, "#ffffff"); shape3(DRUM, bx, by, 4.8, 13 + 3 * kick, 13 + 3 * kick, 1.8, if k == 0 { "#ff4b5c" } else { "#3f8bff" }, if kick > 0 { NEON } else { METAL }); shape3(DRUM, bx, by, 6, 6, 6, 0.8, "#ffe27a", NEON);
    }
    shape3(BALL, w.x, w.y, 2.8, 5, 5, 5, "#e8eefc", METAL);
    for k in 3 { torch3([50.0, 80.0, 112.0][k], [40.0, 80.0, 40.0][k], 34, 0, 2 * PI, 80, ["#ffb0d8", "#ffe6c0", "#a8d0ff"][k], 0.85); }
    finish3();
    counter("HITS", w.hits, 2, 3, 27, "#7df7a8");
    counter("LOST", w.lost, 2, 14, 27, "#ff8d98");
    if w.phase == 0 && w.u > 0 { plate("PRESS", 131, 3, 27, "#ffe27a"); }
    else if w.phase == 1 { plate(if w.spot < 0.33 { "HINGE" } else if w.spot < 0.66 { "MIDDLE" } else { "TIP" }, 131, 3, 27, "#8fe8ff"); }
}
