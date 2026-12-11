namespace air_control_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 60.0;
let ACCEL = 900.0;    // how fast the stick changes running speed on the ground
let JUMP = 150.0;
let GRAVITY = 420.0;
let TOP = 72.0;
let EDGE = 52.0;      // end of the near cliff; the far one starts 32 px later
let LEVEL = [Solid { -40, TOP, EDGE + 40, 28 }, Solid { EDGE + 32, TOP, 120, 28 }];

struct World {
    hero: Body = Body { x: 18, y: TOP },
    age: f64 = 0,         // seconds since the world started; the gull flies on this clock
    jumps: i64 = 0,
    hurt: bool = false,   // hit by the gull: no more steering until the respawn
    stick: f64 = 0,       // the stick as last read, for the arrow
}
var w = World {};

// Where the gull struck. It outlives the respawn so the hit stays on screen.
struct Mark { x: f64 = 0, y: f64 = 0, age: f64 = 9 }
var hit = Mark {};

// The gull glides left across the gap at jump height, then circles back in from the right.
fn gull_x(age: f64) -> f64 { 200 - (50 * age + 88) % 240 }
fn gull_y(age: f64) -> f64 { 34 + 2 * sin(age * 5) }

// Air control: the share of the ground acceleration the stick keeps after takeoff.
fn acceleration(ground: bool, control: f64) -> f64 {
    return if ground { ACCEL } else { ACCEL * control };
}

// The replay jumps for the far cliff. When the gull closes in, it steers back to the
// cliff it came from, waits for the gull to pass overhead, and jumps again.
fn replay(world: World) -> Input {
    let h = world.hero;
    let ahead = gull_x(world.age) - h.x;
    if !h.ground {
        let back = world.jumps == 1 && ((ahead > 0 && ahead < 24) || h.vx < 0);
        let steer = if !back { 1.0 } else if h.x > 40 { -1.0 } else { 0.0 };
        return Input { x: steer, jump: true };
    }
    let wait = world.jumps >= 1 && ahead > -12 && ahead < 60;
    return Input { x: if wait { 0.0 } else { 1.0 }, jump: !wait && h.x >= 44 && h.x < EDGE };
}

fn step(ctrl: Pad, control: f64) {
    var h .= w.hero;
    let stick = if w.hurt { 0.0 } else { ctrl.x };
    if !w.hurt {
        h.vx = approach(h.vx, stick * RUN, acceleration(h.ground, control) * STEP);
    }
    if ctrl.jump_pressed && h.ground && !w.hurt {
        h.vy = -JUMP;
        w.jumps += 1;
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    let gx = gull_x(w.age);
    let gy = gull_y(w.age);
    if !w.hurt && abs(h.x - gx) < 9 && abs(h.y - 11 - gy) < 14 {
        // Struck: stop dead and drop.
        w.hurt = true;
        h.vx = 0;
        h.vy = -30;
        hit = Mark { (h.x + gx) / 2, (h.y - 11 + gy) / 2, 0 };
    }
    w.stick = stick;
    w.age += STEP;
    hit.age += STEP;
    if h.x > 172 { h.x -= 200; }
    if h.y > 140 { w = World {}; }
}

fn draw_gull(x: f64, y: f64, t: f64) {
    let f = 2.5 * sin(t * 16);
    quad(x - 1, y, x - 4, y - 2 - f, x - 8, y - f, x - 2, y + 1.5, WHITE);
    quad(x + 1, y, x + 4, y - 2 - f, x + 8, y - f, x + 2, y + 1.5, WHITE);
    ell(x, y + 0.5, 3.5, 1.6, WHITE);
    ell(x - 3, y - 0.5, 1.6, 1.4, WHITE);
    rect(x - 6, y - 0.5, 1.8, 1, SUN);
    rect(x - 3.6, y - 1.2, 0.8, 0.8, INK);
}

export "air-control" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let control = number_control("control", 1);
    let steps, reset = advance(time, dt, 4.0);
    if reset {
        w = World {};
        hit = Mark {};
    }
    for i in steps {
        step(tick(replay(w)), control);
    }

    draw_image("bg/islands.webp");
    draw_solids(LEVEL[..], "turf");
    let h = w.hero;
    // A hit runner blinks as it falls.
    if !w.hurt || (w.age * 12) as i64 % 2 == 0 { draw_body(h, "courier-tail"); }
    // In the air, the arrow shows which way the stick is held; it fades as air control drops.
    if !h.ground && !w.hurt && w.stick != 0 {
        let x = h.x + 7 * w.stick;
        opacity(0.35 + 0.65 * control);
        line(h.x, h.y - 28, x, h.y - 28, MAG);
        quad(x + 3 * w.stick, h.y - 28, x, h.y - 30, x, h.y - 26, x + 3 * w.stick, h.y - 28, MAG);
        opacity(1);
    }
    draw_gull(gull_x(w.age), gull_y(w.age), w.age);
    if hit.age < 0.8 {
        opacity(1 - hit.age / 0.8);
        ring(hit.x, hit.y, 3 + 10 * hit.age, RED);
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
