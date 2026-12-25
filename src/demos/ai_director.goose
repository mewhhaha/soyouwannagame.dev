namespace ai_director_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 40.0;
let TOP = 15.0;      // the street runs from y 15 to y 51
let BOTTOM = 51.0;
let GROUP_X = 34.0;  // where the four survivors hold formation
let GROUP_Y = 33.0;
let SPEED = 6.0;     // how fast the street scrolls past as they push forward
let PEAK_AT = 0.8;   // intensity that ends the build-up
let PEAK_HOLD = 3.5; // seconds to keep the pressure on at the top
let RELAX_FOR = 6.0; // seconds of quiet, at least
let RANGE = 50.0;    // how far the survivors can shoot

// The director's four moods, plus a plain constant stream for comparison.
let BUILD = 0;
let PEAK = 1;
let FADE = 2;
let RELAX = 3;
let CONSTANT = 4;
let NAMES = ["BUILD UP", "PEAK", "FADE", "RELAX", "CONSTANT"];
let TINT = ["#ff9f3c", "#ff4a6e", "#b07cff", "#35d68a", "#9aa6e0"];

struct Zed { x: f64 = 0, y: f64 = 0, alive: bool = false, speed: f64 = 10, bite: f64 = 0, kind: i64 = 0 }
struct Splat { x: f64 = 0, y: f64 = 0, age: f64 = 9.0 }

struct World {
    director: bool = true, phase: i64 = 0, phase_time: f64 = 0, spawn_wait: f64 = 0.5,
    intensity: f64 = 0, seed: i64 = 1, flash: f64 = 0,
    aim: f64[4] = [0.1, 0.4, 0.7, 0.9], tracer: f64[4] = [0.0; 4],
    target_y: f64[4] = [0.0; 4], target_x: f64[4] = [0.0; 4],
    zs: Zed[24] = [Zed {}; 24],
    splats: Splat[16] = [Splat {}; 16],
    splat_head: i64 = 0,
}
var w = World {};
var history: f64[400] = [0.0; 400];
var phases: u8[400] = [0; 400];

fn rnd() -> f64 {
    w.seed = (w.seed * 48271) % 2147483647;
    return w.seed / 2147483647.0;
}

fn spawn(count: i64) {
    for n in count {
        for &z in w.zs {
            if !z.alive {
                z.alive = true;
                z.x = 165.0 + rnd() * 10.0;
                z.y = TOP + 4.0 + rnd() * (BOTTOM - TOP - 8.0);
                z.speed = 15.0 + rnd() * 8.0;
                z.bite = 0.0;
                z.kind = (w.seed % 3) as i64;
                break;
            }
        }
    }
}

fn enter(phase: i64) {
    w.phase = phase;
    w.phase_time = 0.0;
}

// The director watches how intense things are for the players and decides what to spawn.
// Build up until it peaks, hold the peak briefly, let it fade, then leave the players alone.
fn director_step() {
    w.phase_time += STEP;
    if w.phase == BUILD {
        w.spawn_wait -= STEP;
        if w.spawn_wait <= 0.0 {
            spawn(2 + (rnd() * 3.0) as i64);
            w.spawn_wait = 0.6 + rnd() * 0.4;
        }
        if w.intensity >= PEAK_AT { enter(PEAK); }
    } else if w.phase == PEAK {
        if w.phase_time >= PEAK_HOLD { enter(FADE); }
    } else if w.phase == FADE {
        if w.intensity < 0.35 { enter(RELAX); }
    } else if w.phase == RELAX {
        if w.phase_time >= RELAX_FOR && w.intensity < 0.15 {
            enter(BUILD);
            w.spawn_wait = 0.3;
        }
    }
}

// The same enemies, with no director: a steady stream whatever is happening.
fn constant_step() {
    w.spawn_wait -= STEP;
    if w.spawn_wait <= 0.0 {
        spawn(2 + (rnd() * 3.0) as i64);
        w.spawn_wait = 1.2;
    }
}

fn world_step() {
    if w.director { director_step(); } else { constant_step(); }
    let t = sim_time();
    for &z in w.zs {
        if !z.alive { continue; }
        z.x -= z.speed * STEP;
        if z.x < GROUP_X + 12.0 {
            z.x = max(z.x, GROUP_X + 12.0);
            z.y += (GROUP_Y - z.y) * 2.0 * STEP;
            z.bite += STEP;
            // A zombie in reach bites now and then, and that is what drives intensity up.
            if z.bite >= 0.8 {
                z.bite = 0.0;
                w.flash = 0.14;
            }
        }
    }
    // Survivors shoot the nearest zombie in range; each shot is about a coin flip.
    for s in 4 {
        w.aim[s] -= STEP;
        if w.aim[s] > 0.0 { continue; }
        var best = -1;
        var best_x = 1000.0;
        for z, i in w.zs {
            if z.alive && z.x < GROUP_X + RANGE && z.x < best_x { best = i; best_x = z.x; }
        }
        if best >= 0 {
            w.aim[s] = 0.8 + rnd() * 0.3;
            w.tracer[s] = 0.08;
            w.target_x[s] = w.zs[best].x;
            w.target_y[s] = w.zs[best].y;
            if rnd() < 0.45 {
                w.splats[w.splat_head] = Splat { x: w.zs[best].x, y: w.zs[best].y, age: 0.0 };
                w.splat_head = (w.splat_head + 1) % 16;
                w.zs[best].alive = false;
            }
        } else {
            w.aim[s] = 0.1;
        }
    }
    for s in 4 { w.tracer[s] = max(0.0, w.tracer[s] - STEP); }
    w.flash = max(0.0, w.flash - STEP);
    for &sp in w.splats {
        if sp.age < 8.0 {
            sp.age += STEP;
            sp.x -= SPEED * STEP;
        }
    }

    // Intensity chases the threat: enemies close to the group. It climbs fast and falls slowly.
    var threat = 0.0;
    for z in w.zs {
        if z.alive { threat += clamp(1.0 - (z.x - GROUP_X) / 60.0, 0.0, 1.0); }
    }
    threat = min(1.0, threat / 2.5);
    if threat > w.intensity {
        w.intensity = min(1.0, w.intensity + 1.2 * STEP * (threat - w.intensity + 0.1));
    } else {
        w.intensity = max(0.0, w.intensity - 0.25 * STEP);
    }
    let slot = (t * 10.0) as i64;
    if slot < 400 {
        history[slot] = w.intensity;
        phases[slot] = (if w.director { w.phase } else { CONSTANT }) as u8;
    }
}

fn survivor_pos(s: i64) -> f64, f64 {
    let dx = [1.0, -7.5, 4.0, -5.0];
    let dy = [-10.0, -2.5, 4.5, 11.0];
    return GROUP_X + dx[s], GROUP_Y + dy[s];
}

fn survivor_aim_angle(s: i64, t: f64) -> f64 {
    let sx, sy = survivor_pos(s);
    if w.tracer[s] > 0.0 {
        return atan2(w.target_y[s] - sy, max(6.0, w.target_x[s] - sx));
    }
    let base = [-0.14, -0.04, 0.06, 0.15];
    let sweep = sin(t * (1.35 + (s as f64) * 0.27) + (s as f64) * 1.9) * 0.11;
    return base[s] + sweep;
}

// ---- drawing ----

let PITCH = 0.72;    // how far the camera looks down

// The street fills the space between the plates. This turns a street position into the ground.
fn down(y: f64) -> f64 { return 50 + (30 + (y - TOP) * 1.12 - 50) / sin(PITCH); }

fn city(t: f64) {
    scene3(t, 0, PITCH, 1, "#2a1a6e", "#ff7ab8", 80, 50, 0, 100000);
    let scroll = SPEED * t;
    shape3(BLOCK, 80, 60, -3, 260, 130, 6, "#6a5ac8");
    // Paving stones and lane marks, so you can see the four move forward.
    for i in 13 {
        let x = (((i * 16.0 - scroll) % 208.0) + 208.0) % 208.0 - 20;
        shape3(ROUND, x, down(33), 0, 9, 2.4, 0.5, "#ffe27a");
        shape3(ROUND, x, down(16.4), 0.3, 15.4, 7, 1.6, if i % 2 == 0 { "#a99cf0" } else { "#9486e4" });
        shape3(ROUND, x, down(54), 0.3, 15.4, 9, 1.6, if i % 2 == 0 { "#a99cf0" } else { "#9486e4" });
    }
    // Shops along the back, with lit windows and striped awnings.
    for i in 8 {
        let x = (((i * 27.0 - scroll) % 216.0) + 216.0) % 216.0 - 28;
        let back = down(9.5);
        let c = ["#ff7fa8", "#4fc8e8", "#ffb84a", "#7fd86a"][i % 4];
        shape3(BLOCK, x, back - 8, 17, 25, 12, 36, c);
        shape3(BLOCK, x, back - 1.8, 6, 21, 0.8, 9, "#3a2a8c");
        for k in 3 { shape3(ROUND, x - 7 + k * 7, back - 1.4, 6.4, 5.6, 0.8, 6.8, if (i + k) % 3 == 0 { "#fff0a0" } else { "#ffd86a" }, NEON); }
        for k in 6 { shape3(ROUND, x - 10 + k * 4, back + 1, 12.6, 3.9, 6, 1.2, if k % 2 == 0 { "#ffffff" } else { "#ff5f7c" }, 0, 0, 0.5); }
        for k in 2 { shape3(ROUND, x - 6 + k * 12, back - 1.6, 21, 6, 0.8, 7, "#ffe9a0", NEON); }
        // A street lamp between shops.
        rod3(x + 13.5, back + 4, 0, x + 13.5, back + 4, 17, 0.6, "#3a2a8c");
        shape3(BALL, x + 13.5, back + 4, 18, 3.6, 3.6, 3.6, "#fff6c0", NEON);
        if x > -6 && x < 140 { light3(x + 13.5, back + 10, 19, 34); }
    }
}

// Lean a character back and turn it a little our way, so the camera sees its face.
fn stand(x: f64, y: f64, face: f64, size: f64) {
    push3(x, down(y), 0.3, 0, 0.3);
    push3(0, 0, 0, face + 0.5 * cos(face), 0, 0, size);
}
fn stood() { pop3(); pop3(); }

// A slow, silly zombie with its arms out.
fn zombie(z: Zed, i: i64, t: f64) {
    let skin = ["#7fe07a", "#9ae86a", "#5fd0a0"][z.kind];
    let shirt = ["#ff7a4a", "#4a8cff", "#c86ae8"][z.kind];
    let beat = t * (z.speed - SPEED) * 0.8 + i * 1.7;
    let bite = clamp((z.bite - 0.5) * 4, 0.0, 1.0);
    stand(z.x - 2.5 * bite, z.y, PI, 0.92);
    push3(0, 0, 0, 0, 0, 0.12 * sin(beat));
    for k in 2 {
        let s = k * 2 - 1.0;
        rod3(0, s * 1.6, 4, 2 * s * sin(beat), s * 1.6, 0.8, 1.2, "#4a3a9c");
        shape3(ROCK, 2 * s * sin(beat) + 0.8, s * 1.6, 0.8, 3.4, 2.4, 1.8, "#2a1f66");
        // Arms straight out in front, bobbing.
        rod3(0, s * 3, 7.6, 5.6 + 1.6 * bite, s * 2.6, 8 + 1.1 * sin(beat + k * 2), 1, skin);
        shape3(ROCK, 6 + 1.6 * bite, s * 2.6, 8 + 1.1 * sin(beat + k * 2), 2.4, 2.2, 2, skin);
    }
    shape3(ROUND, 0, 0, 6.2, 5, 6.6, 6, shirt);
    push3(0.8, 0, 12.4, 0, 0, 0.12 * sin(beat * 0.5));
    shape3(BALL, 0, 0, 0, 7.6, 8, 7.6, skin);
    shape3(ROCK, -1, 0, 3.2, 5, 6, 2.8, "#4a3a7c");
    // One eye is bigger than the other.
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(ROCK, 3.1, s * 1.8, 0.8, 1.6, 2.4 + k * 0.8, 2.4 + k * 0.8, "#ffffff");
        shape3(GEM, 4, s * 1.8, 0.8, 0.9, 1.3, 1.4, "#3a1430");
    }
    shape3(ROUND, 3.4, 0, -2, 1.4, 3.6, 1.6 + 1.6 * bite, "#7a1f4a");
    pop3();
    pop3();
    stood();
}

// The four friends. Each has its own coat and ears.
fn friend(s: i64, t: f64) {
    let x, y = survivor_pos(s);
    let coat = ["#ffb52e", "#ff7ab0", "#5fa8ff", "#4fe0a0"][s];
    let fur = ["#ff9a4a", "#fff0f6", "#b8865a", "#8ae05a"][s];
    let kick = w.tracer[s] / 0.08;
    let beat = t * 6 + s * 1.6;
    stand(x - kick, y, survivor_aim_angle(s, t), 1.05);
    for k in 2 {
        let q = k * 2 - 1.0;
        rod3(0, q * 1.6, 4, 1.8 * q * sin(beat), q * 1.6, 0.8, 1.1, "#3a2a7c");
        shape3(ROCK, 1.8 * q * sin(beat) + 0.6, q * 1.6, 0.8, 3.4, 2.4, 1.8, "#2a1f66");
    }
    shape3(ROUND, 0, 0, 6, 5.4, 6.4, 5.8, coat);
    shape3(ROUND, -3, 0, 6.4, 2.6, 5, 5, "#5a48b8");
    push3(0.4, 0, 12.2);
    shape3(BALL, 0, 0, 0, 7.8, 8.2, 7.4, fur);
    shape3(DRUM, -0.1, 0, 1.9, 8, 8.4, 1.5, coat);
    shape3(BALL, 2.9, 0, -1.4, 3, 3.6, 2.6, "#fff6ea");
    shape3(ROCK, 4.4, 0, -0.9, 1, 1.4, 1, "#3a1c3c");
    for k in 2 {
        let q = k * 2 - 1.0;
        shape3(ROCK, 3.4, q * 1.9, 0.5, 1, 1.4, 2, "#2a1448");
        if s == 0 { shape3(CONE, -0.4, q * 2.6, 4.6, 2.6, 2.8, 4.4, fur, 0, 0, q * -0.2); }
        if s == 1 { shape3(BALL, -0.6, q * 1.9, 6.2, 1.8, 2.4, 7, fur); }
        if s == 2 { shape3(BALL, -0.4, q * 3.2, 3.4, 2, 3, 3, fur); }
        if s == 3 { shape3(BALL, 0.8, q * 2.2, 3.6, 3, 3, 3, fur); shape3(ROCK, 2, q * 2.2, 3.8, 1, 1.2, 1.6, "#2a1448"); }
    }
    pop3();
    // The blaster.
    shape3(ROUND, 4.4, 2, 6.6, 8, 2.4, 2.8, "#ff5f7c", METAL);
    rod3(8, 2, 6.8, 10.6, 2, 6.8, 0.9, "#ffe27a", METAL);
    rod3(0, 3.2, 7.6, 4, 2.4, 6, 1.1, coat);
    if kick > 0.4 { shape3(GEM, 12.5, 2, 6.8, 4, 4, 6, "#fff6a0", NEON, 0, 0, PI / 2); }
    stood();
    if kick > 0 {
        rod3(x + 10, down(y) - 1, 7, w.target_x[s], down(w.target_y[s]), 7, 0.55, "#fff27a", NEON);
    }
}

// The pressure over time, coloured by the director's mood.
fn graph(t: f64) {
    let phase = if w.director { w.phase } else { CONSTANT };
    round_rect(3, 75, 154, 22.4, 3.4, "rgba(34,20,92,0.95)");
    let gx = 8.0;
    let gw = 144.0;
    let bottom = 94.4;
    let gh = 14.6;
    let now = min(399, (t * 10.0) as i64);
    let dx = gw / 400.0;
    for i in 200 {
        if i * 2 > now { break; }
        let h = history[i * 2] * gh;
        rect(gx + i * 2 * dx, bottom - h, dx * 2 + 0.15, h + 0.4, TINT[phases[i * 2] as i64]);
    }
    let peak = bottom - gh * PEAK_AT;
    line_w(gx, peak, gx + gw, peak, "#ffffff", 0.6, 2.2, 1.8);
    line_w(gx, bottom + 0.4, gx + gw, bottom + 0.4, "rgba(255,255,255,0.35)", 0.6);
    let cx = gx + now * dx;
    let cy = bottom - history[now] * gh;
    ell(cx, cy, 2.2, 2.2, WHITE);
    ell(cx, cy, 1.3, 1.3, TINT[phase]);
    label("PRESSURE", if t < 20 { 151.0 } else { 9.0 }, 76.4, "#c8baff", 4.2, if t < 20 { 2.0 } else { 0.0 });
}

export "ai-director" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    if director != w.director { clock.started = false; }  // replay from the start with the new mode
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World { director: director, .. };
        for i in 400 { history[i] = 0.0; phases[i] = 0; }
    }
    for i in steps {
        tick(Input {});
        world_step();
    }
    let t = sim_time();

    city(t);
    for z, i in w.zs { if z.alive { zombie(z, i, t); } }
    for s in 4 { friend(s, t); }
    // A zombie that is hit goes up in a puff.
    for sp in w.splats {
        if sp.age > 0.5 { continue; }
        let u = sp.age / 0.5;
        for k in 9 {
            let a = k * 0.698;
            let r = 3 + 9 * sqrt(u);
            let d = 6 * (1 - u);
            shape3(ROCK, sp.x + r * cos(a), down(sp.y) + r * sin(a), 7 + 5 * u, d, d, d, if k % 3 == 0 { "#ffffff" } else if k % 3 == 1 { "#a8f07a" } else { "#ffe27a" });
        }
    }
    finish3();

    if w.flash > 0 {
        opacity(0.5 * w.flash / 0.14);
        box(1, 1, 158, 98, "#ff3f5e");
        opacity(1);
    }
    graph(t);
    // The four moods in order, with the one that is running lit up.
    if director {
        for k in 4 {
            let on = w.phase == k;
            round_rect(3 + k * 39.0, 3, 37, 9.4, 3, if on { TINT[k] } else { "rgba(34,20,92,0.9)" });
            label(NAMES[k], 21.5 + k * 39.0, 5.6, if on { WHITE } else { "#9a8cd8" }, 4.4, 1);
        }
    } else {
        round_rect(42, 3, 76, 9.4, 3, "rgba(150,24,60,0.94)");
        label("NO DIRECTOR: ALWAYS SPAWNING", 80, 5.6, WHITE, 4.2, 1);
    }
}
