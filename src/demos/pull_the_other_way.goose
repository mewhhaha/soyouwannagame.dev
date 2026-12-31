namespace pull_the_other_way_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A caught ghost bolts one way, then another. Its strength only drains while you lean the opposite
// way, so the fight is about reading where it is going, like a fish on a line.

let LOOP = 28.0;

struct World { gx: f64 = 112, gy: f64 = 44, vx: f64 = 0, vy: f64 = 0, x: f64 = 54, y: f64 = 66, yaw: f64 = 0, foot: f64 = 0, run: f64 = 0, hold: bool = false, power: f64 = 60, dash: f64 = 0, turn: f64 = 0, seed: i64 = 14, good: f64 = 0, caught: i64 = 0, got: f64 = -9, slip: f64 = 0, slips: i64 = 0, wait: f64 = 0, drain: f64 = 0 }
var w = World {};

fn step(ctrl: Pad, changes: f64, rule: bool, strong: f64) {
    let now = sim_time();
    if now - w.got < 1.6 { return; }
    if w.got > 0 { let c = w.caught; let s = w.seed; let x = w.x; let y = w.y; let n = w.slips; w = World { gx: 80 + 44 * cos(c * 2.2), gy: 42, x: x, y: y, seed: s, caught: c, slips: n, .. }; }
    // The ghost picks a new way now and then, and shies away from the walls.
    w.turn -= STEP;
    if w.turn <= 0 {
        w.turn = 1 / changes * (0.7 + 0.6 * roll_dice(w.seed));
        w.dash = roll_dice(w.seed) * 2 * PI;
        let cx = 80 - w.gx; let cy = 56 - w.gy;
        if hypot(cx, cy * 1.6) > 34 { w.dash = atan2(cy, cx) + (roll_dice(w.seed) - 0.5) * 1.6; }
    }
    let d = hypot(w.gx - w.x, w.gy - w.y);
    let n = hypot(ctrl.x, ctrl.y);
    let px = if n > 0 { ctrl.x / n } else { 0.0 };
    let py = if n > 0 { ctrl.y / n } else { 0.0 };
    w.wait -= STEP;
    if !w.hold {
        w.run = n;
        w.x += px * 27 * STEP; w.y += py * 27 * STEP;
        if n > 0 { w.yaw += angle_delta(w.yaw, atan2(py, px)) * 9 * STEP; w.foot += 27 * STEP / 11; }
        w.vx += (cos(w.dash) * 9 - w.vx) * 3 * STEP; w.vy += (sin(w.dash) * 7 - w.vy) * 3 * STEP;
        if (ctrl.action || ctrl.jump) && w.wait <= 0 && d < 46 { w.hold = true; w.slip = 0; }
        w.power = min(60.0, w.power + 4 * STEP);
    } else {
        // +1: you lean exactly against it. -1: you run along with it.
        let against = -(px * cos(w.dash) + py * sin(w.dash));
        w.good += (against * n - w.good) * 10 * STEP;
        w.drain = if rule { max(0.0, against * n) * strong } else { n * strong * 0.35 };
        w.power -= w.drain * STEP;
        // It drags you while you don't resist, and too much of that breaks the beam.
        let drag = if against * n > 0.3 { 5.0 } else { 23.0 };
        w.vx += (cos(w.dash) * drag - w.vx) * 5 * STEP; w.vy += (sin(w.dash) * drag * 0.8 - w.vy) * 5 * STEP;
        let pull = max(0.0, d - 34) * 1.6;
        w.x += ((w.gx - w.x) / max(d, 1.0) * pull + px * 5) * STEP; w.y += ((w.gy - w.y) / max(d, 1.0) * pull + py * 5) * STEP;
        w.run = min(1.0, pull / 12); w.foot += w.run * 20 * STEP / 11;
        w.yaw += angle_delta(w.yaw, atan2(w.gy - w.y, w.gx - w.x)) * 12 * STEP;
        w.slip = clamp(w.slip + (if against * n > 0.3 || (!rule && n > 0) { -0.8 } else { 0.5 }) * STEP, 0, 1);
        if w.slip >= 1 { w.hold = false; w.wait = 1.4; w.slips += 1; w.drain = 0; }
        if w.power <= 0 { w.got = now; w.caught += 1; w.hold = false; w.drain = 0; }
    }
    w.gx = clamp(w.gx + w.vx * STEP, 20, 140); w.gy = clamp(w.gy + w.vy * STEP, 30, 86);
    w.x = clamp(w.x, 14, 146); w.y = clamp(w.y, 28, 94);
}

fn pilot(t: f64) -> Input {
    let d = hypot(w.gx - w.x, w.gy - w.y);
    if t < 0.6 || w.wait > 0.4 { return Input {}; }
    if !w.hold { return Input { x: if d > 34 { (w.gx - w.x) / d } else { 0.0 }, y: if d > 34 { (w.gy - w.y) / d } else { 0.0 }, action: d < 38, .. }; }
    // The first grab goes wrong: it runs after the ghost.
    let m = if w.slips == 0 && w.caught == 0 { 1.0 } else { -1.0 };
    return Input { x: m * cos(w.dash), y: m * sin(w.dash), .. };
}

export "pull-the-other-way" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let changes = number_control("changes", 1);
    let rule = toggle("against");
    let strong = number_control("strength", 14);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), changes, rule, strong); }
    let t = sim_time();
    scene3(t, 0, 0.86, 1.0, "#17102e", "#2c1a48", 80, 54, 4, 390);
    night3(0.66);
    // A parlour in a haunted house.
    shape3(BLOCK, 80, 56, -4, 168, 100, 8, "#5a3a4a", GRAIN);
    for i in 12 { shape3(BLOCK, 80, 14 + i * 7.6, 0.2, 164, 7.3, 0.8, if i % 2 == 0 { "#8a5a4a" } else { "#805244" }, GRAIN); }
    shape3(BLOCK, 80, 60, 0.7, 92, 50, 0.6, "#8a2f4c", GRAIN); shape3(BLOCK, 80, 60, 0.9, 84, 43, 0.6, "#c98a4a"); shape3(BLOCK, 80, 60, 1.1, 80, 40, 0.6, "#a23c5a", GRAIN); for k in 8 { let a = k * PI / 4; shape3(DRUM, 80 + 14 * cos(a), 60 + 10 * sin(a), 1.3, 7, 7, 0.4, "#c98a4a"); }
    shape3(BLOCK, 80, 8, 20, 172, 5, 42, "#4f7a78", GRAIN); for i in 13 { shape3(BLOCK, 4 + i * 12.8, 10.8, 22, 3.6, 0.8, 38, "#5f8f88"); } shape3(BLOCK, 80, 11, 5, 170, 1.4, 11, "#7a4a3a", GRAIN); shape3(BLOCK, 80, 11.4, 11, 170, 1.8, 1.4, "#a8704a");
    push3(80, 13, 0); shape3(BLOCK, 0, 0, 9, 34, 7, 18, "#8a7a84", GRAIN); shape3(BLOCK, 0, 1.4, 7, 22, 7, 13, "#1c1220"); for k in 5 { shape3(CONE, -6 + k * 3.0, 5, 4 + sin(t * 9 + k), 5, 4, 10 + 2 * sin(t * 13 + k * 2), if k % 2 == 0 { "#6fe0ff" } else { "#b8f4ff" }, NEON); } shape3(BLOCK, 0, 1, 19, 38, 9, 2.2, "#a8929c", GRAIN); pop3();
    for s in 2 { let x = 34 + s * 92.0; shape3(BLOCK, x, 10.6, 27, 17, 1.6, 21, "#c98a3c", METAL); shape3(BLOCK, x, 11.4, 27, 13.6, 1.4, 17.4, "#3a4a6a"); shape3(BALL, x, 12.4, 28, 6, 1.4, 7.4, "#d8c0b0"); shape3(BALL, x, 12, 21, 11, 1.4, 7, if s == 0 { "#7a3a5a" } else { "#3a6a5a" }); for k in 2 { shape3(BALL, x + k * 2.4 - 1.2, 13.2, 29, 1, 0.6, 1.4, "#ffe27a", NEON); } }
    for s in 2 { let x = 10 + s * 140.0; shape3(BLOCK, x, 20, 13, 13, 9, 26, "#7a4a3a", GRAIN); for r in 3 { for k in 4 { shape3(BLOCK, x - 4 + k * 2.6, 24.6, 6 + r * 7.6, 2, 1.4, 5, ["#c9504a", "#4a8ac0", "#d0a04a", "#5a9a6a"][(k + r + s) % 4]); } } }
    shape3(BALL, 16, 80, 5, 17, 14, 9, "#6a4a9a", GRAIN); shape3(BALL, 12, 80, 9, 8, 14, 11, "#7a58aa", GRAIN); shape3(DRUM, 144, 84, 5, 13, 13, 10, "#8a5a3a", GRAIN); shape3(DRUM, 144, 84, 10.4, 16, 16, 1.4, "#a8704a", GRAIN); shape3(DRUM, 144, 84, 13, 3, 3, 5, "#fff0d6"); shape3(CONE, 144, 84, 17, 2, 2, 4, "#ffc96a", NEON);
    let held = w.hold;
    let near = w.power / 60;
    let ax = w.x + 9 * cos(w.yaw); let ay = w.y + 9 * sin(w.yaw);
    if held {
        // The beam: rings that run from the ghost into the hose.
        for k in 12 { let u = (k + (t * 2.6) % 1) / 12; let x = w.gx + (ax - w.gx) * u; let y = w.gy + (ay - w.gy) * u; let r = 7.5 * (1 - u) + 1.4; let a = atan2(ay - w.gy, ax - w.gx); push3(x + sin(t * 9 + k) * (1 - u), y, 14 - 5 * u, a, 0, PI / 2); ring3(0, 0, 0, r, 0.9, if w.good > 0.3 { "#8fffc0" } else { "#8fd8ff" }); pop3(); }
        // Two arrows: where it pulls and where you pull.
        let c = clock.prev;
        arrow3(w.gx + 8 * cos(w.dash), w.gy + 8 * sin(w.dash), w.gx + 23 * cos(w.dash), w.gy + 23 * sin(w.dash), 2.4, 4, "#ff6a7a");
        let n = hypot(c.x, c.y);
        if n > 0 { arrow3(w.x + 7 * c.x / n, w.y + 7 * c.y / n, w.x + 23 * c.x / n, w.y + 23 * c.y / n, 2.4, 4, if w.good > 0.3 { "#6fff9a" } else { "#ffc93c" }); }
    }
    let since = t - w.got;
    let shrink = if since < 0.9 && since >= 0 { max(0.0, 1 - since / 0.7) } else { 1.0 };
    if w.got < 0 || since < 0.7 {
        let q = 1 - shrink;
        push3(w.gx + (ax - w.gx) * q, w.gy + (ay - w.gy) * q, 9 + 1.6 * sin(t * 4) - 2 * q, atan2(sin(w.dash), cos(w.dash) + 0.001) * 0.4 + PI / 2 * 0.6, 0, 0, shrink * 1.3);
        let wob = if held { 0.8 * sin(t * 34) } else { 0.0 };
        shape3(BALL, wob, 0, 6, 13, 13, 14, "#a8e8ff", METAL); shape3(CONE, wob, 0, -1, 11, 11, 11, "#7fcff5", 0, 0, 0, PI); shape3(BALL, -4, 0, -5, 5, 5, 5, "#7fcff5");
        for k in 2 { let m = k * 2 - 1.0; shape3(BALL, 5.6 + wob, m * 2.8, 8, 2.4, 3.2, if held { 2.0 } else { 4.0 }, "#fff6a0", NEON); shape3(BALL, 6.8 + wob, m * 2.6, 8, 1, 1.4, if held { 1.4 } else { 2.0 }, "#3a2a5a"); rod3(1, m * 5, 5, 5 + sin(t * 8 + k), m * 9, 7 + 2 * sin(t * 6 + k), 2.6, "#a8e8ff"); }
        shape3(BALL, 6.4 + wob, 0, 3.6, 2, 5, if held { 4.0 } else { 2.0 }, "#3a2a5a");
        pop3();
        torch3(w.gx, w.gy + 4, 14, 0, 2 * PI, 60, "#8fe0ff", 1.0 * shrink);
    }
    var p = Pose {};
    p.stride = w.run; p.phase = w.foot; p.left = 1; p.right = 1; p.lx = 5; p.rx = 4.4; p.ly = -0.8; p.ry = 1.2; p.lz = 6.4; p.rz = 6; p.lean = if held { -0.25 * max(0.0, w.good) } else { 0.0 };
    push3(w.x, w.y, 0.9, w.yaw, 0, 0, 1.4);
    traveller3(p, "#d8503f", "#ffd24a", "#5a3428");
    shape3(ROUND, -4.6, 0, 8, 5, 7, 8, "#e0503a", METAL); shape3(DRUM, -7, 0, 8, 4.4, 4.4, 1.4, "#ffd24a", METAL, 0, 0, PI / 2); rod3(-3, 3.4, 6, 4, 2, 5.6, 1.5, "#59629c"); rod3(4, 1, 5.8, 7.4, 0.4, 6.4, 2, "#c9d2e6", METAL); shape3(CONE, 7.6, 0.4, 6.4, 4, 4, 3, "#c9d2e6", METAL, 0, 0, -PI / 2);
    pop3();
    torch3(w.x, w.y + 4, 20, 0, 2 * PI, 60, "#ffd0a0", 0.9);
    torch3(80, 24, 10, 0, 2 * PI, 80, "#6fd8ff", 0.8); torch3(140, 80, 22, 0, 2 * PI, 60, "#ffc070", 0.8); torch3(28, 60, 40, 0, 2 * PI, 80, "#b0a0ff", 0.7);
    if since < 0.6 && since >= 0 { burst3(ax, ay, 9, since / 0.6, 18, "#b8f4ff", 14); }
    finish3();
    if w.got < 0 { label_number(ceil(max(w.power, 0.0)), 0, screen3(0, w.gx, w.gy, 32), max(12.0, screen3(1, w.gx, w.gy, 32) - 6), if held && w.good > 0.3 { "#8fffc0" } else { "#ffffff" }, 9, 1); }
    counter("CAUGHT", w.caught, 4, 3, 36, "#7df7a8");
    counter("DRAIN", w.drain, 44, 3, 34, if w.drain > 6 { "#7df7a8" } else { "#c9d2f4" });
    gauge("SLIPPING", w.slip, 104, 3, 52, "#ff8d98");
}
