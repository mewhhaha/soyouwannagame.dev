namespace coyote_time_lesson;
import stage;
import kit;
import std;
import math;

let GRACE = 0.1;      // seconds after leaving a ledge that still count as "on the ground"
let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;

let LEVEL = [Solid { 0, 72, 64, 28 }, Solid { 104, 72, 56, 28 }];

struct World {
    hero: Body = Body { x: 12, y: 72 },
    airborne: f64 = 0,     // seconds since the feet last touched a ledge
    jumped: bool = false,  // true from takeoff until the next landing
    mark_x: f64 = 0, mark_y: f64 = 0, mark_age: f64 = 9, mark_ok: bool = false,
}
var w = World {};

// The coyote rule itself: a late press still counts while the grace period lasts.
fn can_jump(airborne: f64, jumped: bool, grace: f64) -> bool {
    return !jumped && airborne <= grace;
}

// The replay runs off the ledge and presses jump 70 ms too late.
fn replay(world: World) -> Input {
    return Input { x: 1, jump: !world.hero.ground && world.airborne > 0.07 && world.airborne < 0.2 };
}

fn step(ctrl: Pad, grace: f64) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed {
        let ok = can_jump(w.airborne, w.jumped, grace);
        if w.airborne > 0 {
            // Remember where a press happened off the ledge, and whether it counted.
            w.mark_x = h.x;
            w.mark_y = h.y - 11;
            w.mark_age = 0;
            w.mark_ok = ok;
        }
        if ok {
            h.vy = -JUMP;
            w.jumped = true;
        }
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    if h.ground {
        w.airborne = 0;
        w.jumped = false;
    } else {
        w.airborne += STEP;
    }
    w.mark_age += STEP;
    // Off the right edge: come back in from the left. Down the pit: start again.
    if h.x > 168 { h.x = -6; }
    if h.y > 140 { w = World {}; }
}

export "coyote-time" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grace = if toggle("on") { GRACE } else { 0.0 };
    let steps, reset = advance(time, dt, 3.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), grace);
    }

    draw_image("bg/summit.webp");
    draw_solids(LEVEL[..], "snow");
    grad_rect(0, 35, W, 65, "rgba(45,28,93,0)", "rgba(97,36,101,0.27)");
    flurries(time);
    line(64.5, 72, 64.5, 100, MAG, 2, 2);
    draw_body(w.hero, "climber");

    // The grace meter drains while a late jump would still be accepted.
    if !w.jumped && w.airborne > 0 && w.airborne < grace {
        rect(w.hero.x - 10, w.hero.y - 32, 20, 3, INK);
        rect(w.hero.x - 10, w.hero.y - 32, 20 * (1 - w.airborne / grace), 3, MOSS);
    }
    // Where the late press happened: green if it was honoured, red if it was ignored.
    if w.mark_age < 1.2 {
        opacity(1 - w.mark_age / 1.2);
        ring(w.mark_x, w.mark_y, 4 + 6 * w.mark_age, if w.mark_ok { MOSS } else { RED });
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
