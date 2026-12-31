namespace slice_fruit_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A finger moves in jumps, one dot for every frame. Test the dots alone and a fast swipe skips
// right over the fruit. Test the line between two dots, and nothing slips through.

let LOOP = 24.0;
let MANY = 14;

struct Fruit { on: bool = false, x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, kind: i64 = 0, spin: f64 = 0, cut: f64 = -9, way: f64 = 0, bomb: bool = false }
struct World { all: Fruit[14] = [Fruit {}; 14], next: f64 = 0.4, wave: i64 = 0, seed: i64 = 6, hx: f64 = -1, hy: f64 = -1, held: bool = false, trail: f64[3][16] = [[-9.0; 3]; 16], tn: i64 = 0, sliced: i64 = 0, missed: i64 = 0, stroke: i64 = 0, best: i64 = 0, boom: f64 = -9, stroke_at: f64 = -9, frame: i64 = 0, sx: f64 = 0, sy: f64 = 0, clock: f64 = 0 }
var w = World {};

fn throw(x: f64, vx: f64, high: f64, kind: i64, bomb: bool) {
    for &f in w.all { if !f.on { f = Fruit { true, x, 112, vx, -sqrt(2 * 72 * high), kind, roll_dice(w.seed) * 6, -9, 0, bomb }; return; } }
}

// How close does the line from a to b come to a point?
fn from_line(px: f64, py: f64, ax: f64, ay: f64, bx: f64, by: f64) -> f64 {
    let dx = bx - ax; let dy = by - ay; let l = dx * dx + dy * dy;
    let u = if l > 0 { clamp(((px - ax) * dx + (py - ay) * dy) / l, 0, 1) } else { 0.0 };
    return hypot(px - ax - dx * u, py - ay - dy * u);
}

// The replay swipes from side to side, at the height of the fruit it passes.
fn hand_at(t: f64) -> f64, f64, bool {
    let k = floor((t - 1.5) / 3);
    let u = (t - 1.5 - k * 3) / 0.13;
    if t < 1.5 || u > 1 { return -1, -1, false; }
    let x = if k as i64 % 2 == 0 { 10 + 140 * u } else { 150 - 140 * u };
    var sum = 0.02; var y = 48 * 0.02;
    for f in w.all { if f.on && !f.bomb && f.cut < 0 { let v = exp(-(f.x - x) * (f.x - x) / 160); sum += v; y += f.y * v; } }
    return x, y / sum, true;
}

fn step(x: f64, y: f64, held: bool, line: bool) {
    w.clock += STEP;
    let now = w.clock;
    w.next -= STEP;
    if w.next <= 0 {
        // A handful at once, so that one stroke can take several.
        w.next = 3.0; w.wave += 1;
        let n = 3 + w.wave % 3;
        for i in n { let u = (i + 0.5) / n; throw(22 + 116 * u, (0.5 - u) * 26 + 8 * (roll_dice(w.seed) - 0.5), 58 + 14 * roll_dice(w.seed), (roll_dice(w.seed) * 5) as i64, false); }
        if w.wave % 3 == 0 { throw(if w.wave % 2 == 0 { 34.0 } else { 126.0 }, 0, 34, 0, true); }
    }
    for &f in w.all {
        if !f.on { continue; }
        f.vy += 72 * STEP; f.x += f.vx * STEP; f.y += f.vy * STEP; f.spin += 2.4 * STEP;
        if f.y > 120 { f.on = false; if f.cut < 0 && !f.bomb { w.missed += 1; } }
    }
    // The finger is only read thirty times a second.
    w.frame += 1;
    if w.frame % 2 == 0 { return; }
    if held && w.held {
        for &f in w.all {
            if !f.on || f.cut > 0 { continue; }
            let d = if line { from_line(f.x, f.y, w.hx, w.hy, x, y) } else { hypot(f.x - x, f.y - y) };
            if d < 7.5 && hypot(x - w.hx, y - w.hy) > 1.5 {
                f.cut = now; f.way = atan2(y - w.hy, x - w.hx);
                if f.bomb { w.boom = now; w.stroke = 0; continue; }
                w.sliced += 1; w.stroke += 1; w.best = max(w.best, w.stroke); w.stroke_at = now; w.sx = f.x; w.sy = f.y;
            }
        }
    }
    if held && !w.held { w.stroke = 0; }
    if held { w.trail[w.tn % 16] = [x, y, now]; w.tn += 1; }
    w.held = held; w.hx = x; w.hy = y;
}

let SKIN = ["#3f9f4c", "#ff9a2a", "#ff4b4b", "#8a5a34", "#ffd23c"];
let MEAT = ["#ff5d6c", "#ffc46a", "#fff0d0", "#a8e05c", "#fff0a0"];
let SIZE = [17.0, 13.0, 13.0, 12.0, 14.0];

fn half(kind: i64, side: f64) {
    // Half a fruit: a shell of skin, and the cut face just inside it.
    let s = SIZE[kind];
    push3(0, side * 1.4, 0);
    shape3(BALL, 0, side * s * 0.13, 0, s, s * 0.62, s, SKIN[kind], if kind == 3 { GRAIN } else { METAL });
    push3(0, side * -0.4, 0, 0, PI / 2);
    shape3(DRUM, 0, 0, 0, s * 0.95, s * 0.95, 1.6, if kind == 0 { "#e8ffd8" } else { "#ffffff" }); shape3(DRUM, 0, 0, 0, s * 0.86, s * 0.86, 1.9, MEAT[kind]);
    for k in 6 { let a = k * 1.047; if kind == 0 || kind == 3 { shape3(BALL, s * 0.24 * cos(a), s * 0.24 * sin(a), 0, 1.1, 1.6, 2.4, "#2b2230"); } else if kind == 1 { shape3(CUBE, s * 0.2 * cos(a), s * 0.2 * sin(a), 0, s * 0.36, 0.7, 2.2, "#fff0d0", 0, a); } }
    pop3();
    pop3();
}

export "slice-fruit" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let line = toggle("line");
    let steps, reset = hand_clock(time, dt, LOOP, press_x() >= 0);
    if reset { w = World {}; }
    for i in steps {
        if hand_live() { step(px, py, pointer_down(), line); }
        else { let x, y, on = hand_at(w.clock); step(x, y, on, line); }
    }
    let t = w.clock;
    // Looking straight at a wooden wall: x to the right, y down, z towards you.
    scene3(t, 0, PI / 2, 1.0, "#5a3a2a", "#8a5a3c", 80, 50, 0, 420);
    for i in 11 { shape3(BLOCK, -12 + i * 18.6, 50, -24, 18.2, 190, 6, ["#b57a4c", "#a86f43", "#bd8354"][i % 3], GRAIN); }
    for k in 2 { shape3(BLOCK, 80, 14 + k * 70.0, -20, 260, 9, 3, "#8a5634", GRAIN); }
    // A round paper window with a branch of blossom.
    shape3(DRUM, 80, 47, -19, 74, 74, 3, "#7a3a2c", GRAIN); shape3(DRUM, 80, 47, -18, 67, 67, 3, "#fff0d0"); shape3(DRUM, 94, 35, -17, 21, 21, 3, "#ff8a6a");
    rod3(46, 68, -14, 84, 50, -14, 2.6, "#6a4030"); rod3(68, 58, -14, 78, 36, -14, 1.7, "#6a4030"); rod3(84, 50, -14, 106, 52, -14, 1.5, "#6a4030");
    for k in 16 { let u = k / 15.0; shape3(BALL, 54 + 50 * u + 3 * sin(k * 2.0), 62 - 14 * u - 14 * scenic_seed(k + 5.0) * (1 - abs(u - 0.45)), -12, 5, 5, 3, if k % 3 == 0 { "#ffffff" } else { "#ff9ac0" }); }
    for f in w.all {
        if !f.on { continue; }
        let u = t - f.cut;
        if f.bomb {
            if f.cut > 0 { continue; }
            push3(f.x, f.y, 0, f.spin); shape3(BALL, 0, 0, 0, 14, 14, 14, "#2b2f4e", METAL); shape3(DRUM, 0, -7, 0, 5, 5, 4, "#59629c", METAL, 0, PI / 2); rod3(0, -8, 0, 4, -12, 0, 1, "#e8d8b0"); shape3(GEM, 4.4, -12.6, 0, 4 + sin(t * 30), 4 + sin(t * 30), 4, "#ffb93f", NEON); shape3(CUBE, 0, 0, 7, 8, 2, 0.6, "#ff4b5c", 0, 0.78); shape3(CUBE, 0, 0, 7, 8, 2, 0.6, "#ff4b5c", 0, -0.78); pop3();
            continue;
        }
        if f.cut < 0 {
            push3(f.x, f.y, 0, f.spin, 0.5);
            let s = SIZE[f.kind];
            shape3(BALL, 0, 0, 0, s, s, s, SKIN[f.kind], if f.kind == 3 { GRAIN } else { METAL });
            if f.kind == 0 { for k in 4 { shape3(BALL, 0, 0, 0, s * 1.02, s * 0.2, s * 1.02, "#2b7a3a", 0, k * PI / 4); } }
            rod3(0, -s * 0.45, 0, 1, -s * 0.62, 0, 1, "#6a4030"); if f.kind != 3 { shape3(BALL, 3, -s * 0.56, 0, 5, 2.4, 1.2, "#5fc04a", 0, 0.4); }
            pop3();
        } else {
            for k in 2 {
                // The halves part to both sides of the stroke and keep the old flight.
                let m = k * 2 - 1.0;
                push3(f.x - m * sin(f.way) * u * 24, f.y + m * cos(f.way) * u * 24, 0, f.way, 0, 0, 1);
                push3(0, 0, 0, 0, m * min(1.1, u * 3)); half(f.kind, m); pop3();
                pop3();
            }
            if u < 0.5 { for k in 14 { let a = k * 0.449; let d = 26 * u * (1.6 + scenic_seed(k + f.x)); shape3(BALL, f.x + d * cos(a), f.y + d * sin(a) + 30 * u * u, 6, 3.4 * (1 - u * 2), 3.4 * (1 - u * 2), 3, MEAT[f.kind], NEON); } }
        }
    }
    // The blade: a strip through the last positions. The dots are what the finger really reported.
    for k in 15 {
        if k + 1 >= w.tn { break; }
        let a = w.trail[(w.tn - 1 - k) % 16]; let b = w.trail[(w.tn - 2 - k) % 16];
        let age = t - b[2];
        if age > 0.4 || age < 0 || a[2] - b[2] > 0.05 { break; }
        let s = 1 - age / 0.4;
        if line { rod3(a[0], a[1], 13, b[0], b[1], 13, 2.8 * s, "#d8fbff", NEON); }
        shape3(BALL, a[0], a[1], 15, 3 * s + 0.6, 3 * s + 0.6, 2, if line { "#ffffff" } else { "#ff6a7a" }, NEON);
    }
    if t - w.boom < 0.6 { for k in 20 { let u = (t - w.boom) / 0.6; let a = k * 0.9; shape3(ROCK, 80 + 80 * u * cos(a), 50 + 50 * u * sin(a), 14, 14 * (1 - u), 14 * (1 - u), 14 * (1 - u), if k % 2 == 0 { "#ffb93f" } else { "#ff5d3d" }, NEON, k); } }
    finish3();
    counter("SLICED", w.sliced, 4, 3, 38, "#7df7a8");
    counter("MISSED", w.missed, 46, 3, 38, if w.missed > 0 { "#ff8d98" } else { "#c9d2f4" });
    counter("BEST STROKE", w.best, 108, 3, 48, "#ffe27a");
    if t - w.stroke_at < 0.9 && w.stroke > 1 { label_number(w.stroke, 0, w.sx, w.sy - 18, "#fff0a0", 13, 1); }
}
