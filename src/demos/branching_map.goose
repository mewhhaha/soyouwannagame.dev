namespace branching_map_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Draw the map by walking it. A few walkers start at one side and take one step at a time, straight
// on or to a neighbour. Every place they touch is a room, so every room has a way in and a way out.

let LOOP = 18.0;
let COLS = 11;           // steps from the start to the boss
let ROWS = 6;
let MOST = 6;

struct World { walk: i64[66] = [0; 66], kind: i64[66] = [-1; 66], seed: i64 = 0, at: i64 = -1, pick: i64 = 0, cx: f64 = 6, cy: f64 = 54, trail: i64[11] = [-1; 11], made: i64 = 0, wait: f64 = 0, spread: i64 = 0 }
var w = World {};
fn at_x(c: f64) -> f64 { return 22 + c * 11.6; }
fn at_y(c: i64, r: i64) -> f64 { return 54 + (r - 2.5) * 13.2 + 3.4 * (scenic_seed(c * 7.0 + r * 3.0 + w.seed) - 0.5); }

fn crosses(c: i64, a: i64, b: i64, upto: i64) -> bool {
    // Two roads between the same columns cross when their ends swap sides.
    for k in upto {
        let p = w.walk[k * COLS + c];
        let q = w.walk[k * COLS + c + 1];
        if (p - a) * (q - b) < 0 { return true; }
    }
    return false;
}

fn crossings() -> i64 {
    var n = 0;
    for c in COLS - 1 { for k in w.made { if crosses(c, w.walk[k * COLS + c], w.walk[k * COLS + c + 1], k) { n += 1; } } }
    return n;
}

fn build(seed: i64, many: i64, tidy: bool) {
    w = World { seed: seed, made: many, .. };
    var dice = seed * 7919 + 5;
    for i in 6 { let _ = roll_dice(dice); }
    for k in many {
        var r = (roll_dice(dice) * ROWS) as i64;
        // The first two start apart, so there is always a choice.
        if k == 1 && r == w.walk[0] { r = (r + 3) % ROWS; }
        for c in COLS {
            w.walk[k * COLS + c] = r;
            if c == COLS - 1 { break; }
            var next = r;
            for tries in 8 {
                next = clamp(r + (roll_dice(dice) * 3) as i64 - 1, 0, ROWS - 1);
                if !tidy || !crosses(c, r, next, k) { break; }
                next = r;
            }
            if tidy && crosses(c, r, next, k) { next = r; }
            r = next;
        }
    }
    for k in many {
        for c in COLS {
            let i = w.walk[k * COLS + c] * COLS + c;
            if w.kind[i] >= 0 { continue; }
            // 0 fight, 1 elite, 2 rest, 3 shop, 4 treasure, 5 unknown. A few rules, then dice.
            let u = roll_dice(dice);
            w.kind[i] = if c == 0 { 0 } else if c == COLS - 1 { 2 } else if c == 5 { 4 } else if u < 0.42 { 0 } else if u < 0.58 { 5 } else if u < 0.72 { if c < 4 { 0 } else { 1 } } else if u < 0.86 { if c < 4 { 5 } else { 2 } } else { 3 };
        }
    }
}

fn linked(c: i64, a: i64, b: i64) -> bool {
    for k in w.made { if w.walk[k * COLS + c] == a && w.walk[k * COLS + c + 1] == b { return true; } }
    return false;
}
fn row_now() -> i64 { return if w.at < 0 { -1 } else { w.trail[w.at] }; }
fn can_go(r: i64) -> bool {
    if w.at >= COLS - 1 { return false; }
    if w.at < 0 { return w.kind[r * COLS] >= 0; }
    return linked(w.at, row_now(), r);
}

fn step(ctrl: Pad, was: Input, many: i64, tidy: bool) {
    let tx = if w.at < 0 { 8.0 } else { at_x(w.at) };
    let ty = if w.at < 0 { 54.0 } else { at_y(w.at, row_now()) };
    w.cx += (tx - w.cx) * 7 * STEP;
    w.cy += (ty - w.cy) * 7 * STEP;
    if w.at >= COLS - 1 {
        w.wait += STEP;
        if w.wait > 2 { let s = w.seed + 1; build(s, many, tidy); }
        return;
    }
    if !can_go(w.pick) { for r in ROWS { if can_go(r) { w.pick = r; break; } } }
    if ctrl.y != 0 && was.y != ctrl.y {
        var r = w.pick;
        loop { r += ctrl.y as i64; if r < 0 || r >= ROWS { break; } if can_go(r) { w.pick = r; break; } }
    }
    if ctrl.action_pressed || ctrl.jump_pressed || (ctrl.x > 0 && was.x <= 0) { w.at += 1; w.trail[w.at] = w.pick; }
}

fn pilot(t: f64) -> Input {
    if t < 5.2 { return Input {}; }
    let u = (t - 5.2) % 1.0;
    if u > 0.3 && u < 0.4 { return Input { y: if floor(t) as i64 % 3 == 0 { -1.0 } else { 1.0 } }; }
    return Input { x: if u > 0.7 && u < 0.8 { 1.0 } else { 0.0 } };
}

fn room(kind: i64, x: f64, y: f64, size: f64, lit: bool, t: f64) {
    push3(x, y, 1, 0, 0, 0, size);
    shape3(DRUM, 0, 0, 0.6, 9, 9, 1.4, if lit { "#ffe08a" } else { "#c9a878" }, if lit { METAL } else { GRAIN });
    if kind == 0 {
        // Two crossed swords.
        for s in 2 { push3(0, 0, 2.4 + s * 0.4, 0.8 + s * PI / 2); shape3(CUBE, 1, 0, 0, 7, 1.1, 0.5, "#dfe6f2", METAL); shape3(CUBE, -2.6, 0, 0, 0.9, 3, 0.8, "#ffc53d"); shape3(CUBE, -3.8, 0, 0, 2, 0.9, 0.8, "#7a4a2f"); pop3(); }
    } else if kind == 1 {
        shape3(BALL, 0, 0, 4, 6, 6, 5.4, "#f4efe4"); shape3(ROUND, 0, 2, 2.4, 3.6, 3, 2, "#f4efe4");
        for s in 2 { shape3(BALL, s * 2.6 - 1.3, 2.6, 4.4, 1.8, 1.4, 1.9, "#ff3b4a", NEON); shape3(CONE, s * 5.6 - 2.8, -1, 7, 1.6, 1.6, 4, "#c9384e", 0, 0, 0, s * 0.8 - 0.4); }
    } else if kind == 2 {
        for k in 3 { let a = k * PI / 3; rod3(3.4 * cos(a), 3.4 * sin(a), 1.8, -3.4 * cos(a), -3.4 * sin(a), 1.8, 0.7, "#7a4a2f"); }
        shape3(CONE, 0, 0, 5, 4.6, 4.6, 7 + sin(t * 9 + x), "#ff8a2a", NEON); shape3(CONE, 0.4, 0.6, 4.2, 2.6, 2.6, 4.6, "#ffe45c", NEON);
    } else if kind == 3 {
        shape3(ROUND, 0, 0, 3.6, 5.4, 5, 5, "#e0a13c"); shape3(DRUM, 0, 0, 6.4, 2.4, 2.4, 1.6, "#b5713c"); shape3(BALL, 0, 0, 7.6, 3.6, 3.6, 1.8, "#e0a13c"); shape3(DRUM, 0, 2.7, 3.6, 2.2, 2.2, 0.4, "#ffe27a", METAL, 0, PI / 2);
    } else if kind == 4 {
        shape3(BLOCK, 0, 0, 3, 7, 5, 3.6, "#b5713c", GRAIN); shape3(DRUM, 0, 0, 4.8, 5, 5, 7, "#c98c4e", GRAIN, PI / 2, PI / 2); shape3(BLOCK, 0, 2.6, 4.4, 1.6, 0.8, 2, "#ffd24a", METAL);
    } else {
        for k in 6 { let a = -0.4 + k * 0.7; shape3(BALL, -2 * cos(a + 0.2), -1.6 - 2 * sin(a) + 1, 2.6, 1.3, 1.3, 1.3, "#7d6bff", NEON); }
        shape3(BALL, 0.2, 1.2, 2.6, 1.3, 1.3, 1.3, "#7d6bff", NEON); shape3(BALL, 0.2, 3.2, 2.6, 1.5, 1.5, 1.5, "#7d6bff", NEON);
    }
    pop3();
}

export "branching-map" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let many = number_control("walkers", 6) as i64;
    let tidy = toggle("tidy");
    let seed = number_control("seed", 13) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset || many != w.made { build(seed, many, tidy); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, many, tidy); }
    let t = sim_time();
    // The walkers draw the map in the first few seconds.
    let grown = if playing() { 99.0 } else { t * 2.4 };
    scene3(t, 0, 1.06, 1.0, "#3a2438", "#5a3a4a", 80, 53, 0, 420);
    table3("#6a4238", "#5e3a32", "#754a3e");
    // A parchment with curled ends.
    shape3(BLOCK, 80, 54, 0.6, 152, 90, 1.2, "#ecd6a4", GRAIN);
    for s in 2 { shape3(DRUM, 4 + s * 152.0, 54, 1.8, 5, 5, 92, "#dcc08a", GRAIN, 0, PI / 2); }
    for i in 16 { shape3(PEAK, 12 + scenic_seed(i * 3.0 + seed) * 136, 16 + (i % 2) * 77 - 3 * scenic_seed(i + 2.0), 2, 6, 5, 3.4, "#c9ad78", GRAIN, 0); }
    let coats = ["#ff6b57", "#4f9bff", "#3fbf7a", "#ffb52e", "#b56cff", "#ff8ad0"];
    for k in many {
        for c in COLS {
            let born = grown - k * 0.7 - c * 0.42;
            if born < 0 { break; }
            let r = w.walk[k * COLS + c];
            let x = at_x(c);
            let y = at_y(c, r);
            if c < COLS - 1 {
                let u = clamp(born / 0.42, 0.0, 1.0);
                let nx = at_x(c + 1);
                let ny = at_y(c + 1, w.walk[k * COLS + c + 1]);
                let done = w.at > c && w.trail[c] == r && w.trail[c + 1] == w.walk[k * COLS + c + 1];
                let open = w.at == c && row_now() == r;
                for i in 7 { let v = (i + 0.5) / 7; if v < u { shape3(CUBE, x + (nx - x) * v, y + (ny - y) * v, 1.3, 1.1, 0.9, 0.5, if done { "#c9384e" } else if open { "#ff8a2a" } else { "#8a6a4e" }, if done || open { NEON } else { 0.0 }, atan2(ny - y, nx - x)); } }
                if grown < 14 && u > 0 && u < 1 { peg3(x + (nx - x) * u, y + (ny - y) * u, 1.4, atan2(ny - y, nx - x), t * 14, coats[k], "#3a2a4a", 0.62); }
            }
        }
    }
    for i in 66 {
        if w.kind[i] < 0 { continue; }
        let c = i % COLS;
        let r = i / COLS;
        var born = -1.0;
        for k in many { if w.walk[k * COLS + c] == r { born = max(born, grown - k * 0.7 - c * 0.42); } }
        if born < 0 { continue; }
        let next = c == w.at + 1 && can_go(r) && grown > 9;
        let size = min(1.0, born * 4) * (if next { 1.0 + 0.07 * sin(t * 7) } else { 0.88 });
        room(w.kind[i], at_x(c), at_y(c, r), size, next, t);
        if next && r == w.pick { ring3(at_x(c), at_y(c, r), 2, 6.4, 1, "#ff5d6c"); }
        if c <= w.at && w.trail[c] == r { ring3(at_x(c), at_y(c, r), 1.6, 5.2, 0.8, "#c9384e"); }
    }
    // The boss waits at the end.
    push3(152, 54, 1, 0, 0, 0, 1.0 + 0.03 * sin(t * 3));
    shape3(BALL, 0, 0, 7, 11, 11, 12, "#6a2f8a"); for s in 2 { shape3(CONE, 0, s * 9 - 4.5, 14, 3, 3, 8, "#f4efe4", 0, 0, 0.5 - s, 0); shape3(BALL, -4.6, s * 4 - 2.0, 8.6, 1.8, 2, 2.4, "#ffe45c", NEON); }
    pop3();
    if grown > 9 { peg3(w.cx, w.cy, 2, 0, w.cx * 0.8, "#f4f6ff", "#e8353f", 1.15); }
    finish3();
    var rooms = 0;
    for k in w.kind { if k >= 0 { rooms += 1; } }
    counter("WALKERS", many, 4, 3, 40);
    counter("CROSSINGS", crossings(), 58, 3, 46, if crossings() > 0 { "#ff8d98" } else { "#7df7a8" });
    counter("ROOMS", rooms, 122, 3, 34);
}
