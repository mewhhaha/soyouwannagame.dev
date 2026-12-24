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
let SCALE = 0.1;        // stage units per simulation unit
let REACH = 0.085;      // arrow length for one unit of speed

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

fn gy(speed: f64) -> f64 { return 95 - (clamp(speed, 250.0, 700.0) - 250) / 450 * 15; }

// ---- drawing ----

fn arrow(dx: f64, dy: f64, z: f64, c: const u8[:]) {
    let len = hypot(dx, dy);
    if len < 1 { return; }
    let x = w.x * SCALE;
    let y = w.y * SCALE;
    let a = atan2(dy, dx);
    rod3(x + 6 * cos(a), y + 6 * sin(a), z, x + dx * (1 - 5 / len), y + dy * (1 - 5 / len), z, 1.1, c, NEON);
    shape3(CONE, x + dx * (1 - 3 / len), y + dy * (1 - 3 / len), z, 6, 6, 7, c, NEON, a, 0, PI / 2);
}

fn snowman(x: f64, y: f64, i: i64) {
    push3(x, y, 0, scenic_seed(i) * 2 - 1);
    shape3(BALL, 0, 0, 3, 9, 9, 8, "#ffffff");
    shape3(BALL, 0, 0, 9, 6.6, 6.6, 6.2, "#ffffff");
    shape3(BALL, 0, 0, 13.6, 5, 5, 4.8, "#ffffff");
    shape3(CONE, 0, 3.4, 13.6, 1.2, 1.2, 3, "#ff8a2f", 0, 0, -PI / 2);
    for s in 2 { shape3(ROCK, s * 2 - 1.0, 2.3, 14.6, 0.8, 0.6, 0.8, "#2a2440"); }
    shape3(DRUM, 0, 0, 11.4, 6, 6, 1.4, ["#ff4f7c", "#ffb52e", "#7c5cff"][i % 3]);
    pop3();
}

// A frozen lake without an edge. Every square of it is worked out from its place in the world.
fn lake(t: f64) {
    let x = w.x * SCALE;
    let y = w.y * SCALE;
    let lead_x = w.vx * REACH * 0.25;
    let lead_y = w.vy * REACH * 0.25;
    scene3(t, 0, 0.86, 0.94, "#8fd8ff", "#dff6ff", x + lead_x, y + lead_y + 11, 0, 420);
    let c0 = floor((x + lead_x) / 26) as i64;
    let r0 = floor((y + lead_y) / 26) as i64;
    for r in 9 {
        for c in 11 {
            let gx = c0 + c - 5;
            let gy2 = r0 + r - 5;
            let bx = (gx + 0.5) * 26;
            let by = (gy2 + 0.5) * 26;
            let seed = abs(sin(gx * 12.9898 + gy2 * 78.233) * 43758.5) % 1.0;
            shape3(BLOCK, bx, by, -2, 26, 26, 4, if ((gx + gy2) % 2 + 2) % 2 == 0 { "#8fdcff" } else { "#a9e8ff" }, METAL);
            // Skate marks in the ice.
            rod3(bx - 9 + 8 * seed, by - 6, 0, bx + 8 * seed, by + 8 - 12 * seed, 0, 0.18, "#ffffff");
            let k = floor(seed * 1000) as i64;
            let near = hypot(bx - x, by - y) < 15;
            if near || k % 5 > 1 { continue; }
            if k % 5 == 0 {
                shape3(BALL, bx, by, -0.6, 19, 17, 4, "#ffffff");
                if k % 3 == 0 { snowman(bx, by, k); } else { pine3(bx, by, 0, 0.7 + 0.35 * seed); shape3(CONE, bx, by, 13, 5, 5, 4, "#ffffff"); }
            } else if k % 3 == 0 {
                rod3(bx, by, 0, bx, by, 15, 0.6, "#ffffff");
                shape3(WEDGE, bx + 3.6, by, 12.4, 7, 0.8, 5, ["#ff4f7c", "#ffb52e", "#7c5cff", "#2fc48a"][k % 4], 0, 0.1 * sin(t * 5 + k));
            }
        }
    }
    // Where you have been.
    for k in 39 {
        let a = w.trail[(w.head + k) % 40];
        let b = w.trail[(w.head + k + 1) % 40];
        if w.t > 0.05 * (40 - k) {
            rod3(a.x * SCALE, a.y * SCALE, 0.4, b.x * SCALE, b.y * SCALE, 0.4, 0.3 + 1.1 * k / 40.0, if k > 26 { "#ff4fa8" } else { "#ff9ccc" });
        }
    }
    // The ring is the running speed. A velocity arrow that pokes out of it beats any runner.
    for k in 36 {
        let a = k * PI / 18;
        if k % 2 == 0 { rod3(x + RUN * REACH * cos(a), y + RUN * REACH * sin(a), 0.6, x + RUN * REACH * cos(a + 0.17), y + RUN * REACH * sin(a + 0.17), 0.6, 0.5, "#5a4ad8"); }
    }
    arrow(w.vx * REACH, w.vy * REACH, 3.4, "#12d6a0");
    if w.wish { arrow(cos(w.view) * 25, sin(w.view) * 25, 7, "#ffb01f"); }
    // The skater, leaning into the turn, always just off the ice.
    push3(x, y, 4 + 1.2 * sin(t * 3), w.view - PI / 2, 0.16, 0, 1.0);
    bot3(0.5, "#ff5f7c");
    shape3(ROUND, 0, -1.4, 8, 7, 5, 2, "#ffe27a");
    for s in 2 {
        rod3(s * 2.6 - 1.3, -3, 8, s * 5 - 2.5, -9, 8 + 1.6 * sin(t * 15 + s), 0.9, "#ffe27a");
        shape3(BLOCK, s * 3.2 - 1.6, 0.6, -0.8, 0.7, 6.4, 1.8, "#e8f2ff", METAL);
    }
    pop3();
    finish3();
}

export "air-strafing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let accel = number_control("accel", 10);
    let cap = toggle("cap");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot(accel)), accel, cap);
    }
    lake(w.t);

    let v = speed_of();
    round_rect(4, 4, 74, 9.6, 3, "rgba(34,28,96,0.90)");
    ell(9, 8.8, 1.8, 1.8, "#3dffc0");
    label("VELOCITY", 13, 6.6, WHITE, 4.2);
    ell(47, 8.8, 1.8, 1.8, "#ffb01f");
    label("PUSH", 51, 6.6, WHITE, 4.2);
    round_rect(118, 4, 38, 13, 4, if v > RUN + 5 { "rgba(224,40,120,0.95)" } else { "rgba(34,28,96,0.90)" });
    label("SPEED", 122, 8.8, "#ffe0f0", 3.6);
    label_number(floor(v), 0, 152, 6.6, WHITE, 8, 2);

    // The speed over time, against the running speed.
    round_rect(4, 76, 152, 21.5, 4, "rgba(34,28,96,0.92)");
    line_w(6, gy(RUN), 154, gy(RUN), "#a79cff", 0.7, 2, 2);
    label("RUNNING SPEED", 8, gy(RUN) - 7, "#c9c0ff", 3.4);
    var prev = gy(w.graph[0]);
    for i in 148 {
        if i > 0 && i <= w.upto {
            let cur = gy(w.graph[i]);
            line_w(6 + i - 1, prev, 6 + i, cur, "#3dffc0", 1.4);
            prev = cur;
        }
    }
    if w.upto > 0 { ell(6 + w.upto, prev, 1.7, 1.7, WHITE); }
}
