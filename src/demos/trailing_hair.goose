namespace trailing_hair_lesson;
import stage;
import kit;
import std;
import math;

// The hair has no animation frames. It is a chain of circles. The first one is pinned to the
// head, and every other circle drifts toward the one before it but may never be further away
// than SEG. Run, jump and stop, and the tail swings out on its own.

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let LOOP = 14.0;
let SEG = 3.3;           // the most a circle may be from the one before it
let MAXN = 12;

let LEVEL = [Solid { 0, 76, 52, 24 }, Solid { 92, 76, 68, 24 }];

struct World {
    body: Body = Body { x: 12, y: 76, w: 10, h: 20 },
    hx: f64[12] = [12.0; 12],
    hy: f64[12] = [58.0; 12],
    dir: f64 = 1,
    wait: f64 = 0.8,      // seconds the autopilot stands still
}
var w = World {};

// Where the hair is pinned: the back of the head.
fn root_x() -> f64 { return w.body.x - w.body.facing * 3.4; }
fn root_y() -> f64 { return w.body.y - 18.0; }

fn reset_hair() {
    for i in MAXN {
        w.hx[i] = root_x();
        w.hy[i] = root_y();
    }
}

// Nobody playing: run to the far end, hop, wait, and run back, hopping the gap both ways.
fn replay() -> Input {
    let b = w.body;
    if w.wait > 0 { return Input {}; }
    var jump = false;
    if b.ground && b.vx * w.dir > 30 {
        let gap = if w.dir > 0 { 44.0 } else { 100.0 };
        if abs(b.x - gap) < 0.6 { jump = true; }
        if abs(b.x - 122.0) < 0.6 { jump = true; }
    }
    return Input { x: w.dir, jump: jump };
}

fn step(ctrl: Pad) {
    var b .= w.body;
    if !playing() {
        // The autopilot turns around at the ends of the level and waits there.
        if w.wait > 0 {
            w.wait -= STEP;
            if w.wait <= 0 && (b.x > 140 || b.x < 14) { w.dir = -w.dir; }
        } else if w.dir > 0 && b.x > 141 {
            w.wait = 0.9;
        } else if w.dir < 0 && b.x < 12 {
            w.wait = 0.9;
        }
    }
    b.vx = approach(b.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && b.ground { b.vy = -JUMP; }
    b.vy += GRAVITY * STEP;
    move_body(b, LEVEL[..], STEP);
    if b.x > 156 { b.x = 156; }
    if b.x < 4 { b.x = 4; }
    if b.y > 140 { w = World {}; reset_hair(); }

    // The chain. Circle 0 is the pin. Each other circle eases toward a spot one SEG away from the
    // one before it (down and back, so the hair rests hanging), then is pulled in if it is too far.
    let rest_x = -b.facing * 0.45 * SEG;
    let rest_y = 0.9 * SEG;
    w.hx[0] = root_x();
    w.hy[0] = root_y();
    for i in 1..MAXN {
        let px = w.hx[i - 1];
        let py = w.hy[i - 1];
        let nx = w.hx[i] + (px + rest_x - w.hx[i]) * 0.3;
        let ny = w.hy[i] + (py + rest_y - w.hy[i]) * 0.3;
        let dx = nx - px;
        let dy = ny - py;
        let d = max(hypot(dx, dy), 0.0001);
        let k = min(1.0, SEG / d);
        w.hx[i] = px + dx * k;
        w.hy[i] = py + dy * k;
    }
}

// The hair as one fixed picture: what you get when the tail is just part of the sprite.
fn static_x(i: i64) -> f64 { return root_x() - w.body.facing * 0.85 * SEG * i; }
fn static_y(i: i64) -> f64 { return root_y() + 0.5 * SEG * i; }

fn draw_hair(count: i64, follow: bool, bones: bool) {
    // From the tip toward the head, so each circle sits over the one behind it.
    // With the chain on, the hair turns see-through so the links show.
    if bones && follow { opacity(0.45); }
    var i = count - 1;
    while i >= 0 {
        let x = if follow { w.hx[i] } else { static_x(i) };
        let y = if follow { w.hy[i] } else { static_y(i) };
        let t = i / max(count - 1.0, 1.0);
        let r = 5.0 - 3.4 * t;
        ell(x, y, r, r, if i % 2 == 0 { "#ff5d8f" } else { "#f2447a" });
        i -= 1;
    }
    opacity(1);
    if bones && follow {
        // Each circle sits on or inside a ring one segment wide around the one before it.
        for j in 1..count {
            ring(w.hx[j - 1], w.hy[j - 1], SEG, WHITE, 1.0, 1.0);
            line(w.hx[j - 1], w.hy[j - 1], w.hx[j], w.hy[j], INK);
        }
        for j in count {
            ell(w.hx[j], w.hy[j], 0.9, 0.9, INK);
        }
    }
}

// A small figure: a body, a round head with a fringe of hair, and eyes that look where it goes.
fn draw_figure() {
    let b = w.body;
    let f = b.facing;
    let stride = if b.ground && abs(b.vx) > 4 { sin(sim_time() * abs(b.vx) * 0.22) * 1.8 } else { 0.0 };
    let lift = if b.ground { 0.0 } else { 1.2 };
    ell(b.x - 2.0, b.y - 1.0 - max(stride, 0.0) - lift, 2.2, 1.5, "#2a2f5c");
    ell(b.x + 2.0, b.y - 1.0 - max(-stride, 0.0) - lift, 2.2, 1.5, "#2a2f5c");
    ell(b.x, b.y - 7.0, 5.0, 5.6, "#3c4a9a");
    ell(b.x - f * 0.6, b.y - 15.2, 5.8, 5.6, "#f0dbb4");
    ell(b.x + f * 2.4, b.y - 15.4, 1.0, 1.3, INK);
    ell(b.x - f * 0.6, b.y - 15.4, 1.0, 1.3, INK);
    // The fringe is a fixed bit of hair on the front of the head.
    ell(b.x - f * 0.8, b.y - 19.6, 5.6, 3.0, "#ff5d8f");
}

export "trailing-hair" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let count = number_control("segments", 8) as i64;
    let follow = toggle("follow");
    let bones = toggle("bones");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; reset_hair(); }
    for i in steps {
        step(tick(replay()));
    }

    artwork("valley");
    draw_solids(LEVEL[..]);
    draw_hair(clamp(count, 1, MAXN), follow, bones);
    draw_figure();
}
