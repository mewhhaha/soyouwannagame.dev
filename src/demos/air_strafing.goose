namespace air_strafing_lesson;
import stage;
import kit;
import std;
import math;

// The air-acceleration rule of the Quake movement code. It never limits how fast you
// are going. It only limits how fast you are going ALONG the direction you push, and
// that limit is tiny (30). Push at a right angle to your velocity and you may always
// add a little more, and every turn of the view moves the push round the corner again.
// Speeds are in Quake-style units per second; one stage unit is 10 of them.

let LOOP = 12.0;
let RUN = 320.0;        // top speed on the ground
let WISH_CAP = 30.0;    // the air rule treats your push as if it were no faster than this
let SCALE = 0.1;        // stage units per speed unit
let CX = 80.0;          // the player sits here on screen
let CY = 34.0;

struct Dot { x: f64 = 0, y: f64 = 0 }
struct World {
    x: f64 = 0, y: f64 = 0, vx: f64 = RUN, vy: f64 = 0,
    view: f64 = 0,           // where the player is looking, in radians
    t: f64 = 0,
    wish: bool = false,      // pushing this step
    trail: Dot[40] = [Dot {}; 40], head: i64 = 0,
    graph: f64[148] = [0.0; 148], upto: i64 = 0,
}
var w = World {};

fn speed_of() -> f64 { return hypot(w.vx, w.vy); }

// How fast the view may turn. Fast enough to keep the push square to the velocity,
// which swings round more slowly the faster you go.
fn turn_rate(accel: f64) -> f64 {
    return clamp(1.4 * accel * WISH_CAP / max(speed_of(), 150.0), 0.5, 3.5);
}

// Nobody playing: hold the push and keep the view about 85 degrees off the velocity.
// That is the angle where the rule lets the most speed through.
fn pilot(accel: f64) -> Input {
    let v = speed_of();
    let ideal = acos(clamp((WISH_CAP - accel * WISH_CAP * STEP) / v, 0.0, 1.0));
    let want = atan2(w.vy, w.vx) + ideal;
    let off = atan2(sin(want - w.view), cos(want - w.view));
    return Input { x: clamp(off / (turn_rate(accel) * STEP), -1.0, 1.0), y: -1 };
}

fn step(ctrl: Pad, accel: f64, cap: bool) {
    w.view += ctrl.x * turn_rate(accel) * STEP;
    w.wish = ctrl.y < 0;
    if w.wish {
        let dx = cos(w.view);
        let dy = sin(w.view);
        // The whole trick: only the speed along the push is measured against the limit.
        let along = w.vx * dx + w.vy * dy;
        let room = WISH_CAP - along;
        if room > 0 {
            let gain = min(accel * WISH_CAP * STEP, room);
            w.vx += dx * gain;
            w.vy += dy * gain;
        }
    }
    // The comparison: a plain top speed on everything.
    let v = speed_of();
    if cap && v > RUN {
        w.vx = w.vx * RUN / v;
        w.vy = w.vy * RUN / v;
    }
    w.x += w.vx * STEP;
    w.y += w.vy * STEP;
    w.t += STEP;
    let col = min(147, floor(w.t / LOOP * 148) as i64);
    w.graph[col] = speed_of();
    w.upto = col;
    if floor(w.t * 20) as i64 != floor((w.t - STEP) * 20) as i64 {
        w.trail[w.head] = Dot { w.x, w.y };
        w.head = (w.head + 1) % 40;
    }
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    let len = hypot(dx, dy);
    if len < 1 { return; }
    let ux = dx / len;
    let uy = dy / len;
    let tx = x + dx;
    let ty = y + dy;
    line(x, y, tx, ty, color);
    line(tx, ty, tx - ux * 3 + uy * 1.8, ty - uy * 3 - ux * 1.8, color);
    line(tx, ty, tx - ux * 3 - uy * 1.8, ty - uy * 3 + ux * 1.8, color);
}

fn gy(speed: f64) -> f64 { return 96 - (clamp(speed, 250.0, 700.0) - 250) / 450 * 21; }

export "air-strafing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let accel = number_control("accel", 10);
    let cap = toggle("cap");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot(accel)), accel, cap);
    }

    // The floor: lines that slide past, so you can see the speed.
    rect(0, 0, 160, 69, "#0d1018");
    let first = floor((w.x - 800) / 200);
    for i in 10 {
        let sx = CX + ((first + i as f64) * 200 - w.x) * SCALE;
        line(sx, 0, sx, 69, "#202a44");
    }
    let row = floor((w.y - 400) / 200);
    for i in 6 {
        let sy = CY + ((row + i as f64) * 200 - w.y) * SCALE;
        if sy > 0 && sy < 69 { line(0, sy, 160, sy, "#202a44"); }
    }

    // Where you have been.
    for k in 40 {
        let d = w.trail[(w.head + k) % 40];
        if w.t > 0.05 * (40 - k) {
            let a = 0.1 + 0.5 * k / 40.0;
            opacity(a);
            let sx = CX + (d.x - w.x) * SCALE;
            let sy = CY + (d.y - w.y) * SCALE;
            if sy > 1 && sy < 68 { ell(sx, sy, 0.9, 0.9, WHITE); }
        }
    }
    opacity(1);

    // The ring is the ground speed. A velocity arrow that pokes out of it is going faster than you can run.
    ring(CX, CY, RUN * SCALE * 0.6, "#3a4260", 2, 2);
    let v = speed_of();
    arrow(CX, CY, w.vx * SCALE * 0.6, w.vy * SCALE * 0.6, MINT);
    if w.wish { arrow(CX, CY, cos(w.view) * 14, sin(w.view) * 14, GOLD); }
    ell(CX, CY, 3.2, 3.2, SKY);
    ell(CX + cos(w.view) * 1.6, CY + sin(w.view) * 1.6, 1.2, 1.2, WHITE);

    // The speed over time, against the ground speed.
    rect(0, 70, 160, 30, BG2);
    line(6, gy(RUN), 154, gy(RUN), "#555c80", 2, 2);
    label("run speed", 154, gy(RUN) - 5.5, "#8d93b8", 3.6, 2);
    var prev = gy(w.graph[0]);
    for i in 148 {
        if i > 0 && i <= w.upto {
            let cur = gy(w.graph[i]);
            line(6 + i - 1, prev, 6 + i, cur, MINT);
            prev = cur;
        }
    }
    label("speed", 6, 71.5, MINT, 4);
    label_number(floor(v), 0, 154, 3, WHITE, 6, 2);
    label("velocity", 4, 56, MINT, 4);
    label("push", 4, 61.5, GOLD, 4);
    signal_jump(clock.prev.jump);
}
