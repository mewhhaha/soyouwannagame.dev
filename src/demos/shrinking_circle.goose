namespace shrinking_circle_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Two circles: the one that hurts now and the one that comes next. The next always lies completely
// inside the current one, so there is a way for everybody, and everybody ends up in one spot.

let LOOP = 30.0;
let MANY = 24;

struct Bot { x: f64 = 0, y: f64 = 0, life: f64 = 100, yaw: f64 = 0, foot: f64 = 0, run: bool = false, gone: f64 = -9, slow: f64 = 1 }
struct World { all: Bot[24] = [Bot {}; 24], x: f64 = 80, y: f64 = 54, r: f64 = 62, ax: f64 = 80, ay: f64 = 54, ar: f64 = 62, nx: f64 = 80, ny: f64 = 54, nr: f64 = 62, clock: f64 = 0, seed: i64 = 11, round: i64 = 0, moving: bool = false }
var w = World {};
let FLAT = 0.66;         // the island is drawn wider than deep

fn choose(shrink: f64, inside: bool) {
    w.ax = w.x; w.ay = w.y; w.ar = w.r;
    w.nr = max(w.r * shrink / 100, 5.0);
    // A random point, no further from the old centre than the difference of the two sizes.
    let a = roll_dice(w.seed) * 2 * PI;
    let far = sqrt(roll_dice(w.seed)) * (if inside { w.r - w.nr } else { 58.0 });
    w.nx = (if inside { w.x } else { 80.0 }) + far * cos(a);
    w.ny = (if inside { w.y } else { 54.0 }) + far * sin(a) * FLAT;
    w.clock = 0; w.round += 1;
}

fn start(shrink: f64, inside: bool) {
    w = World {};
    for i in MANY {
        let a = i * 2.399; let d = 9 + 50 * sqrt((i + 0.5) / MANY);
        w.all[i] = Bot { x: 80 + d * cos(a), y: 54 + d * FLAT * sin(a), slow: 0.75 + 0.5 * roll_dice(w.seed), .. };
    }
    choose(shrink, inside);
}
fn out(x: f64, y: f64, cx: f64, cy: f64, r: f64) -> bool { return hypot(x - cx, (y - cy) / FLAT) > r; }

fn step(ctrl: Pad, shrink: f64, wait: f64, inside: bool) {
    let now = sim_time();
    w.clock += STEP;
    let u = (w.clock - wait) / 3.0;
    w.moving = u > 0 && w.nr < w.ar;
    if u > 0 {
        let k = min(u, 1.0);
        // Centre and size slide together, so the old circle never cuts the new one.
        w.x = w.ax + (w.nx - w.ax) * k; w.y = w.ay + (w.ny - w.ay) * k; w.r = w.ar + (w.nr - w.ar) * k;
        if u >= 1 { choose(shrink, inside); }
    }
    for i in MANY {
        var b .= w.all[i];
        if b.gone > 0 { continue; }
        var gx = 0.0; var gy = 0.0;
        if i == 0 && playing() { gx = ctrl.x; gy = ctrl.y; }
        else {
            // Bots wait a little, then run for the next circle.
            let late = 0.3 + (i % 5) * 0.32;
            if w.clock > late && out(b.x, b.y, w.nx, w.ny, w.nr * 0.8) { gx = w.nx - b.x; gy = w.ny - b.y; }
            else if out(b.x, b.y, w.x, w.y, w.r * 0.97) { gx = w.x - b.x; gy = w.y - b.y; }
        }
        for o in w.all { if o.gone < 0 { let d = hypot(o.x - b.x, o.y - b.y); if d > 0.01 && d < 5 { gx += (b.x - o.x) / d * 7; gy += (b.y - o.y) / d * 7; } } }
        let d = hypot(gx, gy);
        b.run = d > 0.5;
        if b.run { let v = if i == 0 && playing() { 17.0 } else { 14.5 * b.slow }; b.x += gx / d * v * STEP; b.y += gy / d * v * STEP; b.yaw += angle_delta(b.yaw, atan2(gy, gx)) * 9 * STEP; b.foot += v * STEP / 9; }
        if out(b.x, b.y, 80, 54, 68) { b.x += (80 - b.x) * 0.02; b.y += (54 - b.y) * 0.02; }
        // Later storms hurt more.
        if out(b.x, b.y, w.x, w.y, w.r) { b.life -= (8.0 + 7 * w.round) * STEP; if b.life <= 0 { b.gone = now; } }
    }
}

let COATS = ["#ff3b4e", "#3f8bff", "#ffc02e", "#43c77a", "#b56cff", "#ff8a3d", "#4fd0e0", "#f08ac0"];

export "shrinking-circle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shrink = number_control("shrink", 60);
    let wait = number_control("wait", 2);
    let inside = toggle("inside");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(shrink, inside); }
    for i in steps { step(tick(Input {}), shrink, wait, inside); }
    let t = sim_time();
    scene3(t, 0, 0.9, 1.0, "#6fc4ea", "#d8f2ee", 80, 53, 2, 400);
    shape3(BLOCK, 80, 50, -8, 800, 700, 6, "#2f9fd0", WAVES);
    // The island.
    for k in 14 { let a = k * 0.449; shape3(DRUM, 80 + 46 * cos(a), 54 + 28 * sin(a), -4, 60 + 12 * scenic_seed(k + 3.0), 42 + 10 * scenic_seed(k + 7.0), 5.4, "#f4dfa6", GRAIN); }
    for k in 14 { let a = k * 0.449; shape3(DRUM, 80 + 44 * cos(a), 54 + 26 * sin(a), -3.4, 54 + 10 * scenic_seed(k + 3.0), 37 + 8 * scenic_seed(k + 7.0), 6, if k % 2 == 0 { "#7fcb58" } else { "#86d05e" }, GRAIN); }
    shape3(DRUM, 80, 54, -3.4, 100, 62, 6, "#82cd5a", GRAIN);
    for k in 9 { let u = k / 8.0; shape3(DRUM, 28 + 104 * u, 60 - 12 * sin(u * 5), -2.8, 16, 6, 6, "#d9c08c", GRAIN); }
    shape3(DRUM, 104, 72, -2.8, 26, 13, 6, "#4fb8e4", WAVES);
    lodge3(60, 42, 0.4, 0.62, "#e05a4a"); lodge3(72, 36, 0.4, 0.5, "#3f86c4"); lodge3(100, 42, 0.4, 0.55, "#e0a13c"); lodge3(46, 72, 0.4, 0.5, "#8a5cc4"); lodge3(118, 56, 0.4, 0.5, "#e05a4a");
    for i in 46 {
        let a = i * 2.399 + 0.7; let d = 14 + 50 * sqrt(i / 46.0);
        let x = 80 + d * cos(a); let y = 54 + d * FLAT * sin(a);
        if hypot((x - 104) / 15, (y - 72) / 8) < 1 { continue; }
        if i % 3 == 0 { shape3(ROCK, x, y, 1, 4, 3.4, 3, "#a8a2ae", GRAIN, i); } else if i % 3 == 1 { pine3(x, y, 0.2, 0.62); } else { leafy3(x, y, 0.2, 0.55, i % 2); }
    }
    // The storm is a wall of light, and everything beyond it glows violet.
    for k in 84 {
        let a = k * PI / 42 + t * 0.06;
        let x = w.x + w.r * cos(a); let y = w.y + w.r * sin(a) * FLAT;
        shape3(CUBE, x, y, 5 + 1.6 * sin(k * 1.7 + t * 5), 0.5, w.r * PI / 42 * 0.55, 9 + 4 * sin(k * 2.3 + t * 3), if k % 2 == 0 { "#b86cff" } else { "#e08cff" }, NEON, atan2(sin(a) * FLAT, cos(a)));
    }
    for k in 90 { let a = k * 2.399; let d = 74 * sqrt(k / 90.0); let x = 80 + d * cos(a); let y = 54 + d * FLAT * sin(a); if out(x, y, w.x, w.y, w.r + 2) { let u = (t * 0.7 + k * 0.37) % 1; shape3(GEM, x, y, 1 + 12 * u, 1.7 * (1 - u), 1.7 * (1 - u), 3 * (1 - u), "#c98cff", NEON); } }
    // The next circle, white on the ground.
    for k in 48 { if k % 2 == 1 { continue; } let a = k * PI / 24 - t * 0.2; shape3(CUBE, w.nx + w.nr * cos(a), w.ny + w.nr * sin(a) * FLAT, 1, 1, w.nr * PI / 24 * 0.9, 0.7, "#ffffff", NEON, atan2(sin(a), cos(a) * FLAT)); }
    var left = 0;
    for b, i in w.all {
        if b.gone > 0 { if t - b.gone < 0.8 { burst3(b.x, b.y, 4, (t - b.gone) / 0.8, 12, "#e08cff", 10); } continue; }
        left += 1;
        if i == 0 {
            var p = Pose {}; p.stride = if b.run { 1.0 } else { 0.0 }; p.phase = b.foot;
            push3(b.x, b.y, 0.4, b.yaw, 0, 0, 0.95); traveller3(p, "#ff3b4e", "#ffd24a", "#5a3428"); pop3();
            shape3(CONE, b.x, b.y, 17 + sin(t * 5), 3.4, 3.4, 4, "#ff3b4e", NEON, 0, 0, PI);
        } else { peg3(b.x, b.y, 0.4, b.yaw, if b.run { b.foot * 6 } else { 0.0 }, COATS[i % 8], if i % 3 == 0 { "#5a3428" } else if i % 3 == 1 { "#e0b050" } else { "#2b2230" }, 0.66); }
        if b.life < 99 { shape3(CUBE, b.x, b.y, 12.5, 7, 0.8, 1.2, "#22264a"); shape3(CUBE, b.x - 3.4 * (1 - b.life / 100), b.y + 0.5, 12.5, 6.8 * b.life / 100, 0.8, 0.9, "#ff5d8a", NEON); }
    }
    finish3();
    counter("STILL IN", left, 4, 3, 38, "#7df7a8");
    counter("CIRCLE", w.round, 46, 3, 34);
    if w.moving { plate("IT MOVES", 84, 3, 36, "#e0a6ff"); } else { counter("MOVES IN", max(0.0, wait - w.clock), 84, 3, 44, "#8fe8ff", 1); }
}
