namespace rings_as_health_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// You hold any number of rings, and they are not hit points: one is enough to live. A hit throws
// all of them on the floor, and you have a few seconds to pick up what you can.

let LOOP = 24.0;
let COURSE = 620.0;
let MOST = 24;

struct Loose { x: f64 = 0, y: f64 = 0, z: f64 = 0, vx: f64 = 0, vy: f64 = 0, vz: f64 = 0, until: f64 = -9 }
struct World { x: f64 = 20, z: f64 = 0, vx: f64 = 0, vz: f64 = 0, face: f64 = 1, rings: i64 = 0, taken: u8[72] = [0; 72], loose: Loose[24] = [Loose {}; 24], hurt: f64 = -9, falls: i64 = 0, hits: i64 = 0, cam: f64 = 60, got: f64 = -9, spill: i64 = 0, down: f64 = -9, foot: f64 = 0 }
var w = World {};

// Rings stand in arcs of six, and spiky balls roll between them.
fn ring_x(i: i64) -> f64 { return 50 + (i / 6) * 50.0 + (i % 6) * 6.5; }
fn ring_z(i: i64) -> f64 { return if (i / 6) % 3 == 1 { 6 + 13 * sin((i % 6 + 0.5) / 6 * PI) } else { 6.0 }; }
let SPIKES = [122.0, 206.0, 262.0, 350.0, 420.0, 520.0];
fn spike_x(i: i64, t: f64) -> f64 { return SPIKES[i] + 14 * sin(t * 1.5 + i * 2); }

fn step(ctrl: Pad, scatter: bool, stay: f64) {
    let now = sim_time();
    if now - w.down < 1.6 { return; }
    if now - w.down < 1.6 + STEP * 1.5 { w.x = max(20.0, w.x - 40); w.z = 0; w.vz = 0; w.vx = 0; }
    let stunned = now - w.hurt < 0.45;
    let want = if stunned { w.vx } else { ctrl.x * 46 };
    w.vx += clamp(want - w.vx, -110 * STEP, 110 * STEP);
    if ctrl.x != 0 && !stunned { w.face = ctrl.x; }
    w.x = clamp(w.x + w.vx * STEP, 10, COURSE);
    w.foot += abs(w.vx) * STEP / 13;
    if (ctrl.jump_pressed || ctrl.action_pressed) && w.z <= 0 && !stunned { w.vz = 62; }
    w.vz -= 150 * STEP;
    w.z = max(0.0, w.z + w.vz * STEP);
    if w.z <= 0 { w.vz = 0; }
    for i in 72 { if w.taken[i] == 0 && abs(ring_x(i) - w.x) < 5 && abs(ring_z(i) - w.z - 5) < 8 { w.taken[i] = 1; w.rings += 1; w.got = now; } }
    for &r in w.loose {
        if r.until < now { continue; }
        r.vz -= 90 * STEP;
        r.x += r.vx * STEP; r.y += r.vy * STEP; r.z += r.vz * STEP;
        if r.z < 3 { r.z = 3; r.vz = abs(r.vz) * 0.72; r.vx *= 0.9; r.vy *= 0.8; }
        // Not in the first moment, or you would catch them all at once.
        if now - w.hurt > 0.55 && abs(r.x - w.x) < 5.5 && abs(r.z - w.z - 5) < 9 { r.until = -9; w.rings += 1; w.got = now; }
    }
    if now - w.hurt > 1.8 {
        for i in 6 {
            if abs(spike_x(i, now) - w.x) < 7 && w.z < 7 {
                w.hurt = now; w.hits += 1; w.vx = -38 * w.face; w.vz = 34;
                if w.rings == 0 { w.falls += 1; w.down = now; }
                else {
                    w.spill = if scatter { min(w.rings, MOST) } else { 0 };
                    for k in w.spill {
                        // Two rings of throws, up and to both sides.
                        let a = PI * (k % 12 + 0.5) / 12;
                        let v = if k < 12 { 44.0 } else { 27.0 };
                        w.loose[k] = Loose { w.x, 2, w.z + 8, v * cos(a), (k % 5 - 2.0) * 3, v * sin(a) + 14, now + stay };
                    }
                    w.rings = 0;
                }
                break;
            }
        }
    }
    w.cam += (w.x + 14 * w.face - w.cam) * 3.4 * STEP;
}

fn pilot(t: f64) -> Input {
    // Runs, jumps over most, and is hit now and then.
    if t < 0.6 { return Input {}; }
    var hop = false;
    for i in 6 { let d = spike_x(i, t) - w.x; if d > 0 && d < 17 && !(w.hits == 0 && i == 1) && !(w.hits == 1 && i == 2) && !(w.hits == 2 && i == 4) { hop = true; } }
    for i in 72 { if w.taken[i] == 0 && ring_z(i) > 14 && ring_x(i) - w.x > 0 && ring_x(i) - w.x < 8 { hop = true; } }
    // After a hit: run back and forth through the loose ones.
    let u = t - w.hurt;
    if u > 0.45 && u < 1.9 {
        var best = 99.0; var way = 1.0;
        for r in w.loose { if r.until > t && abs(r.x - w.x) < best && r.z < 16 { best = abs(r.x - w.x); way = if r.x > w.x { 1.0 } else { -1.0 }; } }
        if best < 60 { return Input { x: way, jump: way > 0 && hop, .. }; }
    }
    return Input { x: 1, jump: hop, .. };
}

fn ring(x: f64, y: f64, z: f64, spin: f64, size: f64) {
    push3(x, y, z, spin, 0, 0, size);
    for k in 10 { let a = k * PI / 5; let b = a + PI / 5; rod3(2.5 * cos(a), 0, 2.5 * sin(a), 2.5 * cos(b), 0, 2.5 * sin(b), 1.15, "#ffc93c", METAL); }
    pop3();
}

export "rings-as-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let scatter = toggle("scatter");
    let stay = number_control("stay", 3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), scatter, stay); }
    let t = sim_time();
    let c = w.cam - 80;
    front3(t, 0, 0.3, 1.0, "#4fb4f0", "#d8f3ff", 80, 40, 25, 330);
    // Checkered soil with grass on top, hills and palms behind.
    let first = floor(c / 14);
    for i in 15 { let x = (first + i) * 14 - c; for r in 3 { shape3(CUBE, x, 50, -4 - r * 7, 14, 14, 7, if ((first + i) as i64 + r) % 2 == 0 { "#c9783c" } else { "#a85a2c" }); } shape3(BLOCK, x, 43, 0 - 1.0, 14.2, 34, 2.4, if (first + i) as i64 % 2 == 0 { "#6fd04a" } else { "#64c441" }, GRAIN); shape3(BLOCK, x, 58.4, -2, 13, 1.6, 3.6, "#7fdd58"); }
    shape3(BLOCK, 80, -30, -3, 420, 120, 3, "#58b53f", GRAIN);
    let far = floor(c * 0.4 / 46);
    for i in 7 { let k = first * 0 + far + i; let x = k * 46 - c * 0.4 - 40; let s = scenic_seed(k * 3.0 + 900); shape3(BALL, x, -62, -6, 62, 40, 50 + 36 * s, if k as i64 % 2 == 0 { "#7fd368" } else { "#8fdc6e" }, GRAIN); }
    for i in 6 { let k = floor(c * 0.8 / 34) + i; let x = k * 34 - c * 0.8 - 6; let s = scenic_seed(k * 5.0 + 300); if s < 0.45 { rod3(x, 14, 0, x + 3, 14, 27, 2.4, "#b5803f", GRAIN); for n in 7 { let a = n * 0.9; rod3(x + 3, 14, 27, x + 3 + 11 * cos(a), 14 + 11 * sin(a), 23, 2.8, "#3fae4c"); } } else if s < 0.8 { leafy3(x, 16, 0, 1.3, (s * 10) as i64 % 3); } else { for n in 3 { rod3(x + n * 4, 22, 0, x + n * 4, 22, 7, 0.8, "#3f9a3c"); shape3(BALL, x + n * 4, 22, 8, 4.4, 4.4, 4, "#ff6f9a"); shape3(BALL, x + n * 4, 23.6, 8, 2, 2, 2, "#ffe27a"); } } }
    clouds3(t, -80, 74, 5, 260);
    for i in 72 { let x = ring_x(i) - c; if w.taken[i] == 0 && x > -14 && x < 174 { ring(x, 46, ring_z(i), t * 3, 1); } }
    for r in w.loose { if r.until > t && (r.until - t > 1 || sin(t * 40) > -0.2) { ring(r.x - c, 46 + r.y, r.z, t * 9, 1); } }
    for i in 6 {
        let x = spike_x(i, t) - c;
        if x < -20 || x > 180 { continue; }
        push3(x, 46, 5, 0, 0, 0 - spike_x(i, t) / 5);
        shape3(BALL, 0, 0, 0, 9, 9, 9, "#8a4fd0", METAL);
        for k in 8 { let a = k * PI / 4; shape3(CONE, 5.4 * sin(a), 0, 5.4 * cos(a), 3.4, 3.4, 4.4, "#ffe9c4", 0, 0, 0, a); }
        shape3(CONE, 0, 5, 0, 3.4, 3.4, 4, "#ffe9c4", 0, 0, -PI / 2);
        pop3();
        for k in 2 { shape3(BALL, x - 1.6 + k * 3.2, 50.4, 6, 2.4, 1.4, 2.8, "#ffffff"); shape3(BALL, x - 1.8 + k * 3.2, 51, 5.8, 1.1, 0.7, 1.4, "#22264a"); }
    }
    // The hero blinks while nothing can hurt it.
    let since = t - w.hurt;
    if since > 1.8 || since < 0.45 || sin(t * 42) > -0.1 {
        var p = Pose {};
        p.phase = w.foot; p.stride = min(1.0, abs(w.vx) / 30); p.lean = 0.25 * min(1.0, abs(w.vx) / 46);
        if w.z > 0.2 { p.air = 1; }
        push3(w.x - c, 46, w.z, if w.face > 0 { 0.35 } else { PI - 0.35 }, 0, if t - w.down < 1.6 { PI / 2 * min(1.0, (t - w.down) * 4) } else if since < 0.45 { -0.5 } else { 0.0 }, 1.25);
        traveller3(p, if w.rings > 0 { "#2f7bff" } else { "#ff5d6c" }, "#ffffff", "#2b2230");
        pop3();
    }
    if since < 0.5 { burst3(w.x - c, 48, w.z + 8, since / 0.5, 18, "#ffffff", 12); }
    finish_front3();
    counter("RINGS", w.rings, 4, 3, 34, if w.rings > 0 { "#ffe27a" } else if sin(t * 10) > 0 { "#ff5d6c" } else { "#ffb0b8" });
    counter("HITS", w.hits, 42, 3, 28);
    counter("FALLS", w.falls, 124, 3, 32, if w.falls > 0 { "#ff8d98" } else { "#7df7a8" });
    if since < 1.8 && w.spill > 0 && w.hits > 0 { plate("PICK THEM UP", 60, 14, 44, "#ffe27a"); }
}
