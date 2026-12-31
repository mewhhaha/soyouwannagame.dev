namespace swing_meter_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Three presses on one moving mark. The first starts it, the second fixes how hard, and the third
// has to land on the line. Being early or late becomes a hook or a slice.

let LOOP = 27.0;
let FULL = 128.0;        // how far a perfect full swing goes
let TEE_X = 18.0;
let TEE_Y = 78.0;

struct World {
    phase: i64 = 0, mark: f64 = 0, power: f64 = 0, miss: f64 = 0, began: f64 = 0, hit: f64 = -9, x: f64 = 18, y: f64 = 78, z: f64 = 0,
    way: f64 = 0, far: f64 = 0, curve: f64 = 0, left: f64 = 0, shots: i64 = 0, best: f64 = 999, landed: bool = false, sand: bool = false, sum: f64 = 0,
}
var w = World {};
let HOLES = [[128.0, 34.0], [104.0, 26.0], [134.0, 47.0]];
fn hole(k: i64) -> f64 { return HOLES[w.shots % 3][k]; }

fn again() { let s = w.shots + 1; let b = w.best; let u = w.sum; w = World { began: sim_time(), shots: s, best: b, sum: u, .. }; }

fn step(ctrl: Pad, speed: f64, zone: f64) {
    let press = ctrl.action_pressed || ctrl.jump_pressed;
    let now = sim_time();
    if w.phase == 0 && press && now - w.began > 0.3 { w.phase = 1; w.mark = 0; }
    else if w.phase == 1 {
        w.mark += speed / 100 * STEP;
        if press || w.mark >= 1 { w.power = min(w.mark, 1.0); w.phase = 2; }
    } else if w.phase == 2 {
        w.mark -= speed / 100 * STEP;
        if press || w.mark < -0.16 {
            // Inside the zone is perfect. Outside, the error grows with the distance.
            let off = w.mark;
            let half = zone / 200;
            w.miss = if abs(off) <= half { 0.0 } else { off - half * (if off > 0 { 1.0 } else { -1.0 }) };
            w.phase = 3; w.hit = now;
            w.way = atan2(hole(1) - TEE_Y, hole(0) - TEE_X);
            w.far = w.power * FULL * (1 - min(0.4, abs(w.miss) * 1.6));
            w.curve = clamp(-w.miss * 5, -0.75, 0.75);
        }
    } else if w.phase == 3 {
        // Early turns the flight to the left, late to the right, more and more along the way.
        let u = min((now - w.hit - 0.12) / 1.9, 1.0);
        if u < 0 { return; }
        let fly = min(u / 0.72, 1.0);
        let d = w.far * (0.9 * fly + 0.1 * (1 - (1 - u) * (1 - u)));
        let a = w.way + w.curve * d / FULL * 1.2;
        w.x = TEE_X + d * cos(a); w.y = TEE_Y + d * sin(a);
        w.z = 4 * 30 * w.power * fly * (1 - fly) + (if u > 0.72 { 2 * abs(sin((u - 0.72) * 22)) * (1 - u) * 3 } else { 0.0 });
        if u >= 1 && !w.landed { w.landed = true; w.left = hypot(w.x - hole(0), w.y - hole(1)); w.best = min(w.best, w.left); w.sum += w.left; }
        if now - w.hit > 3.9 { again(); }
    }
}

// The replay plays three swings: too early, too late, and one on the line.
fn pilot(t: f64) -> Input {
    let u = t - w.began;
    let need = hypot(hole(0) - TEE_X, hole(1) - TEE_Y) / FULL;
    if w.phase == 0 { return Input { action: u > 0.9 }; }
    if w.phase == 1 { return Input { action: w.mark >= need }; }
    if w.phase == 2 { return Input { action: w.mark <= [0.085, -0.1, 0.012][w.shots % 3] }; }
    return Input {};
}

export "swing-meter" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 80);
    let zone = number_control("zone", 6);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), speed, zone); }
    let t = sim_time();
    let since = t - w.hit;
    scene3(t, 0, 0.72, 1.0, "#79ccf5", "#e6f7e6", 80, 50, 6, 330);
    shape3(DRUM, 80, 60, -9, 620, 520, 6, "#3fb0dc", WAVES);
    // An island course: rough, fairway, green, sand and a pond.
    for k in 9 { let a = k * 0.7; shape3(DRUM, 80 + 58 * cos(a), 54 + 30 * sin(a), -3, 66, 50, 5, "#f2dca4", GRAIN); }
    for k in 9 { let a = k * 0.7; shape3(DRUM, 80 + 56 * cos(a), 54 + 28 * sin(a), -2.4, 60, 45, 5.4, "#57ab4c", GRAIN); }
    shape3(DRUM, 80, 54, -2.4, 110, 60, 5.4, "#57ab4c", GRAIN);
    for k in 12 { let u = k / 11.0; shape3(DRUM, 26 + 98 * u, 74 - 30 * u - 9 * sin(u * 3), -2.2, 27, 21, 5.4, if k % 2 == 0 { "#86d05c" } else { "#7ec855" }, GRAIN); }
    shape3(DRUM, 126, 40, -2, 50, 40, 5.4, "#9be070", GRAIN); shape3(DRUM, 106, 27, -2, 32, 24, 5.4, "#9be070", GRAIN);
    for k in 3 { shape3(DRUM, 88 + k * 6.0, 63 + (k % 2) * 4, -2, 16, 11, 5.2, "#54bfe4", WAVES); }
    for k in 5 { let x = [118.0, 90.0, 146.0, 72.0, 126.0][k]; let y = [57.0, 24.0, 28.0, 36.0, 17.0][k]; shape3(DRUM, x, y, -1.9, 15, 9, 5.2, "#f6e3b0", GRAIN); shape3(DRUM, x + 5, y + 2, -1.9, 9, 7, 5.2, "#f6e3b0", GRAIN); }
    for i in 24 { let a = i * 0.262; let x = 80 + 79 * cos(a); let y = 50 + 41 * sin(a); if sin(a) > 0.35 { continue; } if i % 3 == 0 { pine3(x, y, 0.4, 1.05); } else { leafy3(x, y, 0.4, 0.95, i % 3); } }
    clouds3(t, -30, 42, 5, 220);
    // Rings on the green show how close is close.
    let hx = hole(0);
    let hy = hole(1);
    for k in 3 { ring3(hx, hy, 0.9, 4 + k * 5.0, 0.5, "#ffffff"); }
    shape3(DRUM, hx, hy, 0.75, 3, 3, 0.5, "#22264a");
    rod3(hx, hy, 0.8, hx, hy, 17, 0.6, "#ffffff"); for k in 5 { shape3(CUBE, hx + 1 + k * 1.5, hy + 0.7 * sin(t * 5 - k), 14.8, 1.6, 0.4, 5 - k * 0.7, "#ff4b5c"); }
    // The golfer: the arms follow the mark.
    let wind = if w.phase == 1 || w.phase == 2 { if w.phase == 1 { w.mark } else { w.power } } else if w.phase == 3 { -1.0 } else { 0.0 };
    let swing = if w.phase == 3 { mix_value(w.power, -1.1, smoothly(0, 0.18, since)) } else { wind };
    var p = Pose {};
    p.left = 1; p.right = 1; p.lx = 3.4; p.rx = 3.4; p.ly = -swing * 3.6 - 0.6; p.ry = -swing * 3.6 + 0.6; p.lz = 4.4 + 4.2 * abs(swing); p.rz = p.lz; p.nod = if w.phase == 3 && since > 0.3 { -0.2 } else { 0.5 };
    let aim = atan2(hy - TEE_Y, hx - TEE_X);
    push3(TEE_X - 4.5 * -sin(aim), TEE_Y - 5.4 * cos(aim), 0.6, aim + PI / 2, 0, 0, 1.5);
    traveller3(p, "#ff4b5c", "#ffffff", "#5a3428");
    let ca = swing * 2.3;
    rod3(3.6, -swing * 3.6, p.lz, 3.6 + 1.4 * cos(ca), -swing * 3.6 - 7 * sin(ca), p.lz - 4.2 * cos(ca), 0.5, "#dfe6f2", METAL);
    shape3(BLOCK, 3.6 + 1.4 * cos(ca), -swing * 3.6 - 7 * sin(ca), p.lz - 4.2 * cos(ca), 1.8, 1.4, 1.2, "#39405e", METAL);
    pop3();
    if w.phase == 3 {
        let u = min((since - 0.12) / 1.9, 1.0);
        for k in 22 {
            let v = k / 21.0; if v * 0.72 > u { break; }
            let d = w.far * 0.9 * v; let a = w.way + w.curve * d / FULL * 1.2;
            shape3(BALL, TEE_X + d * cos(a), TEE_Y + d * sin(a), 2 + 120 * w.power * v * (1 - v), 1.5, 1.5, 1.5, if abs(w.miss) < 0.001 { "#7df7a8" } else { "#ffb93f" }, NEON);
        }
    }
    shape3(BALL, w.x, w.y, w.z + 1.8, 2.8, 2.8, 2.8, "#ffffff", 0);
    if w.landed { ring3(w.x, w.y, 1.2, 3 + 2 * sin(t * 5), 0.7, "#ffe27a"); }
    finish3();
    counter("SWING", w.shots + 1, 4, 3, 34);
    if w.landed { counter("FROM HOLE", w.left, 42, 3, 50, if w.left < 8 { "#7df7a8" } else { "#ffb980" }, 1); }
    if w.best < 900 { counter("BEST", w.best, 122, 3, 34, "#7df7a8", 1); }
    if w.phase == 3 { plate(if abs(w.miss) < 0.001 { "PERFECT" } else if w.miss > 0 { "EARLY" } else { "LATE" }, 60, 77, 40, if abs(w.miss) < 0.001 { "#7df7a8" } else { "#ffb93f" }); }
    // The meter itself.
    let L = 122.0;
    let zero = 26.0;
    round_rect(6, 86, 148, 11.6, 3, PANEL_INK);
    round_rect(zero - 16, 88.6, L + 16, 6.4, 1.6, "#3a4270");
    round_rect(zero, 88.6, L * (if w.phase == 1 { w.mark } else { w.power }), 6.4, 1.6, "#ff9a4d");
    for k in 5 { rect(zero + L * k / 4 - 0.25, 88.6, 0.5, 6.4, "rgba(255,255,255,0.45)"); }
    round_rect(zero - L * zone / 200, 87.6, L * zone / 100, 8.4, 0.8, "#ff4b7a");
    rect(zero - 0.4, 87.6, 0.8, 8.4, "#ffffff");
    let need = hypot(hx - TEE_X, hy - TEE_Y) / FULL;
    rect(zero + L * need - 0.4, 86.4, 0.8, 10.8, "#7df7a8");
    round_rect(zero + L * w.mark - 1, 85.4, 2, 12.8, 0.8, "#ffffff");
}
