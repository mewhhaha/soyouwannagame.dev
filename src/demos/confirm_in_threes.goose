namespace confirm_in_threes_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The book never says "this one is wrong". It only speaks up when three answers are right at the
// same time. That is enough to go on, and it makes guessing hopeless.

let LOOP = 30.0;
let N = 9;
let KINDS = 5;           // storm, sword, sickness, beast, alive
let TRUTH = [1, 3, 0, 4, 2, 0, 1, 3, 4];

struct World { guess: i64[9] = [-1; 9], done: bool[9] = [false; 9], when: f64[9] = [-9.0; 9], put: f64[9] = [-9.0; 9], cur: i64 = 0, cx: f64 = 0, cy: f64 = 0, tries: i64 = 0, chimes: i64 = 0, chime: f64 = -9 }
var w = World {};

fn right_now() -> i64 { var n = 0; for i in N { if !w.done[i] && w.guess[i] == TRUTH[i] { n += 1; } } return n; }

fn step(ctrl: Pad, was: Input, group: i64) {
    let now = sim_time();
    w.cx += (w.cur % 3 - w.cx) * 14 * STEP; w.cy += (w.cur / 3 - w.cy) * 14 * STEP;
    if now - w.chime < 1.0 { return; }
    if ctrl.x != 0 && was.x != ctrl.x { w.cur = (w.cur / 3) * 3 + clamp(w.cur % 3 + ctrl.x as i64, 0, 2); }
    if ctrl.y != 0 && was.y != ctrl.y { w.cur = clamp(w.cur / 3 + ctrl.y as i64, 0, 2) * 3 + w.cur % 3; }
    if (ctrl.action_pressed || ctrl.jump_pressed) && !w.done[w.cur] { w.guess[w.cur] = (w.guess[w.cur] + 1) % KINDS; w.put[w.cur] = now; w.tries += 1; }
    // Check a moment after the last change, so leafing past an answer doesn't count.
    if now - w.put[w.cur] < 0.45 { return; }
    let need = min(group, { var left = 0; for d in w.done { if !d { left += 1; } } left });
    if need > 0 && right_now() >= need {
        var k = 0;
        for i in N { if !w.done[i] && w.guess[i] == TRUTH[i] && k < need { w.done[i] = true; w.when[i] = now + k * 0.22; k += 1; } }
        w.chime = now; w.chimes += 1;
    }
}

// The replay's answers: card and what it writes there. One of the first four is wrong.
let NOTES = [[0, 1], [1, 3], [2, 2], [4, 2], [2, 0], [3, 4], [5, 0], [8, 1], [8, 4], [7, 3], [6, 1]];
var leg = 0;
var free_at = 0.0;
fn pilot(t: f64) -> Input {
    if t < 0.1 { leg = 0; free_at = 0.8; }
    if leg >= NOTES.len as i64 || t < free_at || (t % 0.26) > 0.13 { return Input {}; }
    let n = NOTES[leg];
    if w.done[n[0]] { leg += 1; return Input {}; }
    if w.cur % 3 != n[0] % 3 { return Input { x: if n[0] % 3 > w.cur % 3 { 1.0 } else { -1.0 }, .. }; }
    if w.cur / 3 != n[0] / 3 { return Input { y: if n[0] / 3 > w.cur / 3 { 1.0 } else { -1.0 }, .. }; }
    if w.guess[n[0]] == n[1] { leg += 1; free_at = t + 0.9; return Input {}; }
    return Input { action: true };
}

let HAIR = ["#5a3428", "#e0b050", "#2b2230", "#c9582c", "#d8d8e4", "#5a3428", "#2b2230", "#8a5a3c", "#e0b050"];
let COAT = ["#c9384e", "#3f6fd0", "#e0a13c", "#4a9a5c", "#7a5cb0", "#3fa0b0", "#b06a3c", "#59629c", "#d06a90"];
let INK = ["#7fb8e8", "#d8dce8", "#a4d86a", "#c08bff", "#ffd24a"];
let NAMES = ["STORM", "SWORD", "FEVER", "BEAST", "ALIVE"];

fn sign3(kind: i64, x: f64, y: f64, z: f64, s: f64, t: f64) {
    push3(x, y, z, 0, 0, 0, s);
    if kind == 0 { for k in 3 { shape3(BALL, (k - 1) * 3.0, 0, 1, 5, 4.4, 2, "#7fb8e8"); } shape3(CUBE, -0.6, 3.4, 1.2, 1.4, 3.4, 1, "#ffe27a", NEON, 0.5); shape3(CUBE, 0.8, 5.4, 1.2, 1.4, 3.4, 1, "#ffe27a", NEON, 0.5); }
    else if kind == 1 { rod3(-3.4, 3.4, 1.2, 3.4, -3.4, 1.2, 1.5, "#e8eef8", METAL); rod3(-3.6, 0.8, 1.2, -0.8, 3.6, 1.2, 1.2, "#ffd24a", METAL); shape3(BALL, -4, 4, 1.2, 2, 2, 2, "#ffd24a", METAL); }
    else if kind == 2 { shape3(DRUM, 0, 0, 1, 7, 7, 1.6, "#a4d86a"); for k in 5 { let a = k * 1.26; shape3(BALL, 4.2 * cos(a), 4.2 * sin(a), 1.2, 2.2, 2.2, 1.8, "#7fbf4a"); } shape3(BALL, 1, -1, 2, 1.8, 1.8, 1.2, "#e8ffc0"); }
    else if kind == 3 { shape3(BALL, 0, -1, 1.4, 6, 6, 3, "#c08bff"); for k in 5 { let u = k - 2.0; rod3(u * 1.3, 1, 1.2, u * 2 + 0.5 * sin(t * 4 + k), 5.4, 1, 1.2, "#a070e8"); } for k in 2 { shape3(BALL, k * 2.4 - 1.2, -1, 3, 1.3, 1.3, 0.8, "#ffffff"); } }
    else if kind == 4 { shape3(DRUM, 0, 0, 1, 5.4, 5.4, 1.8, "#ffd24a", METAL); for k in 8 { let a = k * PI / 4; shape3(CUBE, 4.6 * cos(a), 4.6 * sin(a), 1, 2.4, 1, 1, "#ffb93f", 0, a); } }
    pop3();
}

export "confirm-in-threes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let group = number_control("group", 3) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, group); }
    let t = sim_time();
    scene3(t, 0, 0.96, 1.0, "#1f1a2c", "#4a3a3c", 80, 54, 0, 400);
    table3("#6a4230", "#613b2a", "#744a36");
    // An open logbook with nine portraits.
    shape3(ROUND, 80, 55, 0.6, 138, 88, 2.4, "#7a2c34", GRAIN);
    for s in 2 { shape3(BLOCK, 46.5 + s * 67.0, 55, 1.8, 65, 82, 1.6, "#e8d8b4", GRAIN); shape3(BLOCK, 46.5 + s * 67.0, 55, 2.4, 63, 80, 1, "#f4e8c8", GRAIN); }
    shape3(BLOCK, 80, 55, 2.6, 1.4, 82, 0.6, "#c9b48c"); shape3(CUBE, 83, 98, 1.4, 3.4, 9, 0.6, "#ff4b5c");
    // Things of a ship's clerk: a lantern, ink, a compass.
    shape3(DRUM, 5, 24, 2, 9, 9, 3, "#c98a3c", METAL); shape3(BALL, 5, 24, 7, 7, 7, 8, "#ffc96a", NEON); shape3(DRUM, 5, 24, 11.6, 7, 7, 1.6, "#c98a3c", METAL);
    shape3(DRUM, 155, 28, 2.4, 9, 9, 5, "#2b2f5e", METAL); rod3(155, 28, 5, 162, 14, 18, 0.9, "#fff6e6");
    shape3(DRUM, 155, 78, 1, 14, 14, 2, "#ffd24a", METAL); shape3(DRUM, 155, 78, 2, 11, 11, 0.6, "#fff6e6"); push3(155, 78, 2.6, 0.7 + 0.2 * sin(t * 2)); shape3(CUBE, 2, 0, 0, 4.4, 1.2, 0.5, "#ff4b5c"); shape3(CUBE, -2, 0, 0, 4.4, 1.2, 0.5, "#3f6fd0"); pop3();
    let ring_age = t - w.chime;
    for i in N {
        let c = i % 3; let r = i / 3;
        let x = 80 + (c - 1) * 43.0; let y = 30 + r * 25.6;
        let age = t - w.when[i];
        let sure = w.done[i] && age > 0;
        let flip = if sure { max(0.0, 1 - age / 0.5) } else { 0.0 };
        push3(x, y, 3 + 9 * flip * (1 - flip) * 2, 0, 0, flip * PI * 2);
        shape3(BLOCK, 0, 0, 0.6, 38, 23, 1.2, if sure { "#ffd97a" } else { "#fff8e4" }, if sure { METAL } else { 0.0 });
        shape3(BLOCK, -10, 0, 1.2, 15, 20, 0.8, if sure { "#5a9a6a" } else { "#b8a888" });
        // The portrait lies on its back and looks up.
        push3(-10, 4.6, 2.4, 0, PI / 2 - 0.25, 0, 0.92);
        shape3(ROUND, 0, 0, 0, 10, 5, 7, COAT[i]); shape3(BALL, 0, 0, 8, 7.4, 6.4, 7.6, if i % 4 == 3 { "#a8704a" } else { "#ffd9b8" }); shape3(BALL, 0, -1.4, 10, 8, 6, 5.4, HAIR[i]);
        for k in 2 { shape3(BALL, k * 2.8 - 1.4, 3, 8, 0.9, 0.6, 1.3, "#22264a"); }
        if i % 3 == 0 { shape3(DRUM, 0, 0, 12, 8.6, 7.6, 1.6, "#22264a"); } if i % 4 == 1 { shape3(BALL, 0, 2.6, 5.6, 4.6, 2, 2.6, HAIR[i]); }
        pop3();
        let g = w.guess[i];
        if g >= 0 { let pop = 1 + 0.5 * max(0.0, 1 - (t - w.put[i]) / 0.25); sign3(g, 8.6, -2.6, 1.2, 0.95 * pop, t); }
        else { for k in 3 { shape3(CUBE, 8.6, -4 + k * 3.4, 1.3, 12, 0.8, 0.3, "#c9b48c"); } }
        pop3();
        if sure && age < 0.6 { burst3(x, y, 6, age / 0.6, 20, "#ffe27a", 14); }
    }
    let x = 80 + (w.cx - 1) * 43; let y = 30 + w.cy * 25.6;
    for e in 4 { let a = e * PI / 2; shape3(CUBE, x + 19.6 * cos(a), y + 12 * sin(a), 4.6, 1.1, if e % 2 == 0 { 25.0 } else { 40.0 }, 1.1, "#ff4b5c", NEON, a); }
    finish3();
    for i in N { let g = w.guess[i]; if g >= 0 { let gx = 80 + (i % 3 - 1) * 43.0 + 8.6; let gy = 30 + (i / 3) * 25.6 + 7.4; label(NAMES[g], screen3(0, gx, gy, 5), screen3(1, gx, gy, 5) - 2, "#5a3a28", 4, 1); } }
    var sure = 0;
    for d in w.done { if d { sure += 1; } }
    counter("CONFIRMED", sure, 4, 3, 46, "#7df7a8");
    counter("CHANGES", w.tries, 54, 3, 38);
    if ring_age < 1.4 { plate("ALL CORRECT", 108, 3, 48, "#ffe27a"); } else { plate(if group == 1 { "ONE BY ONE" } else { "THE BOOK IS SILENT" }, 100, 3, 56, "#c9d2f4"); }
}
