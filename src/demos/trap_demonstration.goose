namespace trap_demonstration_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// Let somebody else find the trap. A wind-up toy runs a few steps ahead and steps on the plate
// first, so the player learns what the plate does and how fast it is, and pays nothing.

let LOOP = 15.0;
let SIZE = 1.15;
let WALK = 30.0;
let LANE = 54.0;
let TRAPS = [62.0, 112.0];
let HALF = 9.0;          // half the width of a crusher
let TOP = 44.0;          // how high it hangs

struct World {
    x: f64 = 22, face: f64 = 0, phase: f64 = 0, moving: f64 = 0,
    toy: f64 = 52, toy_flat: f64 = -1,
    drop: f64[2] = [-9.0; 2],    // when each crusher was set off
    flat: f64 = -9,              // when the hero was squashed
    lost: i64 = 0,
    knows: bool = false,         // has seen what a plate does
    plan: i64 = 0,
    out: f64 = -9,
}
var w = World {};

// The height of the bottom of a crusher: a shake, a fast drop, a rest, and a slow way back up.
fn crusher(i: i64) -> f64 {
    let t = sim_time() - w.drop[i];
    if t < 0.24 { return TOP; }
    if t < 0.36 { let u = (t - 0.24) / 0.12; return TOP * (1 - u * u); }
    if t < 1.05 { return 0; }
    if t < 2.45 { return TOP * smoothly(1.05, 2.45, t); }
    return TOP;
}

// Nobody playing. Before anyone has been hit, a plate is only a floor tile. After that: touch the
// edge, step back, let it fall, and run while it climbs.
fn replay() -> Input {
    let now = sim_time();
    if now - w.flat < 1.6 || now < 0.5 { return Input {}; }
    if !w.knows { return Input { x: if w.toy_flat < 0 && w.toy - w.x < 24 && w.toy > w.x { 0.6 } else { 1.0 } }; }
    if w.toy_flat >= 0 && now - w.toy_flat < 1.2 && w.lost == 0 { return Input {}; }
    for i in 2 {
        let edge = TRAPS[i] - HALF;
        if w.x > TRAPS[i] + HALF { continue; }
        let t = now - w.drop[i];
        if w.x > edge + 1.5 { return Input { x: if t < 0.24 && w.x < TRAPS[i] { -1.0 } else { 1.0 } }; }
        if t > 2.45 { return Input { x: 1.0 }; }
        if t < 1.72 { return Input { x: if w.x > edge - 6 { -1.0 } else { 0.0 } }; }
        return Input { x: 1.0 };
    }
    return Input { x: 1.0 };
}

fn step(ctrl: Pad, demo: bool, ahead: f64) {
    let now = sim_time();
    let squashed = now - w.flat < 1.6;
    if w.flat > 0 && now - w.flat > 1.5 && now - w.flat < 1.5 + STEP * 1.5 { w.x = 22; }
    var vx = if squashed { 0.0 } else { ctrl.x * WALK };
    let next = w.x + vx * STEP;
    // A crusher on the floor is a wall.
    for i in 2 {
        if crusher(i) < 17 && abs(next - TRAPS[i]) < HALF + 3 && abs(w.x - TRAPS[i]) >= HALF + 2 { vx = 0; }
    }
    w.x = clamp(w.x + vx * STEP, 18, 138);
    w.moving = approach(w.moving, if abs(vx) > 1 { 1.0 } else { 0.0 }, STEP * 8);
    w.phase += abs(vx) * STEP / (STEP_LEN * SIZE);
    if vx > 1 { w.face = settle(w.face, 0, 12, STEP); }
    if vx < -1 { w.face = settle(w.face, PI, 12, STEP); }

    // The toy keeps a few steps ahead of the hero until it meets the first plate.
    if demo && w.toy_flat < 0 { w.toy = max(w.toy, min(w.x + ahead, w.toy + 34 * STEP)); }
    for i in 2 {
        let ready = now - w.drop[i] > 2.45;
        let hero_on = !squashed && abs(w.x - TRAPS[i]) < HALF - 1;
        let toy_on = demo && w.toy_flat < 0 && abs(w.toy - TRAPS[i]) < HALF - 5;
        if ready && (hero_on || toy_on) { w.drop[i] = now; }
        if crusher(i) < 13 * SIZE && now - w.drop[i] < 0.5 {
            if !squashed && abs(w.x - TRAPS[i]) < HALF + 1 { w.flat = now; w.lost += 1; w.knows = true; }
        }
        if crusher(i) < 7 && now - w.drop[i] < 0.5 && demo && w.toy_flat < 0 && abs(w.toy - TRAPS[i]) < HALF { w.toy_flat = now; w.knows = true; }
    }
}

// ---- the crypt ----

fn crypt(t: f64) {
    for i in 16 {
        for j in 4 {
            let u = scenic_seed((i * 7 + j * 3) as f64);
            let x = -10 + i * 12.0;
            shape3(ROUND, x, 36 + j * 12.0, -2, 11.5, 11.5, 4, if u < 0.4 { "#5f8f92" } else if u < 0.75 { "#6b9c9a" } else { "#548085" }, GRAIN);
        }
    }
    shape3(BLOCK, 80, 60, -7, 320, 80, 6, "#2f5560");
    for r in 7 {
        for i in 14 {
            let u = scenic_seed((r * 13 + i * 5) as f64);
            let x = -12 + i * 15.0 + (if r % 2 == 0 { 0.0 } else { 7.5 });
            shape3(ROUND, x, 24 + u, 4 + r * 9.6, 14.5, 8, 9.2, if u < 0.35 { "#3f7480" } else if u < 0.7 { "#4a828b" } else { "#386874" }, GRAIN);
        }
    }
    for i in 4 {
        // Pillars, each with a bowl of green fire.
        let x = 14 + i * 49.0 - (if i == 3 { 14.0 } else { 0.0 }) - (if i == 0 { 8.0 } else { 0.0 });
        shape3(ROUND, x, 31, 2, 13, 11, 6, "#8fc0b4", GRAIN);
        shape3(HEX, x, 31, 30, 9, 9, 56, "#7fb0a8", GRAIN);
        for k in 3 { shape3(HEX, x, 31, 14 + k * 16, 10.6, 10.6, 2, "#e8c35a", METAL); }
        shape3(CONE, x, 39.6, 23, 6, 6, 6, "#e8c35a", METAL, 0, PI);
        for k in 4 {
            let h = 6 + 2 * sin(t * 9 + k * 2 + i);
            shape3(CONE, x - 1.5 + k, 39.6, 25 + h / 2, 2.6, 2.6, h, if k % 2 == 0 { "#8affc0" } else { "#d8ffb0" }, NEON, 0, 0, 0.12 * sin(t * 6 + k));
        }
        front_light(x, 46, 28, 36);
    }
    // The way out: a warm doorway on the right.
    shape3(ROUND, 152, 30, 18, 22, 8, 40, "#8fc0b4", GRAIN);
    shape3(BLOCK, 152, 34.4, 15, 14, 1, 30, "#ffd58a", NEON);
    for k in 5 { shape3(BLOCK, 152, 34.4 + k * 4, 0.2, 14, 3, 0.3, "#ffe9b8", NEON); }
}

// A carved stone face on a chain. It frowns harder when it is about to drop.
fn crusher3(i: i64, t: f64) {
    let since = sim_time() - w.drop[i];
    let shake = if since < 0.24 { 0.7 * sin(since * 90) } else { 0.0 };
    let z = crusher(i);
    let x = TRAPS[i] + shake;
    for k in 7 { shape3(ROUND, x, LANE - 2, z + 24 + k * 5, 2.2, 1.2, 4, if k % 2 == 0 { "#e8c35a" } else { "#b8923c" }, METAL, if k % 2 == 0 { 0.0 } else { PI / 2 }); }
    push3(x, LANE, z);
    shape3(ROUND, 0, 0, 11, HALF * 2, 20, 21, "#a9b6c4", GRAIN);
    shape3(ROUND, 0, 0, 1.6, HALF * 2 + 1.4, 21.4, 3.4, "#7f8ea0", GRAIN);
    shape3(ROUND, 0, 0, 20.6, HALF * 2 + 1.4, 21.4, 3, "#7f8ea0", GRAIN);
    let hot = since < 1.05;
    for s in 2 {
        let q = s * 2 - 1.0;
        shape3(BALL, q * 4, 10.2, 13, 4.4, 1.6, 3.6, if hot { "#ff5a3c" } else { "#ffd25a" }, NEON);
        shape3(ROUND, q * 4, 10.8, 15.8, 6.4, 2, 1.8, "#7f8ea0", GRAIN, 0, 0, q * (if hot { -0.45 } else { -0.2 }));
    }
    shape3(ROUND, 0, 10.6, 10.4, 2.6, 3, 4.6, "#8f9db0", GRAIN);
    for k in 5 { shape3(ROUND, -5.2 + k * 2.6, 10.3, 5.8, 2.2, 1.6, 3.4, "#f2f0e2"); }
    pop3();
    // The plate goes down when something stands on it.
    let down = since < 2.45;
    shape3(ROUND, TRAPS[i], LANE, if down { -0.5 } else { 0.5 }, HALF * 2 - 1, 19, 2, if down { "#c9843c" } else { "#e8b04c" }, METAL);
    shape3(ROUND, TRAPS[i], LANE, if down { 0.6 } else { 1.6 }, HALF * 2 - 7, 11, 0.5, "#a86a30", METAL);
    if since > 0.34 && since < 0.9 {
        // Dust rolls out from under it.
        let u = (since - 0.34) / 0.56;
        for k in 16 {
            let a = k * PI / 8;
            shape3(BALL, TRAPS[i] + (11 + 15 * u) * cos(a), LANE + (11 + 9 * u) * sin(a), 2 + 3 * u, 6 * (1 - u), 6 * (1 - u), 5 * (1 - u), "#dfeee6");
        }
    }
}

fn toy3(t: f64) {
    let since = sim_time() - w.toy_flat;
    if w.toy_flat >= 0 {
        // What is left of it: a tin pancake, a spring and a key.
        push3(TRAPS[0] + 1, LANE + 1, 1.9);
        shape3(DRUM, 0, 0, 0, 13, 11, 0.7, "#ff7a4d", METAL);
        for s in 2 { shape3(DRUM, 2.6, (s * 2 - 1.0) * 2.4, 0.5, 2.6, 2.6, 0.4, "#ffffff"); shape3(DRUM, 2.9, (s * 2 - 1.0) * 2.4, 0.8, 1.1, 1.1, 0.3, INK); }
        let hop = if since > 0.8 && since < 3 { abs(sin((since - 0.8) * 6)) * 9 * (1 - (since - 0.8) / 2.2) } else { 0.0 };
        for k in 6 { hoop_bit(-6 - 0.3 * k, 6, 0.6 + k * (0.9 + hop * 0.12)); }
        pop3();
        return;
    }
    push3(w.toy, LANE + 1, 0.4 * abs(sin(t * 16)), 0, 0.09 * sin(t * 16), 0);
    shape3(BALL, 0, 0, 4.6, 9, 7.6, 7.4, "#ff7a4d", METAL);
    shape3(BALL, -0.4, 0, 5.4, 7, 8, 6, "#ffc53d", METAL);
    for s in 2 {
        let q = s * 2 - 1.0;
        shape3(DRUM, 1.8, q * 3.6, 1.6, 3.2, 3.2, 1.2, "#3a4a63", METAL, 0, PI / 2);
        shape3(DRUM, -2, q * 3.6, 1.6, 3.2, 3.2, 1.2, "#3a4a63", METAL, 0, PI / 2);
        shape3(BALL, 3.6, q * 1.7, 6, 1.8, 2.4, 2.8, "#ffffff");
        shape3(BALL, 4.4, q * 1.6, 6, 0.8, 1.2, 1.5, INK);
    }
    // The key in its back turns as it runs.
    push3(-4.8, 0, 5.4, 0, t * 6);
    rod3(0, 0, 0, -2.4, 0, 0, 0.4, "#dfe6f2", METAL);
    for s in 2 { shape3(BALL, -3, (s * 2 - 1.0) * 1.6, 0, 1, 2.8, 2.2, "#dfe6f2", METAL); }
    pop3();
    pop3();
}
fn hoop_bit(x: f64, y: f64, z: f64) { shape3(DRUM, x, y, z, 2.6, 2.6, 0.4, "#dfe6f2", METAL, 0, 0.3); }

export "trap-demonstration" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let demo = toggle("demo");
    let stays = toggle("stays");
    let ahead = number_control("ahead", 30);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; w.toy = 22 + ahead; }
    for i in steps { step(tick(replay()), demo, ahead); }
    let now = sim_time();

    // A landing shakes the whole room.
    var quake = 0.0;
    for i in 2 { let s = now - w.drop[i] - 0.36; if s > 0 && s < 0.35 { quake = (0.35 - s) * 5 * sin(s * 70); } }
    front3(time, 0.12, 0.42, 1.18, "#123a44", "#1f5a5c", 80, 52, 21 + quake, 360);
    crypt(time);
    for i in 2 { crusher3(i, time); }
    if demo && (stays || w.toy_flat < 0 || now - w.toy_flat < 1.2) { toy3(time); }

    let since = now - w.flat;
    let watching = w.toy_flat >= 0 && now - w.toy_flat < 1.0;
    var p = Pose {};
    p.phase = w.phase;
    p.stride = w.moving;
    p.lean = 0.1 * w.moving - (if watching { 0.22 } else { 0.0 });
    p.sink = if watching { 0.7 } else { 0.0 };
    // Both hands go up when the toy is hit.
    p.left = if watching { 1.0 } else { 0.0 }; p.right = p.left;
    p.lx = 2; p.ly = -3; p.lz = 7.6; p.rx = 2; p.ry = 3; p.rz = 7.6;
    p.blink = if since < 1.6 || time % 3.1 < 0.1 { 1.0 } else { 0.0 };
    if since < 1.5 {
        // Flat as a coin, then back at the door.
        push3(w.x, LANE + 1, 1.8, 0.3);
        shape3(DRUM, 0, 0, 0, 17, 13, 0.8, "#7c5bd0");
        shape3(DRUM, 5.5, 0, 0.6, 10, 10, 0.8, "#f2b58c"); shape3(DRUM, 8, 0, 0.9, 6, 9.6, 0.8, "#4a2f28");
        for s in 2 { shape3(DRUM, 4.4, (s * 2 - 1.0) * 2.2, 1.2, 2, 1.5, 0.5, INK); shape3(ROUND, -9, (s * 2 - 1.0) * 2.6, 0.2, 6, 3, 0.9, "#6b3f2e"); shape3(ROUND, 0, (s * 2 - 1.0) * 8, 0.2, 3, 5, 0.9, "#7c5bd0"); }
        pop3();
    } else {
        push3(w.x, LANE + 1, 0, w.face + (if w.face < 1.5 { 0.45 } else { -0.45 }), 0, 0, SIZE);
        traveller3(p, "#7c5bd0", "#ffd23c", "#4a2f28");
        pop3();
    }
    finish_front3();

    // Tally of squashed heroes, as small flat figures.
    for i in min(w.lost, 8) {
        ell(8 + i * 8.0, 8, 3, 3, "#f2b58c"); rect(5 + i * 8.0, 10, 6, 1.2, "#7c5bd0");
        line_w(6.6 + i * 8.0, 7, 7.6 + i * 8.0, 8, INK, 0.5); line_w(8.6 + i * 8.0, 8, 9.6 + i * 8.0, 7, INK, 0.5);
    }
}
