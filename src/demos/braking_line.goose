namespace braking_line_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The painted line knows the bend ahead. It is worked out backwards: from how fast each corner can
// be taken, back along the road, adding what the brakes can lose on every metre.

let LOOP = 32.0;
let N = 120;

struct World { x: f64[120] = [0; 120], y: f64[120] = [0; 120], bend: f64[120] = [0; 120], limit: f64[120] = [0; 120], whole: f64 = 0, s: f64 = 20, v: f64 = 20, off: f64 = 0, push: f64 = 0, slip: f64 = 0, laps: i64 = 0, lap_at: f64 = 0, last: f64 = 0, wides: i64 = 0, out: bool = false, gas: f64 = 0, grip: f64 = 0, brake: f64 = 0 }
var w = World {};

// The circuit: a closed curve through a handful of points.
let KNOTS = [[30.0, 88.0], [70.0, 90.0], [118.0, 89.0], [143.0, 76.0], [130.0, 60.0], [101.0, 62.0], [92.0, 48.0], [112.0, 36.0], [140.0, 34.0], [130.0, 19.0], [86.0, 21.0], [64.0, 36.0], [68.0, 58.0], [50.0, 68.0], [34.0, 52.0], [38.0, 28.0], [18.0, 24.0], [12.0, 56.0]];

fn lay(grip: f64, brake: f64) {
    let k = KNOTS.len as i64;
    for i in N {
        let u = i * 1.0 * k / N; let a = floor(u) as i64; let f = u - a;
        for d in 2 {
            let p0 = KNOTS[(a + k - 1) % k][d]; let p1 = KNOTS[a % k][d]; let p2 = KNOTS[(a + 1) % k][d]; let p3 = KNOTS[(a + 2) % k][d];
            let v = 0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f * f * f);
            if d == 0 { w.x[i] = v; } else { w.y[i] = v; }
        }
    }
    w.whole = 0;
    for i in N {
        let a = (i + N - 2) % N; let b = (i + 2) % N;
        let h0 = atan2(w.y[i] - w.y[a], w.x[i] - w.x[a]); let h1 = atan2(w.y[b] - w.y[i], w.x[b] - w.x[i]);
        let l = hypot(w.x[b] - w.x[i], w.y[b] - w.y[i]) + 0.01;
        w.bend[i] = angle_delta(h0, h1) / l;
        // Cornering: speed squared times bend may not be more than the grip.
        w.limit[i] = min(60.0, sqrt(grip / max(abs(w.bend[i]), 0.004)));
        w.whole += hypot(w.x[(i + 1) % N] - w.x[i], w.y[(i + 1) % N] - w.y[i]);
    }
    // Two rounds backwards, because the start needs to know about the end.
    for n in N * 2 {
        let i = (2 * N - 1 - n) % N; let j = (i + 1) % N;
        let d = hypot(w.x[j] - w.x[i], w.y[j] - w.y[i]);
        w.limit[i] = min(w.limit[i], sqrt(w.limit[j] * w.limit[j] + 2 * brake * d));
    }
    w.grip = grip; w.brake = brake;
}
// Position along the track counted in points, so a point's length doesn't matter here.
fn spot(s: f64) -> i64, i64, f64 { let u = ((s % N) + N) % N; let i = floor(u) as i64 % N; return i, (i + 1) % N, u - floor(u); }

fn step(ctrl: Pad) {
    let i, j, f = spot(w.s);
    let d = hypot(w.x[j] - w.x[i], w.y[j] - w.y[i]);
    w.gas = if ctrl.y < 0 { 1.0 } else if ctrl.y > 0 || ctrl.action { -1.0 } else { 0.0 };
    w.v += (if w.gas > 0 { 15.0 } else if w.gas < 0 { -w.brake } else { -3.0 }) * STEP;
    if w.out { w.v -= w.v * 1.1 * STEP; }
    w.v = clamp(w.v, 0, 58);
    // Too fast for the grip: what is left over carries the car outwards.
    let bend = w.bend[i] + (w.bend[j] - w.bend[i]) * f;
    let need = w.v * w.v * abs(bend);
    let over = max(0.0, need - w.grip);
    w.push += (-(if bend > 0 { 1.0 } else { -1.0 }) * min(over, 60.0) * 0.8 - w.push * 2.4 - w.off * 5) * STEP;
    w.off = clamp(w.off + w.push * STEP, -9.5, 9.5);
    w.slip += (min(over / 25, 1.0) - w.slip) * 8 * STEP;
    let was = w.out;
    w.out = abs(w.off) > 4.6;
    if w.out && !was { w.wides += 1; }
    let from = w.s;
    w.s += w.v * STEP / d;
    if floor(from / N) != floor(w.s / N) { let now = sim_time(); w.last = now - w.lap_at; w.lap_at = now; w.laps += 1; }
}

// The first lap brakes in the corner, the others brake for the line. Without a line, every lap is a first lap.
fn pilot(line: bool) -> Input {
    let i, j, f = spot(w.s + 1);
    let k, _, _ = spot(w.s + w.v * 0.05 + 1);
    let limit = w.limit[k];
    if w.laps == 0 || !line { let bend = abs(w.bend[i]); return Input { y: if bend > 0.06 && w.v > 17 { 1.0 } else if w.v < 44 { -1.0 } else { 0.0 } }; }
    return Input { y: if w.v > limit * 0.97 { 1.0 } else if w.v < limit * 0.92 { -1.0 } else { 0.0 } };
}

export "braking-line" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grip = number_control("grip", 26);
    let brake = number_control("brakes", 24);
    let line = toggle("line");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; lay(grip, brake); w.s = 2; }
    if grip != w.grip || brake != w.brake { lay(grip, brake); }
    for i in steps { step(tick(pilot(line))); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#8fd6f2", "#fdf2d2", 80, 55, 0, 420);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.2, "#7fc85a", GRAIN);
    for i in 13 { shape3(BLOCK, -20 + i * 17.0, 50, -0.95, 8.5, 260, 0.4, "#86d060", GRAIN); }
    // The road, its kerbs in the bends, and the line.
    for i in N { let j = (i + 1) % N; let a = atan2(w.y[j] - w.y[i], w.x[j] - w.x[i]); let l = hypot(w.x[j] - w.x[i], w.y[j] - w.y[i]); let mx = (w.x[i] + w.x[j]) / 2; let my = (w.y[i] + w.y[j]) / 2; shape3(DRUM, w.x[i], w.y[i], -0.7, 13, 13, 1, "#6a7288", GRAIN); shape3(CUBE, mx, my, -0.68, l + 0.6, 13, 1, "#6a7288", GRAIN, a); if abs(w.bend[i]) > 0.035 { let s = if w.bend[i] > 0 { 1.0 } else { -1.0 }; shape3(BLOCK, mx - s * 6.9 * sin(a) * 1, my + s * 6.9 * cos(a), 0, l * 0.9, 1.6, 0.9, if i % 2 == 0 { "#ff4b5c" } else { "#ffffff" }, 0, a); } }
    let here, _, _ = spot(w.s);
    if line {
        for i in N {
            // Red: too fast for here. Yellow: just about right. Blue: put your foot down.
            let j = (i + 1) % N; let a = atan2(w.y[j] - w.y[i], w.x[j] - w.x[i]);
            let more = w.v - w.limit[i];
            let ahead = (i - here + N) % N;
            let c = if more > 2.5 { "#ff3b4e" } else if more > -2.5 { "#ffd23c" } else { "#4fc8ff" };
            let z = if ahead < 26 { 0.35 + 0.3 * abs(sin(t * 6 - ahead * 0.5)) } else { 0.2 };
            push3(w.x[i], w.y[i], z, a); for s in 2 { shape3(CUBE, -0.6, s * 1.7 - 0.85, 0, 2.6, 0.9, 0.3, c, if ahead < 26 { NEON } else { 0.0 }, (s * -2 + 1.0) * 0.65); } pop3();
        }
    }
    for k in 6 { let q = w.y[0]; shape3(CUBE, w.x[0] + (k % 2) * 1.6, q - 5.4 + k * 2.1, -0.1, 1.6, 2.1, 0.2, "#ffffff"); }
    // Trackside: stands, tyres, trees and a tent.
    for i in 40 { let x = 2 + 156 * scenic_seed(i * 3.0); let y = 8 + 92 * scenic_seed(i * 3.0 + 1); var near = 99.0; for k in N { near = min(near, hypot(w.x[k] - x, w.y[k] - y)); } if near < 13 { continue; } if i % 3 == 0 { pine3(x, y, -0.7, 0.75); } else { leafy3(x, y, -0.7, 0.62, i % 3); } }
    for k in 2 { let x = 70 + k * 27.0; shape3(BLOCK, x, 99.6, 1.6, 24, 5, 5, "#c9ccd8", GRAIN); for j in 7 { shape3(BALL, x - 9 + j * 3, 99, 5.4 + 0.5 * abs(sin(t * 5 + j)), 2.8, 2.8, 3.4, ["#ff5d6c", "#5f9fff", "#ffd24a", "#ffffff"][(j + k) % 4]); } }
    shape3(BLOCK, 60, 10, 3, 17, 7, 7, "#fff0d6"); for k in 6 { shape3(BLOCK, 53 + k * 2.8, 10, 7.4, 2.8, 9, 1.6, if k % 2 == 0 { "#ff5d5d" } else { "#ffffff" }); }
    let i, j, f = spot(w.s);
    let a = atan2(w.y[j] - w.y[i], w.x[j] - w.x[i]);
    let k, l, _ = spot(w.s + 1);
    let yaw = a + angle_delta(a, atan2(w.y[l] - w.y[k], w.x[l] - w.x[k])) * f;
    let x = w.x[i] + (w.x[j] - w.x[i]) * f - w.off * sin(yaw);
    let y = w.y[i] + (w.y[j] - w.y[i]) * f + w.off * cos(yaw);
    car3(x, y, -0.1, yaw + (if w.bend[i] > 0 { 1.0 } else { -1.0 }) * w.slip * 0.5, "#ff7a1f", 0.95, w.gas < 0, 0);
    if w.slip > 0.15 || w.out { for n in 7 { let u = (t * 2 + n / 7.0) % 1; shape3(ROCK, x - 6 * cos(yaw) - 7 * u * cos(yaw) + sin(n * 3.0) * 2, y - 6 * sin(yaw) - 7 * u * sin(yaw), 1 + 3 * u, 2 + 3 * u, 2 + 3 * u, 2 + 3 * u, if w.out { "#c9a26a" } else { "#eef0f6" }, 0, n); } }
    shape3(CONE, x, y, 12 + sin(t * 5), 3, 3, 3.6, "#ff7a1f", NEON, 0, 0, PI);
    finish3();
    counter("SPEED", w.v * 3.6, 4, 3, 34, "#ffe27a");
    counter("FOR HERE", w.limit[i] * 3.6, 42, 3, 44, if w.v > w.limit[i] + 1 { "#ff8d98" } else { "#7df7a8" });
    counter("RAN WIDE", w.wides, 90, 3, 34, if w.wides > 0 { "#ff8d98" } else { "#7df7a8" });
    if w.last > 0 { counter("LAP", w.last, 128, 3, 29, "#8fe8ff", 1); }
}
