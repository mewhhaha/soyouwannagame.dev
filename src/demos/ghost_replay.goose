namespace ghost_replay_lesson;
import stage;
import diorama;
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

struct Car { x: f64 = 80, y: f64 = 72, h: f64 = 3.14159265, v: f64 = 0, roll: f64 = 0 }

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

// Passive visual trail of the input-replayed ghost car for the shimmering cyan ghost ribbon
var gtrail_x: f64[64] = [0.0; 64];
var gtrail_y: f64[64] = [0.0; 64];
var gtrail_n = 0;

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
    c.roll += c.v * STEP;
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
    gtrail_n = 0;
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
        if w.gn % 3 == 0 {
            let slot = gtrail_n % 64;
            gtrail_x[slot] = w.ghost.x;
            gtrail_y[slot] = w.ghost.y;
            gtrail_n += 1;
        }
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

    if !diorama::begin(diorama::HARBOUR, "meshes/harbour.png") { return; }
    diorama::actor_at(w.you.x-CX,w.you.y-CY,w.you.h,0,1.08,w.you.roll,0);
    // gn counts completed steps. The recording stores the state AFTER each
    // step, so the corresponding sample lies one slot behind the read head.
    let at = max(0,w.gn-1);
    let active = w.gn > 0 && w.gn < best.n;
    let gx = if inputs { w.ghost.x } else { best.px[at] };
    let gy = if inputs { w.ghost.y } else { best.py[at] };
    if active {
        let gh = if inputs { w.ghost.h } else { best.ph[at] };
        diorama::actor_at(gx-CX,gy-CY,gh,4,1.12,w.ghost.roll,0);
    }
    diorama::render(diorama::HARBOUR,time,0,0,-6,0.12*sin(time*0.68),0.86,161,0.62);
    if active {
        let span = if inputs { min(gtrail_n-1,24) } else { min(at/3,24) };
        for j in span {
            let i = (gtrail_n-j-1+64)%64;
            let k = (i+63)%64;
            let a = at-j*3;
            let x0 = if inputs { gtrail_x[i] } else { best.px[a] };
            let y0 = if inputs { gtrail_y[i] } else { best.py[a] };
            let x1 = if inputs { gtrail_x[k] } else { best.px[a-3] };
            let y1 = if inputs { gtrail_y[k] } else { best.py[a-3] };
            let fade = 1.0-j/24.0;
            diorama::strip(x0-CX,y0-CY,x1-CX,y1-CY,1.75*fade,0.92*fade,1);
        }
    }
    diorama::finish();
    if active && inputs {
        let x,y = diorama::project(best.px[at]-CX,best.py[at]-CY,1.2);
        let x1,y1 = diorama::project(gx-CX,gy-CY,1.2);
        if hypot(x1-x,y1-y)>2.5 { line_w(x,y,x1,y1,"#ffd447",0.85,1.8,1.4); }
        ring_w(x,y,6.8,"#ffd447",1.15);
    }

    // Crisp Lap-Time Comparison HUD (top-left) & Simulation badge (top-right)
    round_rect(3.0, 2.5, 45.0, 14.5, 3.0, "rgba(11,14,26,0.84)");
    label("YOU", 6.0, 4.4, "#ff7a84", 3.6);
    label_number((cur.n as f64) * STEP, 2, 44.5, 4.2, "#ffffff", 3.9, 2);
    label("GHOST", 6.0, 10.6, "#7ceeff", 3.6);
    label_number((best.n as f64) * STEP, 2, 44.5, 10.4, "#9ef4ff", 3.9, 2);

    round_rect(112.0, 2.5, 45.0, 9.0, 3.0, "rgba(11,14,26,0.84)");
    label(if exact { "EXACT SIM" } else { "INEXACT!" }, 134.5, 5.0, if exact { "#4ef0a8" } else { "#ffd447" }, 3.8, 1);

    // Bottom storage comparison pill: 8 bytes/step (positions) vs 1 byte/step (inputs)
    round_rect(5.0, 85.5, 150.0, 12.5, 3.0, "rgba(11,14,26,0.86)");
    let big = 104.0;
    opacity(if inputs { 0.4 } else { 1.0 });
    label("POS 8B", 8.5, 87.2, "#ff769d", 3.4);
    round_rect(34.0, 87.6, big, 3.2, 1.2, "#ff769d");
    opacity(if inputs { 1.0 } else { 0.4 });
    label("INP 1B", 8.5, 92.8, "#6fa8ff", 3.4);
    round_rect(34.0, 93.1, big / 8.0, 3.2, 1.2, "#6fa8ff");
    opacity(1.0);
    label(if inputs { "12.5%" } else { "100%" }, 151.5, 89.8, if inputs { "#6fa8ff" } else { "#ff769d" }, 4.0, 2);
}
