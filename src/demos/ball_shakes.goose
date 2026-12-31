namespace ball_shakes_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The catch is decided the moment the ball lands: four dice rolls, and all four must succeed. The
// ball then shakes once for each success before the first miss, so you see how close it was.

let LOOP = 30.0;

struct World { phase: i64 = 0, began: f64 = 0, shakes: i64 = 0, rolls: bool[4] = [false; 4], throws: i64 = 0, caught: i64 = 0, seed: i64 = 40, near: i64 = 0, now_near: bool = false, last: f64 = -9 }
var w = World {};

// The whole chance to catch, from the health left and the strength of the ball.
fn chance(life: f64, ball: f64) -> f64 { return clamp((1 - life / 100 * 2 / 3) * 0.32 * ball, 0, 1); }

fn step(ctrl: Pad, life: f64, ball: f64, honest: bool) {
    let u = sim_time() - w.began;
    if w.phase == 0 && u > 0.5 && (ctrl.action_pressed || ctrl.jump_pressed) { w.phase = 1; w.began = sim_time(); w.throws += 1; }
    else if w.phase == 1 && u > 0.75 {
        // Four equal checks that together make the chance: each is its fourth root.
        let one = pow(chance(life, ball), 0.25);
        w.shakes = 0;
        var whole = true;
        for i in 4 { w.rolls[i] = roll_dice(w.seed) < one; if !w.rolls[i] { whole = false; } if whole { w.shakes += 1; } }
        if !honest { w.shakes = if whole { 4 } else { 0 }; }
        w.phase = 2; w.began = sim_time();
    }
    else if w.phase == 2 && u > 1.0 + min(w.shakes, 3) * 0.85 { w.phase = if w.shakes == 4 { 3 } else { 4 }; w.began = sim_time(); if w.shakes == 4 { w.caught += 1; } if w.shakes == 3 { w.near += 1; } }
    else if w.phase > 2 && u > 1.5 { w.phase = 0; w.began = sim_time(); }
}
fn pilot(t: f64) -> Input { return Input { action: w.phase == 0 && t - w.began > 0.8 }; }

fn orb(x: f64, y: f64, z: f64, tilt: f64, spin: f64, open: f64, done: bool) {
    push3(x, y, z, 0, spin, tilt, 1.35);
    shape3(BALL, 0, 0, -0.2, 8, 8, 7.8, "#fff4dc", METAL);
    push3(0, -3 * open, 0.4 + 1.4 * open, 0, -1.2 * open); shape3(BALL, 0, 0, 0.6, 8.3, 8.3, 7.6, if done { "#ffb020" } else { "#22a6b8" }, METAL); pop3();
    shape3(DRUM, 0, 0, 0, 8.7, 8.7, 0.9, "#2b2f4e");
    shape3(BALL, 0, 4, 0, 2.8, 1.4, 2.8, "#ffffff"); shape3(BALL, 0, 4.6, 0, 1.5, 0.8, 1.5, if done { "#ff5d8a" } else { "#ffe27a" }, NEON);
    pop3();
}

export "ball-shakes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let life = number_control("life", 40);
    let ball = number_control("ball", 1.5);
    let honest = toggle("shakes");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), life, ball, honest); }
    let t = sim_time();
    let u = t - w.began;
    front3(t, 0, 0.44, 1.0, "#6cc4f0", "#e4f8d8", 80, 46, 20, 320);
    // A clearing with tall grass and trees.
    shape3(BLOCK, 80, 0, -5, 700, 420, 8, "#7ccf55", GRAIN);
    shape3(DRUM, 104, 46, -0.9, 74, 38, 0.7, "#a5e06f", GRAIN); shape3(DRUM, 38, 66, -0.9, 48, 27, 0.8, "#a5e06f", GRAIN);
    for i in 22 { let x = -44 + i * 12.0; leafy3(x, -36 - 12 * scenic_seed(i * 3.0), -1, 1.9 + 0.5 * scenic_seed(i + 4.0), i % 4 / 3); }
    for i in 16 { let x = -24 + i * 14.0; if i % 2 == 0 { pine3(x, -16 - 7 * scenic_seed(i * 2.0), -1, 1.25); } else { leafy3(x, -14, -1, 1.1, 1 + i % 2); } }
    for i in 40 { let x = -4 + 168 * scenic_seed(i * 5.0); let y = 6 + 86 * scenic_seed(i * 5.0 + 1); if hypot((x - 104) / 38, (y - 46) / 20) < 1 || hypot((x - 38) / 25, (y - 66) / 15) < 1 { continue; } for k in 4 { let a = k * 1.7 + i; rod3(x + 1.4 * cos(a), y + sin(a), -0.6, x + 2.6 * cos(a) + sin(t * 2 + i), y + 2 * sin(a), 5.4, 1, if k % 2 == 0 { "#3f9f44" } else { "#55b84c" }); } if i % 4 == 0 { shape3(BALL, x + 3, y + 2, 2, 2.6, 2.6, 2.2, ["#ffffff", "#ff8ab0", "#ffd24a"][i % 3]); } }
    // The creature: a round fox with a leaf on its head. It shrinks into the ball.
    let ox = 104.0; let oy = 46.0;
    var size = 1.0;
    if w.phase == 1 { size = 1; } else if w.phase == 2 { size = max(0.0, 1 - u * 3.5); } else if w.phase == 3 { size = 0; } else if w.phase == 4 { size = min(1.0, u * 4); }
    if size > 0.02 {
        let hop = if w.phase == 0 { 2.4 * abs(sin(t * 3.4)) } else if w.phase == 4 { 6 * abs(sin(u * 6)) * max(0.0, 1 - u) } else { 0.0 };
        push3(ox, oy, 0.2 + hop, PI / 2 + 0.55, 0, 0, 1.6 * size);
        shape3(BALL, 0, 0, 6, 11, 11, 10.4, "#ff9a4d"); shape3(BALL, 2.2, 0, 5, 8.6, 8.6, 7.6, "#fff0d6");
        for k in 2 { let m = k * 2 - 1.0; shape3(CONE, 0, m * 3.8, 12.4, 4.2, 4.2, 6.4, "#ff9a4d", 0, 0, 0, 0); shape3(CONE, 0.9, m * 3.8, 12, 2.4, 2.4, 4.4, "#ffd0b0"); shape3(BALL, 4.7, m * 2.3, 7.4, 1.8, 2, 2.9, "#22264a"); shape3(BALL, 5.6, m * 2.0, 8.1, 0.7, 0.7, 0.9, "#ffffff"); shape3(BALL, 4.4, m * 4, 5.4, 1.4, 2, 1.2, "#ff8a8a"); shape3(BALL, 1.4, m * 3.4, 0.9, 4.4, 3, 2, "#c9582c"); }
        shape3(BALL, 5.8, 0, 6, 1.3, 1.6, 1.1, "#5a2c20");
        rod3(0, 0, 11, 0, 0, 14.4, 0.6, "#3f8f3c"); shape3(BALL, 1, 0, 15.2, 5, 2.6, 1.2, "#6fd04a");
        push3(-5, 0, 4, 0, 0.3 * sin(t * 5)); shape3(BALL, -3, 0, 3, 6, 5, 8, "#ff9a4d", 0, 0, 0, -0.5); shape3(BALL, -4.6, 0, 6, 3.6, 3.4, 4, "#fff0d6"); pop3();
        pop3();
        // Its health, on a bar over its head.
        if w.phase == 0 { shape3(BLOCK, ox, oy, 33, 27, 1.4, 3.6, "#22264a"); shape3(BLOCK, ox - 12.4 * (1 - life / 100), oy + 0.8, 33, max(0.6, 24.8 * life / 100), 1.4, 2.2, if life > 50 { "#5fe07f" } else if life > 20 { "#ffc93c" } else { "#ff5d6c" }, NEON); }
    }
    // The thrower.
    var p = Pose {};
    let arm = if w.phase == 1 { smoothly(0, 0.22, u) } else { 0.0 };
    p.right = if w.phase < 2 { 1.0 } else { 0.0 };
    p.rx = -2 + 7 * arm; p.ry = 3; p.rz = 9.4 - 2.6 * arm; p.lean = 0.25 * arm;
    if w.phase == 3 { p.left = 1; p.right = 1; p.lx = 0.5; p.ly = -4.4; p.lz = 10; p.rx = 0.5; p.ry = 4.4; p.rz = 10; }
    push3(38, 66, (if w.phase == 3 { 4 * abs(sin(u * 7)) } else { 0.0 }), -0.45, 0, 0, 1.8);
    traveller3(p, "#ff4b5c", "#ffd24a", "#2b2230");
    pop3();
    if w.phase == 1 { let v = clamp((u - 0.16) / 0.55, 0, 1); orb(42 + (ox - 42) * v, 70 + (oy + 4 - 70) * v, 17 + 30 * v * (1 - v) * 2 - 4 * v, 0, t * 14, 0, false); }
    if w.phase == 2 {
        let v = u - 0.9;
        let k = floor(v / 0.85);
        let q = v - k * 0.85;
        let rock = if v > 0 && k < min(w.shakes, 3) { 0.55 * sin(q / 0.5 * 2 * PI) * (if q < 0.5 { 1.0 } else { 0.0 }) } else { 0.0 };
        let fall = max(5.2, 15 - 60 * max(0.0, u - 0.3) * max(0.0, u - 0.3));
        orb(ox + rock * 6, oy + 4, if u > 0.3 { fall } else { 15.0 }, rock, 0, if u < 0.3 { sin(u / 0.3 * PI) } else { 0.0 }, false);
        if u < 0.35 { for i in 12 { let a = i * 0.52; let r = 16 * (1 - u / 0.35); shape3(GEM, ox + r * cos(a), oy + 2, 12 + r * sin(a), 2, 2, 2, "#8ff7ff", NEON); } }
    }
    if w.phase == 3 { orb(ox, oy + 4, 5.2, 0, 0, 0, true); for i in 8 { let a = i * PI / 4 + t; let r = 8 + 10 * min(1.0, u * 2); shape3(GEM, ox + r * cos(a), oy + 6, 14 + r * sin(a) * 0.7, 2.6, 2.6, 2.6, "#ffe27a", NEON, t * 5); } }
    if w.phase == 4 && u < 0.5 { burst3(ox, oy + 6, 8, u / 0.5, 24, "#8ff7ff", 16); }
    finish_front3();
    counter("CHANCE %", chance(life, ball) * 100, 4, 3, 46, "#8fe8ff");
    counter("THROWS", w.throws, 54, 3, 36);
    counter("CAUGHT", w.caught, 94, 3, 36, "#7df7a8");
    // Four lamps, one for every roll that has been shown so far.
    round_rect(44, 84, 72, 12.6, 3, PANEL_INK);
    var shown = 0;
    if w.phase == 2 { shown = clamp(((u - 0.9) / 0.85 + 0.6) as i64, 0, min(w.shakes, 3)); } else if w.phase > 2 { shown = w.shakes; }
    for i in 4 { let on = i < shown; let miss = w.phase == 4 && i == w.shakes; ell(53.0 + i * 18, 90.3, 4.4, 4.4, if on { "#7df7a8" } else if miss { "#ff5d6c" } else { "#3a4270" }); }
    if w.phase == 3 { plate("CAUGHT", 60, 14, 40, "#7df7a8"); }
    if w.phase == 4 { plate(if w.shakes == 3 { "SO CLOSE" } else { "ESCAPED" }, 60, 14, 40, if w.shakes == 3 { "#ffe27a" } else { "#ff8d98" }); }
}
