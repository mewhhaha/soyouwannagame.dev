namespace delta_time_lesson;
import stage;
import std;
import math;

let JUMP = 400.0;       // take-off speed, pixels per second
let GRAVITY = 1540.0;   // pixels per second squared
let HOP = 46.0;         // sideways drift so each arc reads as a curve
let FLOOR = 84.0;
let LOOP = 3.0;
let RATES = [30.0, 60.0, 144.0];
let FIXED_RATE = 240.0;
// Every frame rate above lands on this shared clock, so each frame happens at an exact tick.
let TICKS_PER_SECOND = 720;

struct Body { x: f64 = -12, h: f64 = 0, vx: f64 = 0, vy: f64 = 0, apex: f64 = 0, jumps: i64 = 0 }
// `body` is this runner's own physics; `shown` is what it drew on its latest frame.
struct Runner { body: Body = Body {}, shown: Body = Body {}, trail: f64[2][80] = [[0.0; 2]; 80], dots: i64 = 0 }
struct World { tick: i64 = -1, fixed: bool = false, shared: Body = Body {}, runners: Runner[3] = [Runner {}; 3] }
var w = World {};

// One frame of the jump, written the usual way (semi-implicit Euler): speed first, then
// position. The first step already loses `gravity × dt` of speed, so a bigger dt peaks lower.
fn euler_step(b: Body&, dt: f64) {
    b.vy -= GRAVITY * dt;
    b.x += b.vx * dt;
    b.h += b.vy * dt;
    if b.h <= 0 { b.h = 0; b.vy = 0; b.vx = 0; }
    b.apex = max(b.apex, b.h);
}

// Press jump at 1/3 s and again 1.5 s later; the hops alternate right and left.
fn step_body(b: Body&, t: f64, dt: f64) {
    let due = if t < 1.0 / 3.0 { 0 } else if t < 1.0 / 3.0 + 1.5 { 1 } else { 2 };
    if due > b.jumps {
        b.vy = JUMP;
        b.vx = if b.jumps % 2 == 0 { HOP } else { -HOP };
        b.jumps = due;
    }
    euler_step(b, dt);
}

fn run_tick(fixed: bool) {
    let i = w.tick;
    let t = i as f64 / TICKS_PER_SECOND;
    // Fixed timestep: one simulation always advances by 1/240 s, and each runner just
    // looks at it on its own frames, however often that is.
    if fixed && i % (TICKS_PER_SECOND / FIXED_RATE as i64) == 0 {
        step_body(w.shared, t, 1.0 / FIXED_RATE);
    }
    for &r, k in w.runners {
        if i % (TICKS_PER_SECOND / RATES[k] as i64) != 0 { continue; }
        if !fixed { step_body(r.body, t, 1.0 / RATES[k]); }
        let b = if fixed { w.shared } else { r.body };
        if b.jumps != r.shown.jumps { r.dots = 0; }
        r.shown = b;
        if b.h > 0 && r.dots < 80 { r.trail[r.dots] = [b.x, b.h]; r.dots += 1; }
    }
    w.tick += 1;
}

export "delta-time" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let fixed = toggle("fixed");
    let target = floor((time % LOOP) * TICKS_PER_SECOND) as i64;
    if w.tick < 0 || target < w.tick || fixed != w.fixed { w = World { tick: 0, fixed: fixed, .. }; }
    while w.tick <= target { run_tick(fixed); }

    draw_image("bg/furnace.webp");
    rect(0, 0, W, H, "rgba(7,8,22,0.55)");
    ledge(0, FLOOR, 160, 16, "rust");
    let true_apex = JUMP * JUMP / (2 * GRAVITY);  // the exact peak of the arc
    line(0, FLOOR - true_apex, 160, FLOOR - true_apex, MAG, 3, 2);
    let pals = ["rose", "base", "sky"];
    let inks = [PINK, SUN, SKY];
    for r, k in w.runners {
        let lane = 30 + 50 * k;
        round_rect(lane - 17, 87, 34, 10, 2, "#0b0f21");
        label_number(RATES[k], 0, lane - 1, 89.5, inks[k], 5, 2);
        label("FPS", lane + 1, 89.5, WHITE, 5);
        // One dot per frame this runner drew: the gaps between dots are its frame steps.
        for d in r.dots { rect(lane + r.trail[d][0] - 0.5, FLOOR - r.trail[d][1] - 0.5, 1, 1, inks[k]); }
        // Once the runner is past its peak, mark it, and show in red the height it never reached.
        let b = if fixed { w.shared } else { r.body };
        if b.apex > b.h {
            rect(lane - 9, FLOOR - b.apex - 0.5, 18, 1, inks[k]);
            if true_apex - b.apex > 1 { rect(lane + 9, FLOOR - true_apex, 1.5, true_apex - b.apex, RED); }
        }
        let s = r.shown;
        let pose = if s.h > 0 { air_pose(s.vy) } else { STAND };
        let left = if s.h > 0 { s.vx < 0 } else { s.x > 0 };
        actor(lane + s.x, FLOOR - s.h, pose, 2, pals[k], "pilot", left);
    }
}
