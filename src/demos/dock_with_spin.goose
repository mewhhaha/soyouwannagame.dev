namespace dock_with_spin_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The station turns so that people inside have weight, and the slot turns with it. In space
// nothing stops a roll by itself: one push starts it, and only a push the other way ends it.

let LOOP = 32.0;
let FAR = 150.0;

struct World { far: f64 = 150, speed: f64 = 17, roll: f64 = 0.4, rate: f64 = 0, gate: f64 = 0, end: i64 = 0, ended: f64 = -9, tries: i64 = 0, docks: i64 = 0, push: f64 = 0, gas: f64 = 0 }
var w = World {};

// The slot looks the same after half a turn.
fn off() -> f64 { var d = (w.roll - w.gate) % PI; if d > PI / 2 { d -= PI; } if d < -PI / 2 { d += PI; } return d; }

fn step(ctrl: Pad, spin: f64, keeps: bool, limit: f64) {
    let now = sim_time();
    w.gate += spin * PI / 180 * STEP;
    if w.end > 0 {
        if w.end == 1 { w.far -= 15 * STEP; w.roll = w.gate; }
        if now - w.ended > 2.2 { let g = w.gate; let t = w.tries; let d = w.docks; w = World { far: FAR, roll: g + 1.3, gate: g, tries: t, docks: d, .. }; }
        return;
    }
    w.push = ctrl.x; w.gas = -ctrl.y;
    w.rate += ctrl.x * 1.5 * STEP;
    // Air would slow a roll down. There is none.
    if !keeps { w.rate *= 1 - 2.2 * STEP; }
    w.roll += w.rate * STEP;
    w.speed = clamp(w.speed - ctrl.y * 14 * STEP, 5, 34);
    w.far -= w.speed * STEP;
    if w.far > 0 { return; }
    // At the door: the angle has to fit, and the roll has to keep up with the station.
    w.tries += 1; w.ended = now;
    if abs(off()) < limit * PI / 180 && abs(w.rate - spin * PI / 180) < 0.4 { w.end = 1; w.docks += 1; } else { w.end = 2; }
}

var spin_now = 0.0;
fn pilot(t: f64) -> Input {
    if w.end > 0 { return Input {}; }
    // The first try flies straight in without a roll.
    if w.tries == 0 { return Input {}; }
    let want = clamp(-off() * 1.5, -0.9, 0.9) + spin_now;
    let d = want - w.rate;
    return Input { x: if d > 0.05 { 1.0 } else if d < -0.05 { -1.0 } else { 0.0 }, .. };
}

export "dock-with-spin" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let spin = number_control("spin", 30);
    let keeps = toggle("keeps");
    let limit = number_control("limit", 12);
    spin_now = spin * PI / 180;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), spin, keeps, limit); }
    let t = sim_time();
    // We look along the flight path: x to the right, y down, z towards the pilot.
    let near = 1 - clamp(w.far, 0, FAR) / FAR;
    scene3(t, 0, PI / 2, 1.0, "#070a20", "#141a44", 80, 52, 0, 260);
    for i in 70 { let a = i * 2.4; let d = 40 + 150 * scenic_seed(i * 3.0); shape3(BALL, 80 + d * cos(a), 52 + d * 0.7 * sin(a), -230, 0.8 + 1.4 * scenic_seed(i + 4.0), 0.8 + 1.4 * scenic_seed(i + 4.0), 1, if i % 6 == 0 { "#ffd9a0" } else { "#dfe8ff" }, NEON); }
    push3(188, 132, -260, t * 0.03, 0.4); shape3(BALL, 0, 0, 0, 190, 190, 190, "#3f8fd0", PLANET); pop3();
    // The station comes closer.
    let depth = -w.far * 1.25 - 14;
    push3(80, 52, max(depth, -210), w.gate, 0, 0, 1);
    shape3(HEX, 0, 0, -16, 92, 92, 26, "#8f9bc0", METAL); shape3(HEX, 0, 0, -2, 78, 78, 4, "#aeb9d8", METAL, PI / 6);
    for k in 6 { let a = k * PI / 3 + PI / 6; shape3(BLOCK, 36 * cos(a), 36 * sin(a), 0.6, 7, 25, 2, if k % 2 == 0 { "#ffb93f" } else { "#e8ecf8" }, METAL, a); shape3(BALL, 43 * cos(a + PI / 6), 43 * sin(a + PI / 6), -4, 5, 5, 5, if (t * 2 + k * 0.33) % 1 < 0.5 { "#ff5d6c" } else { "#5a2438" }, if (t * 2 + k * 0.33) % 1 < 0.5 { NEON } else { 0.0 }); }
    for k in 18 { let a = k * 0.349; shape3(CUBE, 27 * cos(a), 27 * sin(a), 0.6, 1.6, 3.2, 1.6, if k % 3 == 0 { "#fff0b0" } else { "#59658f" }, if k % 3 == 0 { NEON } else { 0.0 }, a); }
    // The slot with its frame of lamps.
    let fits = abs(off()) < limit * PI / 180;
    let lamp = if fits { "#5fffa0" } else { "#ff7a5a" };
    shape3(BLOCK, 0, 0, 0.8, 45, 18, 2.4, "#4a5580", METAL); shape3(BLOCK, 0, 0, 1.4, 39, 11.6, 2.4, "#0a0d24");
    for k in 2 { let m = k * 2 - 1.0; shape3(CUBE, 0, m * 7.4, 2.4, 39, 1, 1, lamp, NEON); shape3(CUBE, m * 21, 0, 2.4, 1, 14, 1, lamp, NEON); for j in 4 { shape3(CUBE, -13 + j * 8.6, m * 3.2, 2.8, 3, 0.8, 0.4, "#8fe8ff", NEON); } }
    pop3();
    // Marks along the way show the speed.
    for k in 7 { let z = -((w.far + k * 24) % 168) * 1.25; if z < depth { continue; } for j in 4 { let a = j * PI / 2 + PI / 4; shape3(CUBE, 80 + 38 * cos(a), 52 + 30 * sin(a), z, 1, 1, 7, "#8fc0ff", NEON); } }
    // The ship seen from behind. It flies ahead of the camera and shrinks into the slot.
    let ahead = if w.end == 1 { min(1.0, (t - w.ended) / 1.1) } else { 0.0 };
    let z = 42 - 58 * ahead;
    if !(w.end == 2 && t - w.ended > 0.12) && ahead < 1 {
        push3(80, 52, z, w.roll, 0, 0, 0.62);
        shape3(BLOCK, 0, 0, 0, 30, 7, 9, "#f0f3ff", METAL); shape3(BLOCK, 0, 0, 1, 42, 2.8, 7, "#ff5d4a", METAL);
        for k in 2 { let m = k * 2 - 1.0; shape3(BLOCK, m * 21, 0, 1, 3, 9, 9, "#ffd24a", METAL); shape3(DRUM, m * 8, 0, 5, 6.4, 6.4, 2, "#39405e", METAL); shape3(DRUM, m * 8, 0, 6, 4.8, 4.8, 1.4 + 0.5 * sin(t * 40), "#8ff0ff", NEON);
            // Little jets that turn the ship.
            if w.push != 0 { shape3(CONE, m * 20, m * w.push * -7, 1, 3, 3, 6, "#fff0b0", NEON, 0, m * w.push * PI / 2); } }
        shape3(BLOCK, 0, -4.4, 0, 3, 5, 7, "#ff5d4a", METAL); shape3(BALL, 0, 0, 5, 5, 4, 2, "#39405e");
        pop3();
    }
    if w.end == 2 { let u = (t - w.ended) / 1.1; if u < 1 { for k in 26 { let a = k * 2.4; let d = 46 * u * (0.4 + scenic_seed(k + 1.0)); shape3(ROCK, 80 + d * cos(a), 52 + d * sin(a), 34, 10 * (1 - u), 10 * (1 - u), 10 * (1 - u), if k % 3 == 0 { "#ff5d3d" } else if k % 3 == 1 { "#ffb93f" } else { "#fff0c4" }, NEON, k); } } }
    finish3();
    counter("DOCKED", w.docks, 4, 3, 36, "#7df7a8");
    counter("DISTANCE", max(0.0, w.far), 44, 3, 46, "#8fe8ff");
    counter("OFF BY", abs(off()) * 180 / PI, 114, 3, 42, if fits { "#7df7a8" } else { "#ff8d98" });
    // Two needles: your roll and the station's.
    round_rect(56, 87, 48, 10, 2.4, PANEL_INK);
    label("ROLL", 60, 90, "#c9d2f4", 3.6);
    rect(76, 91.6, 24, 0.8, "#59629c");
    rect(88 + clamp(spin * PI / 180, -1.2, 1.2) * 10 - 0.5, 88.4, 1, 7, "#7df7a8");
    ell(88 + clamp(w.rate, -1.2, 1.2) * 10, 92, 1.7, 1.7, "#ffb93f");
    if w.end > 0 { plate(if w.end == 1 { "DOCKED" } else if abs(off()) > limit * PI / 180 { "WRONG ANGLE" } else { "WRONG ROLL" }, 56, 14, 48, if w.end == 1 { "#7df7a8" } else { "#ff8d98" }); }
}
