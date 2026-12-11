namespace jump_buffer_lesson;
import stage;
import kit;
import std;
import math;

let BUFFER = 0.12;    // seconds an early press stays stored before it is forgotten
let RUN = 56.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let FLOOR = 80.0;

// One hop lasts 85 steps, so it covers 85 × RUN / 120 pixels. Hurdles sit one hop apart,
// and a lap of the screen is exactly five hops, so a perfect rhythm never breaks.
let HOP = 85.0 * RUN / 120.0;
let LAP = 5.0 * HOP;
let START = 10.0;     // where the first hop leaves the ground
let LEVEL = [
    Solid { -40, FLOOR, 240, 20 },
    Solid { START + 16, FLOOR - 12, 8, 12 },
    Solid { START + 16 + HOP, FLOOR - 12, 8, 12 },
    Solid { START + 16 + 2 * HOP, FLOOR - 12, 8, 12 },
    Solid { START + 16 + 3 * HOP, FLOOR - 12, 8, 12 },
];

struct World {
    hero: Body = Body { x: -14, y: FLOOR, vx: RUN },
    press_age: f64 = 9,   // seconds since jump went down; large means no press is waiting
    stuck: f64 = 0,       // seconds spent pushing against a hurdle
    mark_x: f64 = 0, mark_y: f64 = 0, mark_age: f64 = 9, mark_ok: bool = false,
}
var w = World {};

// The buffer itself: a press still counts when the feet touch down, if it is recent enough.
fn buffered(press_age: f64, window: f64) -> bool {
    return press_age <= window;
}

// The replay keeps running and presses jump about 0.09 s before each landing, like a player
// in rhythm. If a hurdle stops it, it waits a moment and presses again from the ground.
fn replay(world: World) -> Input {
    let h = world.hero;
    let first = h.ground && h.x >= START && h.x < START + 6;
    let early = !h.ground && h.vy > 0 && h.y > FLOOR - 12;
    return Input { x: 1, jump: first || early || world.stuck > 0.3 };
}

fn mark(h: Body, ok: bool) {
    w.mark_x = h.x;
    w.mark_y = if ok { h.y } else { h.y - 11 };
    w.mark_age = 0;
    w.mark_ok = ok;
}

fn step(ctrl: Pad, window: f64) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed {
        w.press_age = 0;
    }
    if h.ground && buffered(w.press_age, window) {
        // Gold ring: this jump came from a press made in the air.
        if w.press_age > 0 { mark(h, true); }
        h.vy = -JUMP;
        w.press_age = 9;
    } else if w.press_age <= window && w.press_age + STEP > window {
        // Red ring: the press ran out before the feet found the ground.
        mark(h, false);
    }
    w.press_age += STEP;
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    w.stuck = if h.ground && h.wall != 0 { w.stuck + STEP } else { 0.0 };
    w.mark_age += STEP;
    if h.x > 172 { h.x -= LAP; }
    if h.x < 172 - LAP { h.x += LAP; }
}

export "jump-buffer" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    // With the buffer off the window is zero: only a press made on the ground counts.
    let window = if toggle("on") { BUFFER } else { 0.0 };
    let steps, reset = advance(time, dt, LAP / RUN);
    if reset {
        // The replay runs in from off-screen so its loop joins up; a player starts standing.
        w = World {};
        if playing() { w.hero = Body { x: 6, y: FLOOR }; }
    }
    for i in steps {
        step(tick(replay(w)), window);
    }

    draw_image("bg/cable.webp");
    draw_solids(LEVEL[..], "snow");
    grad_rect(0, 35, W, 65, "rgba(45,28,93,0)", "rgba(25,45,91,0.28)");
    flurries(time);
    let h = w.hero;
    draw_body(h, "climber");

    // The stored press drains while the runner is still in the air.
    if !h.ground && w.press_age < window {
        rect(h.x - 10, h.y - 30, 20, 3, INK);
        rect(h.x - 10, h.y - 30, 20 * (1 - w.press_age / window), 3, SUN);
    }
    if w.mark_age < 0.8 {
        opacity(1 - w.mark_age / 0.8);
        ring(w.mark_x, w.mark_y, 3 + 9 * w.mark_age, if w.mark_ok { SUN } else { RED });
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
