namespace time_rewind_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let PLAT_Y = 66.0;
let PLAT_W = 20.0;
let HISTORY = 1200;   // ten seconds of snapshots at 120 steps per second

let GROUND = [Solid { 0, 74, 56, 26 }, Solid { 112, 74, 48, 26 }];

// The platform glides across the pit and back, driven only by its own clock.
fn platform_x(clock: f64) -> f64 {
    let u = (clock / 3.0) % 1.0;
    return 58 + 34 * (1 - abs(2 * u - 1));
}

// Everything that rewinds. One of these is saved every step.
struct Snap { hero: Body = Body {}, plat: f64 = 0 }

struct World {
    now: Snap = Snap { hero: Body { x: 12, y: 74 }, plat: 1.5 },
    history: Snap[1200] = [Snap {}; 1200],
    head: i64 = 0,       // where the next snapshot goes
    count: i64 = 0,      // how many snapshots are stored
    rewinding: bool = false,
    lost: f64 = 0,       // seconds spent at the bottom of the pit
    attempt: i64 = 0,    // replay only: 0 = careless jump, 1 = rewound and waiting, 2 = across
}
var w = World {};

fn record(snap: Snap) {
    w.history[w.head] = snap;
    w.head = (w.head + 1) % HISTORY;
    w.count = min(w.count + 1, HISTORY);
}

// Rewinding is just popping snapshots, newest first. The future is overwritten later.
fn rewind_one() -> bool {
    if w.count == 0 { return false; }
    w.head = (w.head + HISTORY - 1) % HISTORY;
    w.count -= 1;
    w.now = w.history[w.head];
    return true;
}

fn standing_on_platform(h: Body, plat: f64) -> bool {
    return h.ground && h.y == PLAT_Y && h.x + h.w / 2 > plat && h.x - h.w / 2 < plat + PLAT_W;
}

// The replay jumps carelessly once, falls, rewinds, then waits for the platform.
fn replay(world: World) -> Input {
    let h = world.now.hero;
    if world.lost > 0.3 || (world.rewinding && h.x > 30) {
        return Input { action: true };
    }
    if world.attempt == 0 {
        return Input { x: 1, jump: h.x >= 50 && h.ground };
    }
    if world.attempt == 1 {
        if h.x < 48 { return Input { x: 1 }; }
        let landing = platform_x(world.now.plat + 0.62);
        return Input { x: if h.ground && h.y == 74 && (landing < 79 || landing > 89) { 0.0 } else { 1.0 },
                       jump: h.ground && h.y == 74 && landing >= 79 && landing <= 89 };
    }
    // On the platform: ride it until it reaches the far ledge, then step off and stop.
    let ride = standing_on_platform(h, world.now.plat) && world.now.plat < 86;
    return Input { x: if ride || h.x > 140 { 0.0 } else { 1.0 } };
}

fn step(ctrl: Pad, green: bool, speed: i64) {
    w.rewinding = ctrl.action;
    if w.rewinding {
        for i in speed { rewind_one(); }
        // A green object keeps its own time: rewinding doesn't touch its clock.
        if green { w.now.plat += STEP; }
        w.lost = 0;
        if w.attempt == 0 && !clock.live { w.attempt = 1; }
        return;
    }
    if w.now.hero.y > 104 {
        w.lost += STEP;   // fallen: the world waits for you to rewind
        return;
    }
    record(w.now);
    var h .= w.now.hero;
    let before = platform_x(w.now.plat);
    w.now.plat += STEP;
    let after = platform_x(w.now.plat);
    if standing_on_platform(h, before) { h.x += after - before; }

    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    let level = [GROUND[0], GROUND[1], Solid { after, PLAT_Y, PLAT_W, 6 }];
    move_body(h, level[..], STEP);
    if !clock.live && w.attempt == 1 && standing_on_platform(h, after) { w.attempt = 2; }
    if h.x > 168 { h.x = -6; }
}

// A key cap like the jump icon, with a rewind arrow.
fn rewind_icon(lit: bool) {
    let y = if lit { 6.0 } else { 5.0 };
    rect(21, 5, 13, 13, "#192537");
    rect(22, y, 11, 10, if lit { "#a73d73" } else { "#46576e" });
    rect(22, y, 11, 1, if lit { "#ed94af" } else { "#9eaab8" });
    quad(27, y + 2, 27, y + 8, 23.5, y + 5, 23.5, y + 5, WHITE);
    quad(31.5, y + 2, 31.5, y + 8, 28, y + 5, 28, y + 5, WHITE);
}

export "time-rewind" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let green = toggle("green");
    let speed = number_control("speed", 2) as i64;
    let steps, reset = advance(time, dt, 10.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), green, speed);
    }

    draw_image("bg/afterglow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    let h = w.now.hero;
    let plat = platform_x(w.now.plat);
    draw_solids(GROUND[..], "turf");

    // The recorded past: the last two seconds of the hero's path.
    for i in min(w.count, 240) / 8 {
        let s = w.history[(w.head + HISTORY - 1 - i * 8) % HISTORY];
        let strength = if w.rewinding { 0.9 } else { 0.35 };
        opacity(strength * (1 - i / 30.0));
        rect(s.hero.x - 0.5, s.hero.y - 11.5, 1, 1, WHITE);
    }
    opacity(1);

    if green {
        glow(plat + PLAT_W / 2, PLAT_Y + 2, 18, 62, 213, 152);
        for i in 4 {
            let a = w.now.plat * 3 + i * 1.6;
            rect(plat + 10 + 12 * cos(a), PLAT_Y - 2 + 5 * sin(a * 1.3), 1, 1, MOSS);
        }
    }
    ledge(plat, PLAT_Y, PLAT_W, 6, "turf");
    if h.y < 110 { draw_body(h, "rogue"); }

    // While time runs backwards, wash the world out.
    if w.rewinding {
        opacity(0.28);
        rect(0, 0, 160, 100, "#3b2a55");
        opacity(1);
    }
    // History meter: how much of the past is still stored.
    rect(38, 10, 60, 3, INK);
    rect(38, 10, 60 * w.count / HISTORY, 3, if w.rewinding { SUN } else { SKY });
    rewind_icon(w.rewinding || (w.lost > 0 && (w.lost * 3) % 1.0 < 0.5));
    signal_jump(clock.prev.jump);
}
