namespace corner_correction_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 60.0;
let JUMP = 190.0;
let GRAVITY = 410.0;
let FLOOR = 92.0;
let UPPER = 52.0;    // top of the upper floor
let HOLE = 80.0;     // left edge of the hole in it, which is 12 px wide: 1 px to spare on each side
let LEVEL = [
    Solid { -40, FLOOR, 240, 8 },
    Solid { 40, UPPER, HOLE - 40, 8 },
    Solid { HOLE + 12, UPPER, 120, 8 },
];

struct World {
    hero: Body = Body { x: 50, y: FLOOR },
    age: f64 = 0,     // seconds since the world started
    bonks: i64 = 0,   // head hits so far; after one, the replay lines up properly
    mark_x: f64 = 0, mark_y: f64 = 0, mark_dir: f64 = 0, mark_age: f64 = 9,
}
var w = World {};

fn blocked(b: Body) -> bool {
    for s in LEVEL {
        if overlaps(b, s) { return true; }
    }
    return false;
}

// Corner correction: when the head is about to clip a ceiling corner, slide the body sideways
// by the smallest shift, at most `reach` pixels, that clears it. Returns the shift.
fn corner_nudge(b: Body, reach: f64) -> f64 {
    var probe = b;
    probe.x += b.vx * STEP;               // where move_body's sideways pass puts the body
    guard b.vy < 0 && !blocked(probe) else { return 0.0; }
    probe.y += b.vy * STEP;               // ...and then its upward pass
    guard blocked(probe) else { return 0.0; }
    let x = probe.x;
    for i in 1..(reach as i64 + 1) {
        for side in [-1.0, 1.0] {
            probe.x = x + side * i;
            if !blocked(probe) { return side * i; }
        }
    }
    return 0.0;
}

// The replay walks under the hole, stops 3.5 px right of centre and jumps straight up.
// After a bonk it lines up exactly and tries again. Above the hole it walks off to the right.
fn replay(world: World) -> Input {
    let h = world.hero;
    if h.y > UPPER + 8 {
        let target = HOLE + 6 + (if world.bonks == 0 { 3.5 } else { 0.0 });
        let off = target - h.x;
        let walk = if !h.ground || world.age < 0.3 || abs(off) <= 1.5 { 0.0 } else if off > 0 { 1.0 } else { -1.0 };
        let ready = h.ground && walk == 0 && abs(h.vx) < 1 && world.age > 0.3;
        return Input { x: walk, jump: ready || h.vy < 0 };
    }
    return Input { x: if h.y <= UPPER { 1.0 } else { 0.0 }, jump: h.vy < 0 };
}

fn step(ctrl: Pad, enabled: bool, reach: f64) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    let shift = if enabled { corner_nudge(h, reach) } else { 0.0 };
    if shift != 0 {
        w.mark_x = h.x;
        w.mark_y = h.y - h.h;
        w.mark_dir = shift;
        w.mark_age = 0;
        h.x += shift;
    }
    move_body(h, LEVEL[..], STEP);
    if h.ceiling {
        w.bonks += 1;
        w.mark_x = h.x;
        w.mark_y = h.y - h.h;
        w.mark_dir = 0;
        w.mark_age = 0;
    }
    w.mark_age += STEP;
    w.age += STEP;
    if h.x > 172 { h.x -= 200; }
    if h.x < -28 { h.x += 200; }
}

export "corner-correction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let enabled = toggle("on");
    let reach = number_control("reach", 4);
    let steps, reset = advance(time, dt, 3.2);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), enabled, reach);
    }

    draw_image("bg/amethyst.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    draw_solids(LEVEL[..], "snow");
    grad_rect(0, 46, W, 54, "rgba(81,24,128,0)", "rgba(88,19,135,0.31)");
    // The hole's edges, dropped to the floor so you can see how far off the runner stands.
    line(HOLE + 0.5, UPPER + 8, HOLE + 0.5, FLOOR, MAG, 1, 2);
    line(HOLE + 11.5, UPPER + 8, HOLE + 11.5, FLOOR, MAG, 1, 2);
    draw_body(w.hero, "climber");

    if w.mark_age < 0.7 {
        opacity(1 - w.mark_age / 0.7);
        if w.mark_dir == 0 {
            // A bonk: the head stopped dead under the block.
            ring(w.mark_x, w.mark_y, 2 + 8 * w.mark_age, RED);
        } else {
            // A nudge: where the body was, and an arrow the way it was pushed.
            dash_box(w.mark_x - 5, w.mark_y, 10, 22, MOSS, 2);
            let d = if w.mark_dir > 0 { 1.0 } else { -1.0 };
            let y = w.mark_y - 4;
            line(w.mark_x - d * 4, y, w.mark_x + d * 5, y, MOSS);
            quad(w.mark_x + d * 8, y, w.mark_x + d * 5, y - 2.5, w.mark_x + d * 5, y + 2.5, w.mark_x + d * 8, y, MOSS);
        }
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
