namespace ai_director_lesson;
import stage;
import kit;
import std;
import math;

// A 3x5 pixel font, one bit per dot, so labels need no text support.
let CHARS = "0123456789%ABCDEFGHIJKLMNOPQRSTUVWXYZ:.- ";
let FONT = [31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695, 21157, 11245, 27566, 31015, 27502, 31143, 31140, 31087, 23533, 29847, 4719, 23469, 18727, 24557, 31597, 31599, 31716, 31609, 27565, 31183, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 1040, 2, 448, 0];


fn write(text: const u8[:], x: f64, y: f64, colour: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                let g = FONT[k];
                for dot in 15 {
                    if (g / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + dot % 3, y + dot / 3, 1, 1, colour);
                    }
                }
            }
        }
    }
}

// Write a whole number; returns the x just after it.
fn write_num(n: i64, x: f64, y: f64, colour: const u8[:]) -> f64 {
    var digits = 1;
    var rest = n / 10;
    while rest > 0 { digits += 1; rest /= 10; }
    var p = 1;
    for i in digits - 1 { p *= 10; }
    var at = x;
    for i in digits {
        let d = (n / p) % 10;
        let g = FONT[d];
        for dot in 15 {
            if (g / (1 << (14 - dot))) % 2 == 1 { rect(at + dot % 3, y + dot / 3, 1, 1, colour); }
        }
        at += 4;
        p /= 10;
    }
    return at;
}

let LOOP = 40.0;
let TOP = 14.0;      // the corridor floor runs from y 14 to y 52
let BOTTOM = 52.0;
let GROUP_X = 34.0;  // where the survivors stand
let GROUP_Y = 33.0;
let SPEED = 6.0;     // how fast the floor slides past while they walk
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
let TINT = ["#ff9f4a", "#ff5d6c", "#b36bff", "#3ed598", "#8d93b8"];
let SURVIVORS = [SKY, GOLD, MINT, PINK];

struct Zed { x: f64 = 0, y: f64 = 0, alive: bool = false, speed: f64 = 10, bite: f64 = 0 }
struct World {
    director: bool = true, phase: i64 = 0, phase_time: f64 = 0, spawn_wait: f64 = 0.5,
    intensity: f64 = 0, seed: i64 = 1, flash: f64 = 0,
    aim: f64[4] = [0.1, 0.4, 0.7, 0.9], tracer: f64[4] = [0.0; 4], target_y: f64[4] = [0.0; 4], target_x: f64[4] = [0.0; 4],
    zs: Zed[24] = [Zed {}; 24],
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
                z.x = 165 + rnd() * 10;
                z.y = TOP + 4 + rnd() * (BOTTOM - TOP - 8);
                z.speed = 15 + rnd() * 8;
                z.bite = 0;
                break;
            }
        }
    }
}

fn enter(phase: i64) {
    w.phase = phase;
    w.phase_time = 0;
}

// The director watches how intense things are for the players and decides what to spawn.
// Build up until it peaks, hold the peak briefly, let it fade, then leave the players alone.
fn director_step() {
    w.phase_time += STEP;
    if w.phase == BUILD {
        w.spawn_wait -= STEP;
        if w.spawn_wait <= 0 {
            spawn(2 + (rnd() * 3) as i64);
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
    if w.spawn_wait <= 0 {
        spawn(2 + (rnd() * 3) as i64);
        w.spawn_wait = 1.2;
    }
}

fn world_step() {
    if w.director { director_step(); } else { constant_step(); }
    let t = sim_time();
        for &z in w.zs {
        if !z.alive { continue; }
        z.x -= z.speed * STEP;
        if z.x < GROUP_X + 12 {
            z.x = max(z.x, GROUP_X + 12);
            z.y += (GROUP_Y - z.y) * 2 * STEP;
            z.bite += STEP;
            // A zombie in reach bites now and then, and that is what drives intensity up.
            if z.bite >= 0.8 {
                z.bite = 0;
                w.flash = 0.12;
            }
        }
    }
    // Survivors shoot the nearest zombie in range; each shot is about a coin flip.
    for s in 4 {
        w.aim[s] -= STEP;
        if w.aim[s] > 0 { continue; }
        var best = -1;
        var best_x = 1000.0;
        for z, i in w.zs {
            if z.alive && z.x < GROUP_X + RANGE && z.x < best_x { best = i; best_x = z.x; }
        }
        if best >= 0 {
            w.aim[s] = 0.8 + rnd() * 0.3;
            w.tracer[s] = 0.07;
            w.target_x[s] = w.zs[best].x;
            w.target_y[s] = w.zs[best].y;
            if rnd() < 0.45 { w.zs[best].alive = false; }
        } else {
            w.aim[s] = 0.1;
        }
    }
    for s in 4 { w.tracer[s] = max(0.0, w.tracer[s] - STEP); }
    w.flash = max(0.0, w.flash - STEP);
    // Intensity chases the threat: enemies close to the group. It climbs fast and falls slowly.
    var threat = 0.0;
    for z in w.zs {
        if z.alive { threat += clamp(1 - (z.x - GROUP_X) / 60.0, 0.0, 1.0); }
    }
    threat = min(1.0, threat / 2.5);
    if threat > w.intensity {
        w.intensity = min(1.0, w.intensity + 1.2 * STEP * (threat - w.intensity + 0.1));
    } else {
        w.intensity = max(0.0, w.intensity - 0.25 * STEP);
    }
    let slot = (t * 10) as i64;
    if slot < 400 {
        history[slot] = w.intensity;
        phases[slot] = (if w.director { w.phase } else { CONSTANT }) as u8;
    }
}

fn survivor_pos(s: i64) -> f64, f64 {
    let dx = [0.0, -7.0, 3.0, -5.0];
    let dy = [-9.0, -2.0, 4.0, 11.0];
    return GROUP_X + dx[s], GROUP_Y + dy[s];
}

fn draw_corridor(t: f64) {
    rect(0, 0, 160, 100, "#10121f");
    rect(0, TOP - 4, 160, BOTTOM - TOP + 8, "#2a2f48");
    rect(0, TOP, 160, BOTTOM - TOP, "#1c2038");
    // Floor tiles slide left as the group walks.
    let shift = (t * SPEED) % 16.0;
    for i in 12 {
        let x = i * 16.0 - shift;
        line(x, TOP, x, BOTTOM, "#242a48");
    }
    rect(0, TOP - 4, 160, 4, "#3a4068");
    rect(0, BOTTOM, 160, 4, "#3a4068");
    // A doorway at the far end where the zombies come from.
    rect(155, TOP, 5, BOTTOM - TOP, "#2a1620");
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

    draw_corridor(t);
    for &z in w.zs {
        if !z.alive { continue; }
        ell(z.x, z.y + 3, 3.4, 1.4, "#0a0a14");
        ell(z.x - 3, z.y - 2, 1.4, 1.1, "#4a8a3a");
        ell(z.x - 3, z.y + 2, 1.4, 1.1, "#4a8a3a");
        ell(z.x, z.y, 3.2, 3.6, "#5fb04a");
        ell(z.x - 0.6, z.y, 1.6, 2.6, "#3a7a30");
    }
    for s in 4 {
        let sx, sy = survivor_pos(s);
        if w.tracer[s] > 0 { line(sx + 3, sy, w.target_x[s], w.target_y[s], "#fff2b0"); }
        ell(sx, sy + 3, 3.6, 1.4, "#0a0a14");
        ell(sx, sy, 3.2, 3.6, SURVIVORS[s]);
        rect(sx + 1, sy - 0.6, 6, 1.2, "#cfd3ee");
    }
    // The survivors flash red when they are bitten.
    if w.flash > 0 {
        opacity(w.flash * 4);
        ell(GROUP_X - 2, GROUP_Y, 18, 20, "rgba(255,93,108,0.3)");
        opacity(1);
    }
    write(if w.director { "DIRECTOR" } else { "CONSTANT SPAWNS" }, 4, 4, if w.director { SUN } else { "#8d93b8" });

    // The graph: intensity over the whole run, coloured by what the director was doing.
    let gx = 5.0;
    let gw = 150.0;
    let gy = 62.0;
    let gh = 28.0;
    rect(gx, gy, gw, gh, "#171a2e");
    let now = (t * 10) as i64;
    for i in 400 {
        if i > now { break; }
        let x = gx + i * gw / 400.0;
        let phase = phases[i] as i64;
        opacity(0.28);
        rect(x, gy, gw / 400.0 + 0.4, gh, TINT[phase]);
        opacity(1);
        let h = round(history[i] * gh);
        rect(x, gy + gh - h, gw / 400.0 + 0.4, 1.2, WHITE);
    }
    line(gx, gy + gh * (1 - PEAK_AT), gx + gw, gy + gh * (1 - PEAK_AT), "#5a6190", 2, 2);
    line(gx, gy + gh, gx + gw, gy + gh, "#5a6190");
    let phase = if w.director { w.phase } else { CONSTANT };
    write("INTENSITY", 5, 93, "#9aa0c8");
    write(NAMES[phase], 100, 93, TINT[phase]);
}
