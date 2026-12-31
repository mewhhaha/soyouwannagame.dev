namespace block_signals_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The track is cut into blocks with a signal at the start of each. A signal knows one thing: is
// there a train in the next block? A train waits until there is not.

let LOOP = 30.0;
let HALF = 36.0;
let R = 30.0;
let LONG = 27.0;         // engine and two wagons
let TOP = 34.0;

struct Train { at: f64 = 0, speed: f64 = 0, wreck: f64 = -9, wait: f64 = 0, trips: i64 = 0 }
struct World { all: Train[6] = [Train {}; 6], many: i64 = 4, home: i64 = 0, crashes: i64 = 0, held: bool = false }
var w = World {};

fn start(many: i64) {
    w = World { many: many, .. };
    let whole = oval_length(HALF, R);
    for i in many { w.all[i] = Train { at: whole * (many - i) / (many + 0.0) + 10, speed: TOP, .. }; }
}
fn along(v: f64) -> f64 { let whole = oval_length(HALF, R); var d = v % whole; if d < 0 { d += whole; } return d; }

// Is any part of another train inside this block?
fn taken(part: i64, blocks: i64, me: i64) -> bool {
    let size = oval_length(HALF, R) / blocks;
    for i in w.many {
        if i == me { continue; }
        let into = along(w.all[i].at - part * size);
        if into < size + LONG { return true; }
    }
    return false;
}

fn step(ctrl: Pad, blocks: i64, signals: bool) {
    let whole = oval_length(HALF, R);
    let size = whole / blocks;
    if ctrl.action_pressed || ctrl.jump_pressed { w.held = !w.held; }
    for i in w.many {
        var a .= w.all[i];
        if sim_time() - a.wreck < 2.5 { a.speed = 0; continue; }
        a.wait -= STEP;
        var room = 999.0;
        if signals {
            // How far to the next signal, and is it red?
            let here = (along(a.at) / size) as i64;
            let left = size - along(a.at) % size;
            if left < 30 && taken((here + 1) % blocks, blocks, i) { room = left - 1.2; }
        }
        if i == 0 && w.held { room = 0; }
        if a.wait > 0 { room = 0; }
        let want = min(TOP, sqrt(max(0.0, 2 * 26 * room)));
        a.speed += clamp(want - a.speed, -60 * STEP, 22 * STEP);
        let was = along(a.at);
        a.at += max(0.0, a.speed) * STEP;
        // The platform: stop, let people on, go on.
        if was < HALF + 13 && along(a.at) >= HALF + 13 && a.trips * whole < a.at - 60 { a.wait = 1.6; a.trips += 1; w.home += 1; a.speed = 0; }
        for k in w.many {
            if k == i || sim_time() - w.all[k].wreck < 2.5 { continue; }
            if along(w.all[k].at - a.at) < LONG && along(w.all[k].at - a.at) > LONG - 6 && a.speed > 4 { a.wreck = sim_time(); a.at -= 14; w.crashes += 1; }
        }
    }
}

fn pilot(t: f64) -> Input {
    for a in [11.0, 15.5] { if t >= a && t < a + 0.1 { return Input { action: true }; } }
    return Input {};
}

let PAINT = ["#ff4b5c", "#3f8bff", "#ffc02e", "#43c77a", "#b56cff", "#ff8a3d"];

fn wagon(s: f64, c: const u8[:], front: bool, off: f64, t: f64) {
    let x, y, a = oval(s, HALF, R);
    push3(80 + x, 55 + y, 1.6 + 3 * off * (1 - off) * 3, a + off * 0.8, off * 0.4, 0, 1);
    shape3(BLOCK, 0, 0, 1.2, 8, 5.4, 1.6, "#2b2f4e");
    for k in 4 { shape3(DRUM, (k % 2) * 4.8 - 2.4, (k / 2) * 5 - 2.5, 0.8, 1.8, 1.8, 0.8, "#c9d2e6", METAL, 0, PI / 2); }
    if front {
        shape3(DRUM, 0.9, 0, 3.8, 4.6, 4.6, 6, c, METAL, 0, 0, PI / 2);
        shape3(BLOCK, -2.4, 0, 4.4, 3.2, 5.4, 5.4, c); shape3(BLOCK, -2.4, 0, 7.4, 4.2, 6.2, 0.9, "#fff6e6");
        rod3(2.4, 0, 5, 2.4, 0, 8, 0.9, "#2b2f4e"); shape3(DRUM, 2.4, 0, 8.2, 2.4, 2.4, 0.9, "#ffd24a", METAL);
        shape3(BALL, 4.2, 0, 4, 1.6, 1.8, 1.8, "#fff6c4", NEON);
    } else {
        shape3(BLOCK, 0, 0, 3.4, 7.6, 5.4, 3.6, "#fff0d6"); shape3(ROUND, 0, 0, 5.5, 8, 6, 1.8, c);
        for k in 2 { shape3(BLOCK, 0, k * 5.6 - 2.8, 3.8, 5.4, 0.2, 1.3, "#bfe9ff", METAL); }
    }
    pop3();
}

export "block-signals" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let many = number_control("trains", 4) as i64;
    let blocks = number_control("blocks", 9) as i64;
    let signals = toggle("signals");
    let steps, reset = advance(time, dt, LOOP);
    if reset || many != w.many { start(many); }
    for i in steps { step(tick(pilot(sim_time())), blocks, signals); }
    let t = sim_time();
    let whole = oval_length(HALF, R);
    let size = whole / blocks;
    scene3(t, 0, 0.98, 1.0, "#a4dcf5", "#e4f6e0", 80, 54, 0, 420);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.4, "#86c95f", GRAIN);
    // Track: ballast coloured by block, sleepers and two rails.
    for i in 108 {
        let s = whole * i / 108;
        let x, y, a = oval(s, HALF, R);
        let b = (s / size) as i64;
        let busy = taken(b, blocks, -1);
        shape3(BLOCK, 80 + x, 55 + y, -0.3, 3.5, 9.6, 1.2, if signals && busy { "#e8907c" } else if b % 2 == 0 { "#cfc3a8" } else { "#bfb296" }, GRAIN, a);
        shape3(BLOCK, 80 + x, 55 + y, 0.5, 1, 7.4, 0.6, "#7a5230", GRAIN, a);
        for k in 2 { let o = k * 4.4 - 2.2; shape3(BLOCK, 80 + x - o * sin(a), 55 + y + o * cos(a), 1.1, 3.4 + 0.3 * k, 0.6, 0.7, "#c9d2e6", METAL, a); }
    }
    // Station in front, village and lake in the middle.
    shape3(BLOCK, 88, 95.4, 0.8, 46, 6, 2.6, "#e6d3ac", GRAIN);
    shape3(BLOCK, 88, 92.6, 2.2, 46, 0.8, 0.4, "#ffd24a");
    for k in 5 { peg3(70 + k * 9.0, 95.6, 2.2, -PI / 2 + 0.4 * sin(k * 2.0), 0, PAINT[(k + 1) % 6], "#5a3428", 0.62); }
    shape3(DRUM, 74, 57, -0.7, 34, 22, 0.8, "#54b9e0", WAVES); shape3(DRUM, 88, 61, -0.7, 22, 13, 0.8, "#54b9e0", WAVES);
    lodge3(54, 48, 0, 0.5, "#e05a4a"); lodge3(106, 47, 0, 0.55, "#3f86c4"); lodge3(112, 64, 0, 0.46, "#e0a13c");
    for i in 26 {
        let a = i * 2.399;
        let far = if i < 9 { 17 + 3.5 * scenic_seed(i * 5.0) } else { 0.0 };
        let x = if i < 9 { 80 + 1.9 * far * cos(a) } else { -6 + 172 * scenic_seed(i * 3.0) };
        let y = if i < 9 { 55 + far * sin(a) } else { if i % 2 == 0 { 11 - 12 * scenic_seed(i + 4.0) } else { 102 + 6 * scenic_seed(i + 6.0) } };
        if i % 3 == 0 { pine3(x, y, 0, 0.8); } else { leafy3(x, y, 0, 0.7, i % 3); }
    }
    for b in blocks {
        if !signals { break; }
        let s = b * size;
        let x, y, a = oval(s, HALF, R);
        let red = taken(b, blocks, -1);
        let sx = 80 + x + 7.4 * sin(a) * -1;
        let sy = 55 + y + 7.4 * cos(a);
        rod3(sx, sy, 0, sx, sy, 9, 0.9, "#39405e");
        shape3(BLOCK, sx, sy, 11.4, 3.6, 3, 6.4, "#22264a");
        shape3(BALL, sx, sy + 0.9, 12.9, 2.6, 2.6, 2.6, if red { "#ff4b5c" } else { "#4a2030" }, if red { NEON } else { 0.0 });
        shape3(BALL, sx, sy + 0.9, 9.9, 2.6, 2.6, 2.6, if red { "#1d4030" } else { "#4dff9a" }, if red { 0.0 } else { NEON });
        shape3(BLOCK, 80 + x, 55 + y, 1.2, 0.9, 10, 0.5, "#ffffff", 0, a);
    }
    for i in w.many {
        let a = w.all[i];
        let off = clamp((t - a.wreck) / 0.5, 0, 1);
        let bad = t - a.wreck < 2.5;
        for k in 3 { wagon(a.at - 4.5 - k * 9.0, PAINT[i], k == 0, if bad { off } else { 0.0 }, t); }
        if a.speed > 4 { for k in 3 { let u = (t * 1.1 + k / 3.0) % 1; let x, y, _ = oval(a.at - 2 - 7 * u, HALF, R); shape3(ROCK, 80 + x, 55 + y, 10 + 8 * u, 2 + 3 * u, 2 + 3 * u, 2 + 3 * u, "#ffffff", 0, k); } }
        if bad { let x, y, _ = oval(a.at, HALF, R); burst3(80 + x, 55 + y, 6, clamp((t - a.wreck) / 0.8, 0, 1), 16, "#ffb93f", 14); }
    }
    finish3();
    counter("ARRIVALS", w.home, 4, 3, 44, "#7df7a8");
    counter("BLOCKS", blocks, 52, 3, 32);
    if !signals { counter("CRASHES", w.crashes, 88, 3, 38, if w.crashes > 0 { "#ff8d98" } else { "#7df7a8" }); }
    if w.held { plate("RED TRAIN HELD", 104, 91, 52, "#ff8d98"); }
}
