namespace slipstream_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// At high speed nearly all the power goes into pushing air away. The car in front has already done
// it for you, so behind it the same engine makes you faster. Then you step out and go past.

let LOOP = 30.0;
let POWER = 26.0;
let AIR = 0.0065;

struct Car { at: f64 = 0, lane: f64 = 0, to: f64 = 0, v: f64 = 60, help: f64 = 0 }
struct World { all: Car[4] = [Car {}; 4], cam: f64 = 0, lap: i64 = 0, passes: i64 = 0, top: f64 = 0, place: i64 = 4, plan: i64 = 0 }
var w = World {};

fn start() { w = World {}; for i in 4 { w.all[i] = Car { at: [0.0, 34.0, 66.0, 94.0][i], lane: [0.0, 0.0, 1.0, 0.0][i], to: [0.0, 0.0, 1.0, 0.0][i], v: 62, .. }; } }

// How much of the air is already moving at this spot? A wedge behind every car.
fn wake(i: i64, long: f64) -> f64 {
    var most = 0.0;
    for b, k in w.all { if k == i { continue; } let d = b.at - w.all[i].at - 10; if d < -4 || d > long { continue; } let side = abs(b.lane - w.all[i].lane) * 12; most = max(most, (1 - max(d, 0.0) / long) * clamp(1.5 - side / (4 + max(d, 0.0) * 0.12), 0, 1)); }
    return min(most, 1.0);
}

fn step(ctrl: Pad, was: Input, cut: f64, long: f64) {
    if ctrl.y != 0 && was.y != ctrl.y { w.all[0].to = clamp(w.all[0].to + ctrl.y, -1, 1); }
    for i in 4 {
        var a .= w.all[i];
        a.lane += clamp(a.to - a.lane, -2.4 * STEP, 2.4 * STEP);
        a.help = wake(i, long);
        // Drag grows with the square of the speed. The wake takes some of it away.
        let drag = AIR * a.v * a.v * (1 - a.help * cut / 100);
        let power = if i == 0 { POWER } else { POWER * [1.0, 0.965, 0.975, 0.98][i] };
        a.v += (power - drag) * STEP * 0.55;
        // No car drives through another.
        for b, k in w.all { if k != i && abs(b.lane - a.lane) < 0.7 { let d = b.at - a.at; if d > 0 && d < 15 { a.v = min(a.v, b.v - (15 - d) * 0.6); } } }
        a.at += a.v * STEP;
    }
    w.top = max(w.top, w.all[0].v);
    var place = 1;
    for k in 3 { if w.all[k + 1].at > w.all[0].at { place += 1; } }
    if place < w.place { w.passes += w.place - place; }
    w.place = place;
    let want = w.all[0].at + 26;
    w.cam += (want - w.cam) * 4 * STEP;
}

// Sit in the wake until close, then pull out next to the car and take the next one.
fn pilot(t: f64) -> Input {
    let a = w.all[0];
    var goal = -1; var close = 999.0;
    for k in 3 { let d = w.all[k + 1].at - a.at; if d > -13 && d < close { close = d; goal = k + 1; } }
    var lane = a.to;
    if goal > 0 { let b = w.all[goal]; if close > 21 { lane = b.to; } else { lane = if b.to > 0 { b.to - 1 } else { b.to + 1 }; } }
    if lane > a.to && (t % 0.3) < 0.15 { return Input { y: 1 }; }
    if lane < a.to && (t % 0.3) < 0.15 { return Input { y: -1 }; }
    return Input {};
}

let PAINT = ["#ff3b4e", "#3f8bff", "#ffc02e", "#43c77a"];
fn racer(x: f64, y: f64, c: const u8[:], yaw: f64, spin: f64, n: i64) {
    push3(x, y, 0.2, yaw, 0, 0, 1.12);
    shape3(ROUND, 0, 0, 2, 17, 7.4, 2.8, c, METAL); shape3(BLOCK, 7, 0, 1.4, 5, 8.2, 1.2, c, METAL); shape3(BLOCK, -7.6, 0, 6, 2, 8.6, 0.8, "#22264a"); for k in 2 { rod3(-7.6, k * 6 - 3.0, 3, -7.6, k * 6 - 3.0, 6, 0.7, "#22264a"); }
    shape3(BALL, -0.6, 0, 3.6, 8, 5, 4, "#22264a", METAL); shape3(CUBE, 4, 0, 3.4, 5, 2, 0.4, "#ffffff"); shape3(CUBE, -5.4, 0, 3.5, 3.4, 2, 0.4, "#ffffff");
    for k in 4 { push3((k % 2) * 10.4 - 5.2, (k / 2) * 7 - 3.5, 1.7, 0, 0, spin); shape3(DRUM, 0, 0, 0, 3.6, 3.6, 1.8, "#22264a", 0, 0, PI / 2); shape3(CUBE, 0, 0, 0, 2.6, 2, 0.9, "#c9d2e6"); pop3(); }
    for k in 2 { shape3(BALL, -8.4, k * 5 - 2.5, 2.6, 0.8, 1.6, 1, "#ff4b5c", NEON); shape3(BALL, 9.2, k * 5 - 2.5, 2, 0.9, 1.6, 1, "#fff6c4", NEON); }
    pop3();
}

export "slipstream" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cut = number_control("cut", 45);
    let long = number_control("long", 55);
    let shown = toggle("air");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); w.cam = 26; }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, cut, long); }
    let t = sim_time();
    let c = w.cam - 80;
    scene3(t, 0, 0.72, 1.0, "#7fd0f5", "#ffeccc", 80, 52, 4, 340);
    shape3(BLOCK, 80, 50, -5, 900, 700, 8.2, "#7fc85a", GRAIN);
    // The straight: asphalt, kerbs, stands and a forest that rushes past.
    let first = floor(c / 12);
    for i in 19 { let k = first + i - 2; let x = k * 12 - c + 6; let odd = k as i64 % 2 == 0; shape3(CUBE, x, 57, -0.6, 12, 48, 1.2, if odd { "#6a7288" } else { "#666e84" }, GRAIN); for s in 2 { shape3(BLOCK, x, 32 + s * 50.0, 0.2, 11.8, 2.6, 1.2, if odd { "#ff4b5c" } else { "#ffffff" }); } if odd { for s in 2 { shape3(CUBE, x, 51 + s * 12.0, 0.06, 6, 0.8, 0.2, "#e8ecf8"); } } }
    let b0 = floor(c / 46);
    for i in 7 { let k = b0 + i - 1; let x = k * 46 - c; let n = k as i64; shape3(BLOCK, x, 26, 3, 44, 2, 6, ["#3f8bff", "#ffc93c", "#ff4b5c", "#ffffff"][n % 4]); if n % 3 != 0 { shape3(BLOCK, x, 8, 5, 40, 18, 10, "#c9ccd8", GRAIN); for r in 3 { for j in 8 { let u = scenic_seed(k * 31 + r * 8.0 + j); shape3(BALL, x - 17 + j * 5, 14 - r * 6, 10 + r * 4 + 0.6 * abs(sin(t * 5 + j + r)), 4, 4, 5.4, ["#ff5d6c", "#5f9fff", "#ffd24a", "#ffffff", "#6fd08a"][(u * 5) as i64 % 5]); } } } else { for j in 4 { leafy3(x - 15 + j * 10.0, 10 - (j % 2) * 7, 0, 1.2, j % 3); } } }
    for i in 9 { let k = floor(c / 26) + i - 1; let x = k * 26 - c; let u = scenic_seed(k * 7 + 3); if u < 0.5 { pine3(x, 92 + 6 * u, 0, 1.0); } else { leafy3(x, 94, 0, 0.9, (k as i64) % 3); } }
    for a, i in w.all {
        let x = a.at - c; let y = 57 + a.lane * 12;
        if x < -40 || x > 260 { continue; }
        if shown {
            // Wind: short strokes that open round the nose, and a calm wedge behind.
            for k in 26 {
                let u = (k * 0.618 + t * 0.9) % 1;
                let back = u * long; let s = (k % 2) * 2 - 1.0;
                let wide = 4.4 + back * 0.09 + (k % 3) * 0.8;
                shape3(ROUND, x - 6 - back, y + s * wide, 2.4 + (k % 4), 5.4, 0.6, 0.6, if u < 0.55 { "#dff6ff" } else { "#b8e6fa" }, NEON);
            }
            for k in 9 { let u = (k + 0.5) / 9; shape3(CUBE, x - 9 - u * long, y, 0.12, long / 9 * 0.94, 5 + u * long * 0.17, 0.2, if i > 0 && w.all[0].help > 0.15 && abs(a.lane - w.all[0].lane) < 0.7 && a.at > w.all[0].at { "#7fe0b0" } else { "#86a8c0" }); }
        }
    }
    for a, i in w.all { let x = a.at - c; if x > -40 && x < 260 { racer(x, 57 + a.lane * 12, PAINT[i], (a.to - a.lane) * 0.22, a.at / 1.8, i); } }
    let me = w.all[0];
    shape3(CONE, me.at - c, 57 + me.lane * 12, 17 + sin(t * 5), 3.6, 3.6, 4.4, "#ff3b4e", NEON, 0, 0, PI);
    if me.help > 0.15 { for k in 5 { let u = (t * 3 + k * 0.2) % 1; shape3(CONE, me.at - c - 12 - 10 * u, 57 + me.lane * 12 + (k - 2) * 1.4, 2, 1.8, 1.8, 6 * (1 - u), "#8fffc0", NEON, 0, 0, -PI / 2); } }
    finish3();
    counter("SPEED", me.v * 3.6, 4, 3, 36, if me.help > 0.15 { "#7df7a8" } else { "#ffe27a" });
    gauge("LESS AIR", me.help * cut / 100, 44, 3, 48, "#7df7a8");
    counter("PLACE", w.place, 96, 3, 28);
    counter("PASSED", w.passes, 126, 3, 31, "#8fe8ff");
}
