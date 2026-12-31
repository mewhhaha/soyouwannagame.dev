namespace hold_the_giant_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The hero's place is stored on the giant, not in the world. The giant walks and shakes, and the
// hero comes along for free. Holding on while it shakes costs grip, and grip runs out.

let LOOP = 30.0;
let HIGH = 66.0;         // from the heel to the crown

struct World { up: f64 = 2, side: f64 = 0, grip: f64 = 1, hold: bool = true, fall: f64 = -9, fx: f64 = 0, fz: f64 = 0, vz: f64 = 0, climbs: f64 = 0, hits: i64 = 0, hit: f64 = -9, falls: i64 = 0, shake: f64 = 0, wx: f64 = 80, wz: f64 = 0, moving: bool = false, won: f64 = -9 }
var w = World {};

// The giant's pose: where a point of its back is in the world, and how far it leans.
fn lean(t: f64) -> f64 { return 0.07 * sin(t * 1.3) + w.shake * 0.2 * sin(t * 13); }
fn spot(up: f64, side: f64, t: f64) -> f64, f64 {
    let a = lean(t);
    let bend = a * (0.4 + up / HIGH);
    return 80 + 5 * sin(t * 0.65) + up * sin(bend) + side * cos(bend), 4 + 1.6 * abs(sin(t * 1.3)) + up * cos(bend) - side * sin(bend);
}
fn wide_at(up: f64) -> f64 { return if up < 21 { 5.0 } else if up < 48 { 13.0 } else { 7.0 }; }
fn ledge(up: f64) -> bool { return abs(up - 23) < 2.6 || abs(up - 46) < 2.6; }

fn step(ctrl: Pad, cost: f64, rough: f64, stored: bool) {
    let now = sim_time();
    // Four seconds of calm, two seconds of shaking.
    let beat = now % 6.0;
    let want = if beat > 4 && w.fall < 0 { rough / 100 } else { 0.0 };
    w.shake += (want - w.shake) * 8 * STEP;
    if w.won > 0 && now - w.won > 2.4 { let h = w.hits; let f = w.falls; w = World { hits: h, falls: f, .. }; }
    if w.fall > 0 {
        w.vz -= 90 * STEP; w.fz += w.vz * STEP;
        if w.fz < 0 { w.fz = 0; }
        if now - w.fall > 1.7 { let h = w.hits; let f = w.falls; w = World { hits: h, falls: f, .. }; }
        return;
    }
    w.hold = ctrl.action || ctrl.jump;
    let rest = ledge(w.up) && !w.hold;
    // On fur you climb. Stuck in a shake you can only hold.
    let calm = w.shake < 0.15;
    w.moving = calm && (ctrl.y != 0 || ctrl.x != 0);
    if calm {
        w.up = clamp(w.up - ctrl.y * 9.5 * STEP, 0, HIGH - 6);
        w.side = clamp(w.side + ctrl.x * 9 * STEP, -wide_at(w.up), wide_at(w.up));
        if w.moving { w.climbs += STEP * 1.6; }
    }
    if rest && calm { w.grip = min(1.0, w.grip + 0.7 * STEP); }
    else { w.grip -= cost / 100 * (if w.shake > 0.3 { if w.hold { 1.0 } else { 0.0 } } else if ledge(w.up) { 0.0 } else { 0.35 }) * STEP; }
    if w.up > HIGH - 9 && calm && ctrl.action_pressed && w.won < 0 { w.hits += 1; w.hit = now; w.won = now; }
    let x, z = spot(w.up, w.side, now);
    // Without the giant's own coordinates, the hero stays behind in the world.
    if stored { w.wx = x; w.wz = z; }
    else { if w.moving { w.wx += ctrl.x * 9 * STEP; w.wz -= ctrl.y * 9.5 * STEP; } }
    let lost = !stored && hypot(w.wx - x, w.wz - z) > 6.5;
    if w.grip <= 0 || (w.shake > 0.5 && !w.hold && w.up > 5) || lost { w.fall = now; w.fx = w.wx; w.fz = w.wz; w.vz = 0; w.falls += 1; }
}

fn pilot(t: f64) -> Input {
    let beat = t % 6.0;
    if w.won > 0 { return Input {}; }
    if beat > 3.9 || w.shake > 0.1 { return Input { action: true }; }
    if w.up > HIGH - 7.5 { return Input { action: (t % 0.4) < 0.2 }; }
    // Rest on a ledge until the grip is back.
    if ledge(w.up) && w.grip < 0.97 { return Input {}; }
    return Input { x: if w.up > 20 && w.up < 30 { 0.5 } else if w.up > 48 && w.side > 0.4 { -1.0 } else { 0.0 }, y: -1, .. };
}

export "hold-the-giant" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cost = number_control("cost", 30);
    let rough = number_control("rough", 80);
    let stored = toggle("stored");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; let x, z = spot(2, 0, 0); w.wx = x; w.wz = z; }
    for i in steps { step(tick(pilot(sim_time())), cost, rough, stored); }
    let t = sim_time();
    front3(t, 0, 0.13, 1.0, "#8fb4c8", "#f2e6c4", 80, 40, 38, 380);
    // A misty plain that rolls by as the giant walks.
    let c = t * 8;
    shape3(BLOCK, 80, 0, -6, 800, 500, 12, "#a8b878", GRAIN);
    for i in 7 { let x = -40 + i * 42.0; let s = scenic_seed(i + 50.0); shape3(PEAK, x, -110, 16 + 14 * s, 88, 40, 64 + 40 * s, if i % 2 == 0 { "#b4c4c4" } else { "#c0cecc" }, GRAIN); }
    for i in 5 { let x = (i * 47.0 - c * 0.5 + 1000) % 235 - 40; shape3(BLOCK, x, -40, 10, 12, 12, 24, "#d8d0b8", GRAIN); shape3(BLOCK, x, -40, 23, 15, 15, 3, "#e4dcc8", GRAIN); if i % 2 == 0 { shape3(BLOCK, x + 13, -40, 25, 34, 10, 4, "#e4dcc8", GRAIN); shape3(BLOCK, x + 25, -40, 10, 10, 12, 24, "#d8d0b8", GRAIN); } }
    for i in 24 { let x = (i * 9.7 - c + 2000) % 233 - 36; let y = 20 + 60 * scenic_seed(i * 2.0); if abs(y - 40) < 9 { continue; } for k in 3 { rod3(x + k * 1.4, y, 0, x + k * 2 - 1, y, 5 + k, 0.9, if i % 2 == 0 { "#8fa35a" } else { "#c2b86a" }); } }
    // The giant's back: legs, body, head, all bent by one lean.
    let a = lean(t);
    push3(80 + 5 * sin(t * 0.65), 40, 4 + 1.6 * abs(sin(t * 1.3)));
    let stride = sin(t * 1.3);
    for k in 2 { let m = k * 2 - 1.0; let lift = max(0.0, m * stride) * 3; shape3(ROUND, m * 8, 0, 9 + lift, 11, 13, 22, "#7a6a58", GRAIN); shape3(BLOCK, m * 8.4, 1, -1.6 + lift, 13, 17, 6, "#b8b0a0", GRAIN); for i in 5 { shape3(BALL, m * 8 + (i - 2) * 2.0, 6.6, 4 + lift + (i * 7 % 13), 4.6, 2.4, 6, if i % 2 == 0 { "#6a5a48" } else { "#8a7860" }, GRAIN); } }
    push3(0, 0, 20, 0, 0, a * 0.8);
    // Fur in rows, stone plates at the hips and shoulders. The plates are the ledges.
    shape3(BALL, 0, -3, 14, 36, 24, 38, "#6f5f4e", GRAIN);
    for r in 7 { for i in 8 { let z = 2 + r * 3.9; let x = (i - 3.5) * 3.9 + (r % 2) * 1.6; let e = 1 - (x / 19) * (x / 19) - ((z - 14) / 22) * ((z - 14) / 22); if e < 0.02 { continue; } shape3(BALL, x + 0.4 * sin(t * 2 + r), -3 + 11.4 * sqrt(e), z, 5, 3, 7, if (i + r) % 3 == 0 { "#8f7c62" } else if (i + r) % 3 == 1 { "#7d6b55" } else { "#6a5a48" }, GRAIN, 0, -0.3); } }
    shape3(BLOCK, 0, 6, 3, 31, 11, 3.2, "#cfc7b4", GRAIN); shape3(BLOCK, 0, 6, 1.2, 27, 10, 1.4, "#a8a08e", GRAIN);
    shape3(BLOCK, 0, 5, 26, 37, 13, 3.2, "#cfc7b4", GRAIN); shape3(BLOCK, 0, 5, 24.2, 33, 11, 1.4, "#a8a08e", GRAIN);
    for k in 2 { let m = k * 2 - 1.0; let sw = m * 4 * stride; rod3(m * 19, 0, 25, m * 24, 3, 11 + sw * 0.4, 9, "#6f5f4e", GRAIN); rod3(m * 24, 3, 11 + sw * 0.4, m * 22, 7, -4 + sw, 8, "#7d6b55", GRAIN); shape3(ROCK, m * 22, 7, -7 + sw, 10, 9, 9, "#b8b0a0", GRAIN); shape3(BALL, m * 19, 0, 26, 14, 14, 12, "#b8b0a0", GRAIN); }
    push3(0, 0, 28, 0, 0, a * 0.6);
    shape3(BALL, 0, 0, 8, 19, 17, 19, "#6f5f4e", GRAIN); shape3(DRUM, 0, -1, 14.6, 17, 15, 4, "#cfc7b4", GRAIN);
    for i in 7 { shape3(BALL, (i - 3) * 2.6, 7, 6 + (i % 2) * 3, 4, 3, 8, if i % 2 == 0 { "#8f7c62" } else { "#7d6b55" }, GRAIN); }
    for k in 2 { let m = k * 2 - 1.0; rod3(m * 7, -1, 15, m * 13, -1, 21, 3, "#e4dcc8", GRAIN); rod3(m * 13, -1, 21, m * 12, -1, 27, 2, "#e4dcc8", GRAIN); }
    // The mark to strike.
    let glow = 0.7 + 0.3 * sin(t * 4);
    push3(0, 9.2, 10, 0, -PI / 2); ring3(0, 0, 0, 3.4 * glow + 1, 0.8, "#8ff7ff"); shape3(GEM, 0, 0, 0, 4, 4, 1.4, "#c8fbff", NEON); pop3();
    if t - w.hit < 1.4 { for k in 14 { let u = (t - w.hit) / 1.4; let b = k * 0.45; shape3(BALL, 14 * u * cos(b), 11 + 8 * u, 10 + 20 * u * sin(b) - 16 * u * u, 2.4 * (1 - u), 2.4 * (1 - u), 2.4 * (1 - u), "#8ff7ff", NEON); } }
    pop3();
    pop3();
    pop3();
    // The hero hangs on, facing the fur.
    let falls = w.fall > 0;
    var p = Pose {};
    let ax = if falls { w.fx } else { w.wx };
    let az = if falls { w.fz } else { w.wz };
    let hold = w.shake > 0.2 && !falls;
    if falls { p.air = 1; p.left = 1; p.right = 1; p.lx = 0; p.ly = -5; p.lz = 11; p.rx = 0; p.ry = 5; p.rz = 11; }
    else { let k = w.climbs * 2 * PI; p.left = 1; p.right = 1; p.lx = 3; p.ly = -2.2; p.lz = 10 + 1.8 * sin(k); p.rx = 3; p.ry = 2.2; p.rz = 10 - 1.8 * sin(k); if ledge(w.up) && !w.hold && !w.moving { p.left = 0; p.right = 0; } }
    let deep = if w.up < 21 { 51.0 } else if w.up < 48 { 55.6 } else { 53.0 };
    push3(ax, deep, az, -PI / 2, if hold { -0.25 - 0.4 * sin(t * 13) } else { 0.0 }, if falls && w.fz <= 0 { PI / 2 } else { 0.0 }, 0.8);
    traveller3(p, if falls { "#c9d2e6" } else { "#ff4b3c" }, "#fff0d6", "#2b2230");
    pop3();
    if w.shake > 0.25 { for k in 8 { let u = (t * 1.4 + k / 8.0) % 1; shape3(ROCK, 80 + 34 * cos(k * 2.4) * (0.7 + 0.5 * u), 50, 52 - 48 * u * u, 2.4, 2.4, 2.4, "#cfc7b4", GRAIN, k); } }
    for k in 5 { shape3(BALL, -10 + k * 45.0, 84, -9, 80, 20, 16, "#dfe2cc"); }
    finish_front3();
    gauge("GRIP", w.grip, 4, 3, 46, if w.grip > 0.5 { "#7df7a8" } else if w.grip > 0.25 { "#ffe27a" } else { "#ff5d6c" });
    counter("STRUCK", w.hits, 54, 3, 34, "#8fe8ff");
    counter("FALLS", w.falls, 124, 3, 32, if w.falls > 0 { "#ff8d98" } else { "#7df7a8" });
    if w.shake > 0.25 { plate("HOLD ON", 62, 14, 36, "#ff8d98"); } else if ledge(w.up) && !falls && w.grip < 0.97 { plate("RESTING", 62, 14, 36, "#7df7a8"); }
}
