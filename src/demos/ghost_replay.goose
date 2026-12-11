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

// ---- Lush sunlit Mario Kart circuit drawing ----

fn draw_tree(x: f64, y: f64, r: f64) {
    ell(x + 1.2, y + 1.4, r * 1.08, r * 0.9, "rgba(18,46,20,0.34)");
    ell(x, y, r, r, "#227a32");
    ell(x - r * 0.22, y - r * 0.22, r * 0.72, r * 0.72, "#39ad42");
    ell(x - r * 0.34, y - r * 0.34, r * 0.36, r * 0.36, "#80e662");
}

fn draw_flower(x: f64, y: f64, petal: const u8[:]) {
    ell(x, y, 1.05, 1.05, petal);
    ell(x, y, 0.42, 0.42, "#ffd447");
}

fn draw_curb_ring(ra: f64, rb: f64, w: f64) {
    let segs = 64;
    for k in segs {
        let a0 = (k as f64) * 2.0 * PI / (segs as f64);
        let a1 = ((k + 1) as f64) * 2.0 * PI / (segs as f64) + 0.015;
        let col = if k % 2 == 0 { "#f7f8fc" } else { "#e63946" };
        quad(
            CX + ra * cos(a0), CY + rb * sin(a0),
            CX + (ra + w) * cos(a0), CY + (rb + w) * sin(a0),
            CX + (ra + w) * cos(a1), CY + (rb + w) * sin(a1),
            CX + ra * cos(a1), CY + rb * sin(a1),
            col
        );
    }
}

fn draw_circuit() {
    // Rich sunlit Mario Kart meadow grass with subtle mowing stripes
    rect(0, 0, 160, 100, "#439e3c");
    for s in 14 {
        let x0 = -40.0 + (s as f64) * 18.0;
        quad(x0, 0, x0 + 9.0, 0, x0 - 21.0, 100, x0 - 30.0, 100, "#4fb147");
    }

    // Soft sandy outer verge shoulder
    ell(CX, CY, 71.2, 44.2, "#c8b382");
    // Bold red-and-white outer curbs
    draw_curb_ring(66.8, 39.8, 2.8);
    // Textured dark asphalt & lighter sunlit mid-track surface
    ell(CX, CY, 67.0, 40.0, "#333846");
    ell(CX, CY, 63.0, 36.2, "#3d4354");
    ell(CX, CY, 45.2, 20.0, "#333846");

    // Bold red-and-white inner curbs + lush sunlit infield meadow
    draw_curb_ring(41.0, 16.0, 2.6);
    ell(CX, CY, 41.2, 16.2, "#46a33f");
    // Subtle mowing band inside infield
    ell(CX, CY, 34.0, 11.2, "#51b448");
    // Decorative infield Mario Kart stadium flowerbed & striped timing pavilion
    round_rect(CX - 14.0, CY - 4.2, 28.0, 8.4, 3.0, "#367e30");
    round_rect(CX - 9.0, CY - 3.2, 18.0, 6.4, 1.8, "#f7f8fc");
    for p in 5 {
        if p % 2 == 0 {
            rect(CX - 8.5 + (p as f64) * 3.4, CY - 3.0, 3.4, 6.0, "#e63946");
        }
    }
    label("TIME TRIAL", CX, CY - 1.7, "#111524", 3.1, 1);

    // Crisp dashed racing line along the oval centerline
    for k in 44 {
        let a0 = (k as f64) * 2.0 * PI / 44.0;
        let a1 = a0 + 0.068;
        line_w(
            CX + MID_A * cos(a0), CY + MID_B * sin(a0),
            CX + MID_A * cos(a1), CY + MID_B * sin(a1),
            "rgba(255,244,210,0.42)", 0.65
        );
    }

    // Crisp black-and-white checkered Start/Finish line & start gate posts
    for r in 8 {
        for c in 2 {
            rect(CX - 2.0 + 2.0 * (c as f64), 60.0 + 3.0 * (r as f64), 2.0, 3.0, if (r + c) % 2 == 0 { "#f7f8fc" } else { "#151722" });
        }
    }
    ell(CX, 58.6, 1.9, 1.9, "#e63946");
    ell(CX, 58.6, 1.0, 1.0, "#ffffff");
    ell(CX, 84.5, 1.9, 1.9, "#e63946");
    ell(CX, 84.5, 1.0, 1.0, "#ffffff");

    // Scenic Mario Kart trees & wildflowers around the four corners & infield
    draw_tree(8.5, 12.0, 5.0);
    draw_tree(16.0, 6.5, 4.0);
    draw_tree(151.5, 13.0, 5.2);
    draw_tree(144.0, 7.0, 3.8);
    draw_tree(9.0, 77.0, 4.8);
    draw_tree(152.0, 76.0, 4.9);

    draw_flower(22.0, 14.0, "#ffffff");
    draw_flower(12.0, 26.0, "#ff7aa8");
    draw_flower(148.0, 27.0, "#ffffff");
    draw_flower(136.0, 12.0, "#7cd9ff");
    draw_flower(18.0, 72.0, "#ffffff");
    draw_flower(141.0, 74.0, "#ff7aa8");
    draw_flower(CX - 24.0, CY - 2.0, "#ffffff");
    draw_flower(CX - 20.0, CY + 4.0, "#ff7aa8");
    draw_flower(CX + 23.0, CY - 3.0, "#ffffff");
    draw_flower(CX + 21.0, CY + 4.0, "#7cd9ff");
}

fn draw_ghost_trail(inputs: bool, at: i64, time: f64) {
    additive(true);
    if inputs {
        let count = min(gtrail_n, 28);
        if count > 2 {
            for s in 1..count {
                let i0 = (gtrail_n - count + s - 1) % 64;
                let i1 = (gtrail_n - count + s) % 64;
                let u = (s as f64) / (count as f64);
                opacity(u * 0.55);
                line_w(gtrail_x[i0], gtrail_y[i0], gtrail_x[i1], gtrail_y[i1], "#6ceeff", 1.2 + u * 2.4);
                if s % 3 == 0 {
                    ell(gtrail_x[i1], gtrail_y[i1], 0.7 + u * 0.8, 0.7 + u * 0.8, "#d9fcff");
                }
            }
        }
    } else {
        let span = min(at, 84);
        var prev_x = best.px[at - span];
        var prev_y = best.py[at - span];
        for step_k in 1..29 {
            let idx = at - span + (step_k * span) / 28;
            let u = (step_k as f64) / 28.0;
            let nx = best.px[idx];
            let ny = best.py[idx];
            if hypot(nx - prev_x, ny - prev_y) < 16.0 {
                opacity(u * 0.55);
                line_w(prev_x, prev_y, nx, ny, "#6ceeff", 1.2 + u * 2.4);
                if step_k % 3 == 0 {
                    ell(nx, ny, 0.7 + u * 0.8, 0.7 + u * 0.8, "#d9fcff");
                }
            }
            prev_x = nx;
            prev_y = ny;
        }
    }
    additive(false);
    opacity(1.0);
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

    draw_circuit();

    // The Time Trial ghost kart & shimmering cyan ghost trail
    let kw = 16.8;
    let kh = kw / 1.4491;
    if w.gn < best.n {
        let at = w.gn;
        draw_ghost_trail(inputs, at, time);
        let gx = if inputs { w.ghost.x } else { best.px[at] };
        let gy = if inputs { w.ghost.y } else { best.py[at] };
        let gh = if inputs { w.ghost.h } else { best.ph[at] };

        if inputs {
            // Yellow ring shows where the recorded lap says the ghost should be
            let rx = best.px[at];
            let ry = best.py[at];
            let desync = hypot(gx - rx, gy - ry);
            if desync > 2.5 {
                line_w(rx, ry, gx, gy, "#ffd447", 0.85, 1.8, 1.4);
            }
            ring_w(rx, ry, 6.8, "#ffd447", 1.15);
        }

        // Shimmering translucent cyan aura + Time Trial ghost kart SVG
        additive(true);
        let pulse = 8.5 + 1.2 * sin(time * 7.0);
        radial_glow(gx, gy, pulse, "rgba(100,235,255,0.42)", "rgba(100,235,255,0.0)");
        additive(false);
        opacity(0.86 + 0.1 * sin(time * 9.0));
        draw_frame("sprites/kart-ghost.webp", 0, 0, 1, 1, gx - kw * 0.5, gy - kh * 0.5, kw, kh, false, gh);
        opacity(1.0);
    }

    // The player's red Mario Kart sprite
    draw_frame("sprites/kart-red.webp", 0, 0, 1, 1, w.you.x - kw * 0.5, w.you.y - kh * 0.5, kw, kh, false, w.you.h);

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
