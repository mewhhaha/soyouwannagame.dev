namespace moving_platforms_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 62.0;
let JUMP = 185.0;
let GRAVITY = 420.0;
let TOP = 64.0;

let LEFT = Solid { 0, TOP, 28, 36 };
let RIGHT = Solid { 132, TOP, 28, 36 };
let WIDTH = 30.0;
let DOCK_L = 44.0;     // platform centre when it touches the left ledge
let DOCK_R = 116.0;    // ...and the right ledge
let WAIT = 0.6;        // seconds parked at each end
let TRAVEL = 1.8;      // seconds to cross

struct World {
    hero: Body = Body { x: 14, y: TOP },
    age: f64 = 0,
    plat: f64 = DOCK_L,      // centre of the platform
    speed: f64 = 0,          // how far it moved per second this step
    hopped: bool = false,    // the replay has made its jump
    air: bool = false,       // between takeoff and landing
    take_x: f64 = 0,         // where the last jump started
    mark_x: f64 = 0, mark_age: f64 = 9, mark_ok: bool = false,
}
var w = World {};

// The platform follows a fixed path in time, parked at each end and moving at a steady speed in between.
fn platform_at(age: f64) -> f64 {
    let lap = (age % (2 * (WAIT + TRAVEL))) / (WAIT + TRAVEL);
    let t = if lap < 1 { lap } else { lap - 1 };
    let leg = clamp((t * (WAIT + TRAVEL) - WAIT) / TRAVEL, 0.0, 1.0);
    return if lap < 1 { DOCK_L + (DOCK_R - DOCK_L) * leg } else { DOCK_R - (DOCK_R - DOCK_L) * leg };
}

fn standing_on_platform(h: Body) -> bool {
    return h.ground && abs(h.y - TOP) < 0.5 && abs(h.x - w.plat) < WIDTH / 2 + 1;
}

// The replay boards at the left, jumps straight up once at mid-span and gets off at the right.
fn replay(world: World) -> Input {
    let h = world.hero;
    if !h.ground { return Input {}; }
    if h.x < 28 { return Input { x: if world.plat - DOCK_L < 6 { 1.0 } else { 0.0 } }; }
    if h.x > 132 { return Input { x: 1 }; }
    let off = world.plat - h.x;
    if !world.hopped && world.plat > 70 && world.plat < 82 && abs(off) < 5 && abs(h.vx) < 1 {
        return Input { jump: true };
    }
    if world.plat > DOCK_R - 2 { return Input { x: 1 }; }
    // Walk to the middle of the docked platform and then stand still. Staying put is exactly
    // what the platform has to cope with.
    return Input { x: if h.x < DOCK_L { 1.0 } else { 0.0 } };
}

fn step(ctrl: Pad, carry: bool, inherit: f64) {
    var h .= w.hero;
    // Move the platform first, so everything that stands on it can be moved by the same amount.
    let next = platform_at(w.age + STEP);
    let moved = next - w.plat;
    let riding = standing_on_platform(h);
    w.plat = next;
    w.speed = moved / STEP;
    if riding && carry { h.x += moved; }
    // Walking and air control. In the air there is no friction: speed is kept.
    if h.ground { h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP); }
    else if ctrl.x != 0 { h.vx = approach(h.vx, ctrl.x * RUN, 300 * STEP); }
    if ctrl.jump_pressed && h.ground {
        h.vy = -JUMP;
        // Jumping off, keep the platform's velocity, or lose it.
        if riding { h.vx += w.speed * inherit; w.hopped = true; }
        w.air = true;
        w.take_x = h.x;
    }
    h.vy += GRAVITY * STEP;
    let solids = [LEFT, RIGHT, Solid { w.plat - WIDTH / 2, TOP, WIDTH, 5 }];
    move_body(h, solids[..], STEP);
    if w.air && h.ground {
        w.air = false;
        w.mark_x = h.x;
        w.mark_age = 0;
        w.mark_ok = standing_on_platform(h);
    }
    w.age += STEP;
    w.mark_age += STEP;
    if h.y > 124 || h.x > 150 { w = World {}; }
}

export "moving-platforms" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let carry = toggle("carry");
    let inherit = number_control("inherit", 1.0);
    let steps, reset = advance(time, dt, 14.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), carry, inherit);
    }

    draw_image("bg/afterglow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    draw_solids([LEFT, RIGHT][..], "sandstone");
    ledge(w.plat - WIDTH / 2, TOP, WIDTH, 5, "sandstone");
    // The platform's own velocity, drawn as an arrow over it.
    let ax = w.plat;
    let len = w.speed * 0.3;
    if abs(len) > 1.5 {
        let d = if len > 0 { 1.0 } else { -1.0 };
        line(ax, TOP + 9, ax + len, TOP + 9, MOSS);
        quad(ax + len + d * 3, TOP + 9, ax + len, TOP + 6.5, ax + len, TOP + 11.5, ax + len + d * 3, TOP + 9, MOSS);
    }
    // A line where the jump started: the rider drifts away from it with the platform's speed.
    if w.air { line(w.take_x, TOP - 2, w.take_x, TOP - 46, MAG, 2, 2); }
    draw_body(w.hero, "acrobat");
    if w.mark_age < 0.7 {
        opacity(1 - w.mark_age / 0.7);
        ring(w.mark_x, TOP, 2 + 9 * w.mark_age, if w.mark_ok { MOSS } else { RED });
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
