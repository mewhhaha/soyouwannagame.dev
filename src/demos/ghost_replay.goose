namespace ghost_replay_lesson;
import stage;
import kit;
import std;
import math;

// A time trial ghost is a recorded lap played back next to you. There are two ways to record
// it. Store where the car was on every step (a lot of data, and always right), or store only
// the buttons pressed (a tiny amount of data) and drive the car again. The second way only works
// if the same buttons always give the same drive.

let CAP = 4800;       // longest lap that can be recorded, in steps
let LOOP = 12.0;
let TOP = 46.0;       // top speed on the road, and off it
let SLOW = 16.0;
let CX = 80.0;        // the track is an oval around this point
let CY = 44.0;
let MID_A = 54.0;     // the oval down the middle of the road
let MID_B = 28.0;

struct Car { x: f64 = 80, y: f64 = 72, h: f64 = 3.14159265, v: f64 = 0 }

// One lap as recorded: the buttons on each step, and where the car actually was.
struct Run {
    n: i64 = 0,
    code: u8[4800] = [0; 4800],
    px: f64[4800] = [0.0; 4800],
    py: f64[4800] = [0.0; 4800],
    ph: f64[4800] = [0.0; 4800],
}
var best = Run {};     // the lap the ghost plays
var cur = Run {};      // the lap being driven now

struct World {
    you: Car = Car {},
    ghost: Car = Car {},     // the ghost when it is driven from the stored buttons
    gn: i64 = 0,             // how far into the recording the ghost is
    prog: f64 = 0,           // angle travelled round the oval, to know when a lap is done
    prev: f64 = 1.5707963,
    exact: bool = true,
    started: bool = false,
}
var w = World {};

// Randomness that carries on between laps, so a replay does not get the same luck as the original run.
var seed = 12345;
fn luck() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return seed / 2147483648.0;
}

fn on_road(x: f64, y: f64) -> bool {
    let a = (x - CX) / 67;
    let b = (y - CY) / 40;
    let c = (x - CX) / 41;
    let d = (y - CY) / 16;
    return a * a + b * b < 1 && c * c + d * d > 1;
}

// The car physics: speed eases toward the top speed, the wheel turns it, grass slows it.
// `grip` scales the turn. It is always 1 unless the simulation is allowed to be inexact.
fn drive(c: Car&, steer: f64, gas: bool, grip: f64) {
    let top = if on_road(c.x, c.y) { TOP } else { SLOW };
    let want = if gas { top } else { 0.0 };
    c.v = c.v + (want - c.v) * min(1.0, 1.6 * STEP);
    c.h = c.h + steer * grip * 3.4 * STEP * clamp(c.v / 20, 0.25, 1.0);
    c.x = c.x + cos(c.h) * c.v * STEP;
    c.y = c.y + sin(c.h) * c.v * STEP;
}

// An inexact simulation lets a little chance into the grip, like a physics step that
// depends on the frame time or an uninitialised number. It wanders, so errors add up.
var wobble = 0.0;
fn grip_now(exact: bool) -> f64 {
    if exact { return 1.0; }
    wobble = wobble * 0.985 + 0.06 * (2 * luck() - 1);
    return 1 + wobble;
}

// The buttons are what gets stored, so they are rounded to what fits in one byte:
// the wheel in 17 steps and the gas on or off.
fn pack(steer: f64, gas: bool) -> u8 {
    let q = floor(steer * 8 + 0.5) + 8;
    let pedal = if gas { 32 } else { 0 };
    return (q + pedal) as u8;
}
fn wheel(code: u8) -> f64 { return ((code as i64) % 32 - 8) / 8.0; }
fn gas_on(code: u8) -> bool { return (code as i64) >= 32; }

fn lap_angle(c: Car) -> f64 { return atan2((c.y - CY) / MID_B, (c.x - CX) / MID_A); }

// A driver that follows the middle of the road, looking `look` radians ahead.
fn pilot(c: Car, look: f64) -> f64 {
    let ahead = lap_angle(c) + look;
    let want = atan2(CY + MID_B * sin(ahead) - c.y, CX + MID_A * cos(ahead) - c.x);
    return clamp(angle_delta(c.h, want) * 2.5, -1.0, 1.0);
}

// Record a lap by an earlier driver, the one the ghost will play back.
fn record_ghost(exact: bool) {
    var c = Car {};
    var prog = 0.0;
    var prev = lap_angle(c);
    var n = 0;
    while n < CAP && prog < 2 * PI {
        let code = pack(pilot(c, 0.62), true);
        best.code[n] = code;
        best.px[n] = c.x;
        best.py[n] = c.y;
        best.ph[n] = c.h;
        drive(c, wheel(code), gas_on(code), grip_now(exact));
        n = n + 1;
        let here = lap_angle(c);
        prog = prog + angle_delta(prev, here);
        prev = here;
    }
    best.n = n;
}

fn start_attempt() {
    w.you = Car {};
    w.ghost = Car {};
    w.gn = 0;
    w.prog = 0;
    w.prev = lap_angle(w.you);
    cur.n = 0;
}

// Nobody playing: a slightly worse driver than the ghost.
fn replay() -> Input {
    return Input { x: pilot(w.you, 0.4), y: -1 };
}

fn step(ctrl: Pad, exact: bool) {
    let code = pack(ctrl.x, ctrl.y < -0.3 || ctrl.action || ctrl.jump);
    drive(w.you, wheel(code), gas_on(code), grip_now(exact));
    if cur.n < CAP {
        cur.code[cur.n] = code;
        cur.px[cur.n] = w.you.x;
        cur.py[cur.n] = w.you.y;
        cur.ph[cur.n] = w.you.h;
        cur.n = cur.n + 1;
    }
    // The ghost: replay the stored buttons through the same physics.
    if w.gn < best.n {
        let stored = best.code[w.gn];
        drive(w.ghost, wheel(stored), gas_on(stored), grip_now(exact));
        w.gn = w.gn + 1;
    }
    let here = lap_angle(w.you);
    w.prog = w.prog + angle_delta(w.prev, here);
    w.prev = here;
    if w.prog >= 2 * PI || cur.n >= CAP {
        // Lap done. A faster lap becomes the new ghost.
        if w.prog >= 2 * PI && cur.n < best.n {
            for i in cur.n {
                best.code[i] = cur.code[i];
                best.px[i] = cur.px[i];
                best.py[i] = cur.py[i];
                best.ph[i] = cur.ph[i];
            }
            best.n = cur.n;
        }
        start_attempt();
    }
}

fn car_shape(x: f64, y: f64, h: f64, body: const u8[:], alpha: f64) {
    save();
    translate(x, y);
    rotate(h);
    opacity(alpha);
    rect(-6, -4, 12, 8, INK);
    rect(-5, -3, 10, 6, body);
    rect(0.5, -2.2, 3.2, 4.4, INK);
    rect(4.2, -2.6, 1.4, 5.2, WHITE);
    opacity(1);
    restore();
}

export "ghost-replay" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let inputs = toggle("inputs");
    let exact = toggle("exact");
    // Changing the physics starts the whole run over, so both ghosts are made under the same rules.
    if !w.started || exact != w.exact { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w.started = true;
        w.exact = exact;
        seed = 12345;
        wobble = 0;
        record_ghost(exact);
        start_attempt();
    }
    for i in steps {
        step(tick(replay()), exact);
    }

    // The track.
    rect(0, 0, 160, 100, "#16301f");
    ell(CX, CY, 69.5, 42.5, "#d9dcef");
    ell(CX, CY, 67, 40, "#4b4a57");
    ell(CX, CY, 43.5, 18.5, "#d9dcef");
    ell(CX, CY, 41, 16, "#16301f");
    for r in 6 {
        for c in 2 {
            rect(CX - 2 + 2 * c, 60 + 4 * r, 2, 4, if (r + c) % 2 == 0 { WHITE } else { INK });
        }
    }

    // The ghost, from whichever recording is chosen.
    if w.gn < best.n {
        let at = w.gn;
        if inputs {
            // Where the recording says it should be, and where the replayed physics put it.
            ring(best.px[at], best.py[at], 6.5, SUN);
            car_shape(w.ghost.x, w.ghost.y, w.ghost.h, "#c9d4ff", 0.8);
        } else {
            car_shape(best.px[at], best.py[at], best.ph[at], "#c9d4ff", 0.8);
        }
    }
    car_shape(w.you.x, w.you.y, w.you.h, MINT, 1.0);

    // How much each kind of recording stores for this lap: eight bytes a step, or one.
    let big = 110.0;
    opacity(if inputs { 0.45 } else { 1.0 });
    rect(14, 88, big, 3, PINK);
    opacity(if inputs { 1.0 } else { 0.45 });
    rect(14, 94, big / 8, 3, SKY);
    opacity(1);
}
