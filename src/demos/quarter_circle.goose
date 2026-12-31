namespace quarter_circle_lesson;
import stage;
import kit;
import sideview;
import wayfarer;
import playset;
import std;
import math;

// The game keeps a short list of where the stick has been. When the punch comes, it reads the list
// backwards and asks whether down, down-forward and forward are in there, recently enough.

let LOOP = 13.0;
let KEEP = 10;

struct Mark { way: i64 = 5, at: f64 = -9 }     // the numbers of a number pad: 5 is the middle
struct World {
    list: Mark[10] = [Mark {}; 10], many: i64 = 0, punch: f64 = -9, magic: bool = false, why: i64 = 0, took: f64 = 0,
    used: bool[10] = [false; 10], ball: f64 = -1, hit: f64 = -9, balls: i64 = 0, jabs: i64 = 0, now: i64 = 5,
}
var w = World {};

fn way_of(x: f64, y: f64) -> i64 {
    let col = if x < -0.3 { 0 } else if x > 0.3 { 2 } else { 1 };
    return (if y > 0.3 { 1 } else if y < -0.3 { 7 } else { 4 }) + col;
}

// 0 found, 1 too slow, 2 a direction is missing.
fn read_back(window: f64, loose: bool) -> i64 {
    let now = sim_time();
    let need = [6, 3, 2];
    var step = 0;
    var i = w.many - 1;
    for k in KEEP { w.used[k] = false; }
    var slow = false;
    while i >= 0 && step < 3 {
        let m = w.list[i];
        // How long ago the stick left this direction matters, not when it got there.
        let left = if i == w.many - 1 { now } else { w.list[i + 1].at };
        if m.way == need[step] {
            if now - left > window { slow = true; }
            w.used[i] = true;
            w.took = now - left;
            step += 1;
        } else if step == 1 && need[step] == 3 && m.way == 2 && loose {
            // Forgive a corner that was cut.
            if now - left > window { slow = true; }
            w.used[i] = true; w.took = now - left;
            step = 3;
        } else if step == 0 && now - m.at > window { break; }
        i -= 1;
    }
    if step < 3 { return 2; }
    return if slow { 1 } else { 0 };
}

fn step(ctrl: Pad, window: f64, loose: bool) {
    let now = sim_time();
    let way = way_of(ctrl.x, ctrl.y);
    w.now = way;
    if w.many == 0 || w.list[w.many - 1].way != way {
        if w.many == KEEP { for i in KEEP - 1 { w.list[i] = w.list[i + 1]; w.used[i] = w.used[i + 1]; } w.many -= 1; }
        w.list[w.many] = Mark { way, now };
        w.used[w.many] = false;
        w.many += 1;
    }
    if (ctrl.action_pressed || ctrl.jump_pressed) && now - w.punch > 0.4 {
        w.punch = now;
        w.why = read_back(window, loose);
        w.magic = w.why == 0;
        if w.magic { w.ball = 0; w.balls += 1; } else { w.jabs += 1; }
    }
    if w.ball >= 0 {
        w.ball += STEP;
        if w.ball > 1.02 { w.ball = -1; w.hit = now; }
    }
}

// Three tries: a clean one, a slow one, and a hasty one that skips the corner.
let KEYS = [[1.0, 0, 1], [1.1, 1, 1], [1.2, 1, 0], [1.4, 0, 0], [5.0, 0, 1], [5.3, 1, 1], [5.6, 1, 0], [5.9, 0, 0], [9.0, 0, 1], [9.1, 1, 0], [9.32, 0, 0], [12.9, 0, 0]];
fn pilot(t: f64) -> Input {
    var out = Input {};
    for k in KEYS { if t >= k[0] { out.x = k[1]; out.y = k[2]; } }
    out.action = (t > 1.26 && t < 1.36) || (t > 5.7 && t < 5.8) || (t > 9.2 && t < 9.3);
    return out;
}

fn yard(t: f64) {
    // A harbour yard at dusk: a wall of crates, a boat, lanterns.
    for i in 9 {
        let h = 26 + 18 * scenic_seed(i * 3.0);
        shape3(BLOCK, -10 + i * 23.0, -120, h / 2 + 8, 20, 12, h + 30, if i % 2 == 0 { "#6a4f96" } else { "#7a58a4" });
        for k in 6 { shape3(CUBE, -16 + i * 23.0 + (k % 3) * 6, -113.6, 22 + (k / 3) * 9, 2.6, 0.6, 4, "#ffd27a", NEON); }
    }
    shape3(BLOCK, 80, -70, 2, 400, 60, 6, "#3f6fb8", WAVES);
    push3(118, -52, 12 + sin(t), 0, 0, 0.03 * sin(t * 1.1));
    shape3(BLOCK, 0, 0, 0, 50, 12, 9, "#8a4436"); shape3(WEDGE, 28, 0, 0, 14, 14, 9, "#8a4436"); shape3(BLOCK, 0, 0, 5, 54, 13, 1.6, "#f2d8a4");
    shape3(BLOCK, -10, 0, 10, 16, 9, 9, "#f6ecd8"); rod3(8, 0, 4, 8, 0, 40, 0.9, "#7a5230");
    for k in 5 { shape3(ROUND, 8, 1, 12 + k * 5.0, 26 - k * 3.0, 1, 4.8, if k % 2 == 0 { "#ff7a5a" } else { "#ffe9c4" }); }
    pop3();
    for i in 17 { shape3(BLOCK, i * 11.0 - 8, -10, 8, 10.6, 46, 6, if i % 3 == 0 { "#a8754a" } else if i % 3 == 1 { "#9c6b42" } else { "#b58053" }, GRAIN); }
    for i in 5 { barrel3(4 + i * 7.4, -26, 11, 1.1); }
    crate3(146, -24, 11, 15); crate3(150, -22, 26, 11, 0.3); crate3(132, -27, 11, 10, 0.2);
    for i in 2 { rod3(60 + i * 48.0, -24, 10, 60 + i * 48.0, -24, 58, 1.1, "#4a3350"); shape3(BALL, 60 + i * 48.0, -22, 58, 8, 8, 10, "#ff8a5a", NEON); }
    rod3(60, -24, 62, 108, -24, 62, 0.3, "#4a3350");
}

// A small arrow for a direction on the pad.
fn arrow(way: i64, x: f64, y: f64, r: f64, c: const u8[:]) {
    if way == 5 { ell(x, y, r * 0.3, r * 0.3, c); return; }
    let dx = ((way - 1) % 3 - 1) as f64;
    let dy = (1 - (way - 1) / 3) as f64;
    let a = atan2(dy, dx);
    line_w(x - cos(a) * r * 0.8, y - sin(a) * r * 0.8, x + cos(a) * r * 0.3, y + sin(a) * r * 0.3, c, r * 0.36);
    tri(x + cos(a) * r, y + sin(a) * r, x + cos(a + 2.2) * r * 0.6, y + sin(a + 2.2) * r * 0.6, x + cos(a - 2.2) * r * 0.6, y + sin(a - 2.2) * r * 0.6, c);
}

export "quarter-circle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.35);
    let loose = toggle("loose");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), window, loose); }
    let t = sim_time();
    let age = t - w.punch;
    side3(t, 0.2, "#ff9f7a", "#ffd9a0");
    push3(0, 0, 9);
    yard(t);
    var p = Pose {};
    let crouch = if w.now <= 3 { 1.0 } else { 0.0 };
    let out = if age >= 0 && age < 0.5 { smoothly(0, 0.07, age) * (1 - smoothly(0.32, 0.5, age)) } else { 0.0 };
    p.sink = 1.8 * crouch * (1 - out) + 1.1 * out;
    p.lean = 0.12 + 0.3 * out;
    p.left = 1; p.right = 1;
    p.lx = mix_value(3.2, 6.6, out); p.ly = -1.4 * (1 - out); p.lz = mix_value(5.4, 5.6, out) + 0.2 * sin(t * 5);
    p.rx = mix_value(2.2, if w.magic { 6.6 } else { 0.6 }, out); p.ry = 1.6 * (1 - out); p.rz = mix_value(6.0, 4.8, out) + 0.2 * sin(t * 5 + 1);
    push3(38, 0, 11, 0.42, 0, 0, 1.75);
    traveller3(p, "#f4f6ff", "#e8353f", "#4a2f28");
    pop3();
    // The straw dummy, which rocks when it is hit.
    let shock = t - w.hit;
    let rock = if shock >= 0 && shock < 1.6 { 0.55 * exp(-shock * 2.6) * cos(shock * 13) } else if age > 0.1 && age < 0.5 && !w.magic { 0.0 } else { 0.0 };
    push3(124, 0, 11, 0, 0, rock);
    rod3(0, 0, 0, 0, 0, 20, 1.6, "#7a5230");
    shape3(ROUND, 0, 0, 19, 11, 10, 16, "#e2bd6a", GRAIN);
    for k in 3 { shape3(DRUM, 0, 0, 13.6 + k * 5.4, 11.6, 10.6, 1, "#a8743c"); }
    shape3(BALL, 0, 0, 32, 11, 11, 11, "#edca7a", GRAIN);
    rod3(0, -9, 23, 0, 9, 23, 1.3, "#7a5230");
    shape3(DRUM, 0, 0, 35, 12, 12, 1.6, "#e8353f");
    for k in 2 { shape3(BALL, -5, k * 4 - 2.0, 32, 1.4, 1.8, 2.2, "#3a2a4a"); }
    pop3();
    if w.ball >= 0 {
        let x = 52 + 66 * w.ball;
        for k in 4 { shape3(BALL, x - k * 3.4, 0, 24 + 0.8 * sin(t * 40 + k * 2), 13 - k * 2.6, 13 - k * 2.6, 13 - k * 2.6, ["#ffffff", "#aef4ff", "#58c8ff", "#3f86ff"][k], NEON); }
        for k in 5 { let u = (t * 3 + k * 0.2) % 1; shape3(GEM, x - 8 - 18 * u, 2, 24 + 9 * sin(k * 2.4) * (1 - u), 2.6 * (1 - u), 2.6 * (1 - u), 2.6 * (1 - u), "#aef4ff", NEON); }
        side_light(x, 6, 33, 44);
    }
    if shock >= 0 && shock < 0.5 { for k in 12 { let a = k * 0.52; let r = 26 * sqrt(shock * 2); shape3(GEM, 118 + r * cos(a), 4, 26 + r * sin(a), 5 * (1 - shock * 2), 5 * (1 - shock * 2), 5 * (1 - shock * 2), if k % 2 == 0 { "#ffffff" } else { "#58c8ff" }, NEON); } }
    pop3();
    finish_side3();

    // The list, newest on the right.
    round_rect(6, 82, 148, 15, 3, PANEL_INK);
    let now = sim_time();
    for i in w.many {
        let x = 16 + (i + KEEP - w.many) * 12.6;
        let m = w.list[i];
        let lit = w.used[i] && age < 1.8;
        let good = w.why == 0;
        round_rect(x - 5.2, 84, 10.4, 11, 2, if lit && good { "#1f7a5a" } else if lit { "#8a2f45" } else { "rgba(255,255,255,0.08)" });
        arrow(m.way, x, 89.4, 3.6, if lit { "#ffffff" } else { "rgba(255,255,255,0.65)" });
    }
    round_rect(140, 84, 11, 11, 5.5, if age < 0.3 { "#ff5d6c" } else { "rgba(255,255,255,0.12)" });
    label("P", 145.5, 86.6, WHITE, 6, 1);
    if age < 1.8 {
        plate(if w.why == 0 { "FIREBALL" } else if w.why == 1 { "TOO SLOW" } else { "NOT IN THE LIST" }, 50, 3, 60, if w.why == 0 { "#8fe8ff" } else { "#ff8d98" });
        if w.why < 2 {
            // How long it took, against how long it may take.
            round_rect(50, 14, 60, 5, 2, PANEL_INK);
            round_rect(52, 15.6, 56, 1.8, 0.9, "rgba(255,255,255,0.18)");
            round_rect(52, 15.6, max(56 * min(w.took / 0.9, 1.0), 1.8), 1.8, 0.9, if w.why == 0 { "#7df7a8" } else { "#ff8d98" });
            rect(52 + 56 * window / 0.9 - 0.4, 14.4, 0.8, 4.2, "#ffe27a");
        }
    }
    counter("FIREBALLS", w.balls, 4, 3, 42, "#8fe8ff");
    counter("PUNCHES", w.jabs, 116, 3, 40, "#ffe27a");
}
