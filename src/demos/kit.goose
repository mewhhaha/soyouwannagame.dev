import stage;
import std;
import math;

// Shared plumbing for playable lessons: a fixed-step clock, keyboard-or-replay input,
// and a box-shaped body that runs and lands on solid rectangles.

let STEP = 1.0 / 120.0;

// What the controls say during one step. A replay returns one of these for any moment.
struct Input { x: f64 = 0, y: f64 = 0, jump: bool = false, action: bool = false }

// The same, plus the moments buttons went down or came up.
struct Pad {
    x: f64 = 0, y: f64 = 0, jump: bool = false, action: bool = false,
    jump_pressed: bool = false, jump_released: bool = false, action_pressed: bool = false,
}

struct Clock { sim: f64 = 0, acc: f64 = 0, live: bool = false, started: bool = false, prev: Input = Input {} }
var clock = Clock {};

// Decide how many fixed steps to run this frame, and whether the world starts over first.
// Nobody playing: the replay is a pure function of `time`, so scrubbing and restarts land on the
// same frame every time. Someone playing: the keyboard drives the clock in real time.
fn advance(time: f64, dt: f64, loop_len: f64) -> i64, bool {
    let live = pad_live();
    var reset = !clock.started || live != clock.live;
    clock.started = true;
    clock.live = live;
    if live {
        if reset {
            clock.sim = 0;
            clock.acc = 0;
            clock.prev = Input {};
        }
        clock.acc += dt;
        let steps = min(floor(clock.acc / STEP), 12.0);
        clock.acc = max(0.0, clock.acc - steps * STEP);
        return steps as i64, reset;
    }
    let target = time % loop_len;
    if target + 0.000001 < clock.sim {
        reset = true;
    }
    if reset {
        clock.sim = 0;
        clock.prev = Input {};
    }
    return floor((target - clock.sim) / STEP) as i64, reset;
}

// Read the controls for one step: the keyboard while someone plays, otherwise the replay.
fn tick(replay: Input) -> Pad {
    let now = if clock.live {
        Input { x: pad_x(), y: pad_y(), jump: pad_jump(), action: pad_action() }
    } else {
        replay
    };
    let was = clock.prev;
    clock.prev = now;
    clock.sim += STEP;
    return Pad {
        x: now.x, y: now.y, jump: now.jump, action: now.action,
        jump_pressed: now.jump && !was.jump,
        jump_released: !now.jump && was.jump,
        action_pressed: now.action && !was.action,
    };
}

// Seconds of simulation since the world last started over.
fn sim_time() -> f64 { clock.sim }
fn playing() -> bool { clock.live }

struct Solid { x: f64, y: f64, w: f64, h: f64 }

// `x` is the centre of the feet and `y` is the bottom edge, like `actor`.
struct Body {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, w: f64 = 10, h: f64 = 22,
    stride: f64 = 0, landing: f64 = 0,
    ground: bool = false, ceiling: bool = false, wall: f64 = 0, facing: f64 = 1,
}

fn overlaps(b: Body, s: Solid) -> bool {
    return b.x + b.w / 2 > s.x && b.x - b.w / 2 < s.x + s.w && b.y > s.y && b.y - b.h < s.y + s.h;
}

// Move along x, push out of anything hit, then do the same along y.
fn move_body(b: Body&, solids: const Solid[:], dt: f64) {
    let start_x = b.x;
    let grounded = b.ground;
    b.wall = 0;
    b.ceiling = false;
    b.ground = false;
    b.x += b.vx * dt;
    for s in solids {
        if overlaps(b, s) {
            if b.vx > 0 {
                b.x = s.x - b.w / 2;
                b.wall = 1;
            } else if b.vx < 0 {
                b.x = s.x + s.w + b.w / 2;
                b.wall = -1;
            }
            b.vx = 0;
        }
    }
    b.y += b.vy * dt;
    for s in solids {
        if overlaps(b, s) {
            if b.vy >= 0 {
                b.y = s.y;
                b.ground = true;
            } else {
                b.y = s.y + s.h + b.h;
                b.ceiling = true;
            }
            b.vy = 0;
        }
    }
    // A loop covers two footfalls. Record phase with the body so rewinding also
    // rewinds the feet, and changing speed never jumps to a different pose.
    if grounded { b.stride = (b.stride + abs(b.x - start_x)) % 24.0; }
    if b.ground {
        b.landing = if !grounded && sim_time() > dt { 0.075 } else { max(0.0, b.landing - dt) };
    } else {
        b.landing = 0.0;
    }
    if b.vx > 1 { b.facing = 1; } else if b.vx < -1 { b.facing = -1; }
}

// Ease horizontal speed toward the stick at `accel` pixels per second squared.
fn approach(value: f64, target: f64, step: f64) -> f64 {
    if value < target { return min(target, value + step); }
    return max(target, value - step);
}

fn draw_solids(solids: const Solid[:], material: const u8[:] = "") {
    for s in solids {
        ledge(s.x, s.y, s.w, s.h, material);
    }
}

// The explorer sprite, posed from the body's motion.
fn draw_body(b: Body, costume: const u8[:] = "runner", pal: const u8[:] = "base") {
    if b.ground {
        ell(b.x, b.y+0.38, 6.8, 1.21, "rgba(25,11,45,0.24)");
        ell(b.x, b.y+0.22, 4.2, 0.72, "rgba(22,12,39,0.38)");
    }
    let frame = if !b.ground {
        air_pose(-b.vy)
    } else if b.landing > 0 {
        LAND
    } else if abs(b.vx) > 4 {
        walk(b.stride / 48.0)
    } else {
        STAND
    };
    actor(b.x, b.y, frame, 2, pal, costume, b.facing < 0);
}
