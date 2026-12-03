namespace dash_trail_lesson;
import stage;
import kit;
import std;
import math;

var backdrop: u8[64000] = [0;64000];
var stamps_px: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let DASH_SPEED = 240.0;
let DASH_TIME = 0.25;    // seconds the dash lasts
let LOOP = 3.2;

let LEVEL = [Solid { 0, 76, 52, 24 }, Solid { 92, 76, 68, 24 }];

// One frozen copy of the sprite: where it was, which pose, which way it faced, and when.
struct Stamp { x: f64 = 0, y: f64 = 0, frame: f64 = 0, flip: bool = false, born: f64 = -99 }

struct World {
    hero: Body = Body { x: 10, y: 76 },
    charge: bool = true,
    dashing: f64 = 0,        // seconds of dash left
    dx: f64 = 1, dy: f64 = 0,
    next: f64 = 0,           // seconds until the next copy is stamped
    stamps: Stamp[64] = [Stamp {}; 64],
    head: i64 = 0,
}
var w = World {};


fn stamp_now() {
    let h = w.hero;
    w.stamps[w.head] = Stamp { h.x, h.y, DASH, h.facing < 0, sim_time() };
    w.head = (w.head + 1) % 64;
}

// Two dashes on a loop: across the gap, then up and back to the left, from the ground.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t < 0.55 { return Input { x: 1 }; }
    if t < 0.65 { return Input { x: 1, jump: true }; }
    if t < 0.78 { return Input { x: 1 }; }
    if t < 0.83 { return Input { x: 1, action: true }; }
    if t < 1.3 { return Input { x: 1 }; }
    if t < 1.7 { return Input { x: 0.0 }; }
    if t < 1.75 { return Input { x: -1, y: -1, action: true }; }
    return Input { x: 1 };
}

fn step(ctrl: Pad, count: f64) {
    var h .= w.hero;
    if ctrl.action_pressed && w.charge && w.dashing <= 0 {
        // Eight directions, or straight ahead when nothing is held.
        var dx = ctrl.x;
        var dy = ctrl.y;
        if dx == 0 && dy == 0 { dx = h.facing; }
        let len = hypot(dx, dy);
        w.dx = dx / len;
        w.dy = dy / len;
        w.dashing = DASH_TIME;
        w.next = 0;
        w.charge = false;
    }
    if w.dashing > 0 {
        h.vx = w.dx * DASH_SPEED;
        h.vy = w.dy * DASH_SPEED;
        if w.next <= 0 {
            stamp_now();
            w.next += DASH_TIME / count;
        }
        w.next -= STEP;
        w.dashing -= STEP;
        if w.dashing <= 0 {
            h.vx = w.dx * 60;
            h.vy = w.dy * 60;
        }
    } else {
        h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
        if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
        h.vy += GRAVITY * STEP;
    }
    move_body(h, LEVEL[..], STEP);
    if h.ground && w.dashing <= 0 { w.charge = true; }
    if h.x > 168 { h.x = -6; }
    if h.y > 140 { w = World {}; }
}

export "dash-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let count = number_control("count", 3);
    let fade = number_control("fade", 0.5);
    let tint = toggle("tint");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), count);
    }

    // The world without the afterimages.
    buffer_start(160, 100, 1);
    artwork("valley");
    draw_solids(LEVEL[..]);
    buffer_end();
    read_buffer(backdrop[..]);

    // Every live copy, oldest first, drawn on an empty layer. Older copies are fainter.
    buffer_start(160, 100, 1);
    for k in 64 {
        let s = w.stamps[(w.head + k) % 64];
        let age = sim_time() - s.born;
        if age >= 0 && age < fade {
            opacity(0.9 * (1 - age / fade));
            actor(s.x, s.y, s.frame, 2, if tint { "white" } else { "base" }, "runner", s.flip);
        }
    }
    opacity(1);
    buffer_end();
    read_buffer(stamps_px[..]);

    // Flatten each copy to one colour, then lay it over the world.
    for i in 16000 {
        let a = stamps_px[i * 4 + 3] / 255.0;
        for c in 3 {
            let bg = backdrop[i * 4 + c];
            let tc = if c == 0 { 255.0 } else if c == 1 { 70.0 } else { 105.0 };
            let copy = if tint { tc } else { stamps_px[i * 4 + c] };
            pixels[i * 4 + c] = (bg * (1 - a) + copy * a) as u8;
        }
        pixels[i * 4 + 3] = 255;
    }
    pixel_buffer(pixels[..], 160, 100);

    let h = w.hero;
    let pose = if w.dashing > 0 {
        DASH
    } else if !h.ground {
        air_pose(-h.vy)
    } else if abs(h.vx) > 4 {
        walk(sim_time() * abs(h.vx) / 50.0)
    } else {
        STAND
    };
    actor(h.x, h.y, pose, 2, "base", "runner", h.facing < 0);

    // Dash charge, like the hair colour: lit while the dash is ready.
    box(40, 6, 13, 6, WHITE);
    if w.charge { rect(42, 8, 9, 2, MINT); }
    signal_jump(clock.prev.jump);
}
