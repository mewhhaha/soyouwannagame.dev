namespace fall_gravity_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 60.0;
let JUMP = 175.0;
let GRAVITY = 380.0;   // the pull on the way up while jump is held
let FLOOR = 84.0;
let LEVEL = [Solid { -40, FLOOR, 240, 16 }, Solid { 36, FLOOR - 7, 6, 7 }, Solid { 96, FLOOR - 18, 12, 18 }];

// One dot every three steps of the latest jump, gold where the heavier gravity pulled.
struct Dot { x: f64 = 0, y: f64 = 0, heavy: bool = false }

struct World {
    hero: Body = Body { x: 14, y: FLOOR },
    age: f64 = 0,          // seconds since the world started; the replay waits a moment first
    air: f64 = 0,          // seconds since takeoff
    from_x: f64 = -99, from_y: f64 = 0, from_vx: f64 = 0,   // where and how fast the latest jump took off
    dots: Dot[40] = [Dot {}; 40], count: i64 = 0, ticks: i64 = 0,
}
var w = World {};

// Fall faster than you rise: a heavier pull once falling, or once jump is let go on the way up.
fn gravity_scale(vy: f64, holding: bool, fall: f64, cut: bool) -> f64 {
    let falling = vy > 0;
    let let_go = cut && vy < 0 && !holding;
    return if falling || let_go { fall } else { 1.0 };
}

// The replay taps jump to hop the stone, then holds it all the way over the crate.
fn replay(world: World) -> Input {
    let h = world.hero;
    let tap = (h.ground && h.x > 26 && h.x < 34) || (!h.ground && world.air < 0.07);
    let hold = (h.ground && h.x > 76 && h.x < 86) || (!h.ground && world.from_x > 70);
    return Input { x: if world.age < 0.3 { 0.0 } else { 1.0 }, jump: tap || hold };
}

fn step(ctrl: Pad, fall: f64, cut: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground {
        h.vy = -JUMP;
        w.from_x = h.x;
        w.from_y = h.y - 11;
        w.from_vx = h.vx;
        w.count = 0;
        w.ticks = 0;
    }
    let scale = gravity_scale(h.vy, ctrl.jump, fall, cut);
    h.vy += GRAVITY * scale * STEP;
    move_body(h, LEVEL[..], STEP);
    w.air = if h.ground { 0.0 } else { w.air + STEP };
    if !h.ground && w.ticks % 3 == 0 && w.count < 40 {
        w.dots[w.count] = Dot { h.x, h.y - 11, scale > 1 };
        w.count += 1;
    }
    w.ticks += 1;
    w.age += STEP;
    if h.x > 168 { h.x -= 174; }
    if h.x < -6 { h.x += 174; }
}

fn inside_level(x: f64, y: f64) -> bool {
    for s in LEVEL {
        if x > s.x && x < s.x + s.w && y > s.y && y < s.y + s.h { return true; }
    }
    return false;
}

// The same takeoff under one plain gravity: up and down take equally long.
fn draw_plain_arc() {
    opacity(0.7);
    for i in 1..60 {
        let t0 = (i - 1) * 0.02;
        let t1 = i * 0.02;
        let x1 = w.from_x + w.from_vx * t1;
        let y1 = w.from_y - rise(t1, JUMP, GRAVITY);
        if inside_level(x1, y1 + 11) || y1 > 110 { break; }
        if i % 2 == 0 {
            line(w.from_x + w.from_vx * t0, w.from_y - rise(t0, JUMP, GRAVITY), x1, y1, MAG);
        }
    }
    opacity(1);
}

export "fall-gravity" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let fall = number_control("fall", 2);
    let cut = toggle("cut");
    let steps, reset = advance(time, dt, 3.2);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), fall, cut);
    }

    draw_image("bg/sunmeadow.webp");
    draw_solids(LEVEL[..], "turf");
    if w.from_x > -99 { draw_plain_arc(); }
    for i in w.count {
        let d = w.dots[i];
        rect(d.x - 0.75, d.y - 0.75, 1.5, 1.5, if d.heavy { SUN } else { WHITE });
    }
    draw_body(w.hero, "courier-tail");
    signal_jump(clock.prev.jump);
}
