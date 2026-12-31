namespace items_by_place_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The box doesn't deal the same odds to everyone. It looks up your place first, and each place has
// its own row of chances: the leader gets things to defend with, the last gets a rocket.

let LOOP = 30.0;
let HALF = 34.0;
let R = 28.0;
let MANY = 8;
let ITEMS = 4;           // peel, shell, boost, rocket

struct Kart { at: f64 = 0, lane: f64 = 0, to: f64 = 0, base: f64 = 30, speed: f64 = 0, item: i64 = -1, got: f64 = -9, use_at: f64 = 0, boost: f64 = 0, spin: f64 = 0, place: i64 = 1 }
struct Peel { at: f64 = -999, lane: f64 = 0 }
struct World { all: Kart[8] = [Kart {}; 8], peels: Peel[8] = [Peel {}; 8], next_peel: i64 = 0, seed: i64 = 21, swaps: i64 = 0, leader: i64 = 0, gap: f64 = 0, shell: f64 = -9, sx: f64 = 0, sy: f64 = 0, tx: f64 = 0, ty: f64 = 0 }
var w = World {};

// Chances in percent for the first, the middle and the last.
let ODDS = [[75, 25, 0, 0], [20, 45, 35, 0], [0, 10, 40, 50]];
let FLAT = [25, 25, 25, 25];

fn odds(place: i64, item: i64, fair: bool) -> f64 {
    if !fair { return FLAT[item]; }
    let v = (place - 1.0) / (MANY - 1) * 2;
    let k = min(v as i64, 1);
    return ODDS[k][item] + (ODDS[k + 1][item] - ODDS[k][item]) * (v - k);
}

fn start() {
    w = World {};
    for i in MANY { w.all[i] = Kart { at: 30.0 - i * 6, lane: (i % 3) * 5 - 5.0, to: (i % 3) * 5 - 5.0, base: 33.6 - i * 0.55, speed: 10, place: i + 1, .. }; }
    // You are the red one, in the middle of the field.
    w.all[4].base = 31.6;
}

fn fire(i: i64) {
    var a .= w.all[i];
    let what = a.item;
    a.item = -1;
    if what == 0 { w.peels[w.next_peel % 8] = Peel { at: a.at - 6, lane: a.lane }; w.next_peel += 1; }
    if what == 2 { a.boost = max(a.boost, 1.0); }
    if what == 3 { a.boost = 3.2; }
    if what == 1 {
        // The shell goes to whoever is one place ahead.
        for &b in w.all { if b.place == a.place - 1 && b.spin <= 0 {
            let x, y, _ = oval(a.at, HALF, R + a.lane); let u, v, _ = oval(b.at, HALF, R + b.lane);
            w.sx = x; w.sy = y; w.tx = u; w.ty = v; w.shell = sim_time(); b.spin = 1.0; } }
    }
}

fn step(ctrl: Pad, was: Input, fair: bool) {
    let whole = oval_length(HALF, R);
    for i in MANY {
        var a .= w.all[i];
        if i == 4 {
            if ctrl.y != 0 && was.y != ctrl.y { a.to = clamp(a.to + ctrl.y * 5, -5, 5); }
            if (ctrl.action_pressed || ctrl.jump_pressed) && a.item >= 0 { fire(i); }
        } else if a.item >= 0 && sim_time() > a.use_at { fire(i); }
        a.lane += (a.to - a.lane) * 6 * STEP;
        a.boost = max(0.0, a.boost - STEP);
        a.spin = max(0.0, a.spin - STEP);
        let want = if a.spin > 0 { 7.0 } else { a.base * (if a.boost > 0 { 1.55 } else { 1.0 }) };
        a.speed += clamp(want - a.speed, -70 * STEP, 32 * STEP);
        let from = a.at;
        a.at += a.speed * STEP;
        // Two rows of boxes on every lap.
        for k in 2 {
            let gate = whole * (0.33 + k * 0.5);
            if ((from - gate) / whole + 9) as i64 == ((a.at - gate) / whole + 9) as i64 || a.item >= 0 { continue; }
            var roll = roll_dice(w.seed) * 100;
            for n in ITEMS { roll -= odds(a.place, n, fair); if roll < 0 { a.item = n; break; } }
            if a.item < 0 { a.item = 1; }
            if a.item == 1 && a.place == 1 { a.item = 0; }
            a.got = sim_time(); a.use_at = sim_time() + 0.9 + 1.6 * roll_dice(w.seed);
            if i != 4 { a.to = ((roll_dice(w.seed) * 3) as i64) * 5 - 5.0; }
        }
        for &p in w.peels { if abs(p.at - a.at) < 2.4 && abs(p.lane - a.lane) < 2.6 && a.spin <= 0 { a.spin = 1.0; p.at = -999; } }
    }
    var front = -999.0;
    var back = 99999.0;
    for &a, i in w.all {
        a.place = 1;
        for b in w.all { if b.at > a.at { a.place += 1; } }
        if a.place == 1 && w.leader != i { w.leader = i; w.swaps += 1; }
        front = max(front, a.at); back = min(back, a.at);
    }
    w.gap = front - back;
}

fn pilot(t: f64) -> Input {
    let a = w.all[4];
    if a.item >= 0 && t - a.got > 1.1 && t - a.got < 1.2 { return Input { action: true }; }
    if t > 6 && t < 6.1 { return Input { y: 1 }; }
    if t > 15 && t < 15.1 { return Input { y: -1 }; }
    return Input {};
}

fn item3(kind: i64, x: f64, y: f64, z: f64, size: f64, spin: f64) {
    push3(x, y, z, spin, 0, 0, size);
    if kind == 0 { for k in 3 { rod3(0, 0, 2.4, 3 * cos(k * 2.1), 3 * sin(k * 2.1), 0.4, 1.5, "#ffe04a"); } shape3(BALL, 0, 0, 2.8, 1.4, 1.4, 1.8, "#8a6a2a"); }
    else if kind == 1 { shape3(BALL, 0, 0, 1.8, 6, 6, 4.6, "#43c77a"); shape3(DRUM, 0, 0, 0.9, 6.6, 6.6, 1.2, "#fff6e6"); for k in 4 { shape3(CONE, 2 * cos(k * 1.6), 2 * sin(k * 1.6), 4, 1.4, 1.4, 1.6, "#fff6e6"); } }
    else if kind == 2 { shape3(DRUM, 0, 0, 1.4, 3, 3, 3, "#fff0d6"); shape3(BALL, 0, 0, 3.6, 6.6, 6.6, 4.4, "#ff4b5c"); for k in 4 { shape3(BALL, 2.3 * cos(k * 1.6 + 0.7), 2.3 * sin(k * 1.6 + 0.7), 4.6, 1.8, 1.8, 1.6, "#ffffff"); } }
    else { shape3(DRUM, 0, 0, 3, 3.4, 3.4, 6, "#3f4a8a", METAL); shape3(CONE, 0, 0, 7.4, 3.4, 3.4, 3.4, "#ff4b5c"); for k in 3 { shape3(BLOCK, 2 * cos(k * 2.1), 2 * sin(k * 2.1), 1.2, 1.6, 1.6, 2.4, "#ffc93c"); } }
    pop3();
}

let PAINT = ["#3f8bff", "#43c77a", "#ffc02e", "#b56cff", "#ff3b4e", "#ff8a3d", "#4fd0e0", "#f08ac0"];
let NAMES = ["PEEL", "SHELL", "BOOST", "ROCKET"];

export "items-by-place" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let fair = toggle("place");
    let table = toggle("table");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, fair); }
    let t = sim_time();
    let whole = oval_length(HALF, R);
    scene3(t, 0, 0.98, 1.0, "#8fd6f5", "#fdf0d0", 80, 54, 0, 420);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.4, "#f2d79a", GRAIN);
    shape3(DRUM, 80, 158, -0.9, 420, 130, 0.6, "#45bfe0", WAVES);
    for i in 90 {
        let s = whole * i / 90;
        let x, y, a = oval(s, HALF, R);
        shape3(BLOCK, 80 + x, 55 + y, -0.4, 4.6, 18.4, 1.2, if i % 2 == 0 { "#6f7890" } else { "#69728a" }, GRAIN, a);
        for k in 2 { let u, v, b = oval(s + 1.7, HALF, R + k * 19 - 9.5); shape3(BLOCK, 80 + u, 55 + v, 0.4, 3.8 + k * 1.4, 1.8, 1.2, if i % 4 < 2 { "#ff4b5c" } else { "#ffffff" }, 0, b); }
    }
    for k in 8 { for j in 2 { let x, y, a = oval(HALF * 2 - 8 + j * 2, HALF, R - 8 + k * 2.3); shape3(CUBE, 80 + x, 55 + y, 0.3, 2, 2.3, 0.3, if (k + j) % 2 == 0 { "#ffffff" } else { "#2b2f4e" }); } }
    // An island park in the middle.
    shape3(DRUM, 80, 55, -0.2, 70, 27, 0.9, "#86c95f", GRAIN); shape3(DRUM, 78, 56, 0, 34, 14, 0.9, "#45bfe0", WAVES);
    for i in 11 { let a = i * 0.571; let x = 80 + 31 * cos(a); let y = 55 + 10.5 * sin(a); if i % 2 == 0 { leafy3(x, y, 0.2, 0.7, 1); } else { pine3(x, y, 0.2, 0.6); } }
    for i in 12 {
        // Palms along the beach.
        let x = 4 + i * 14.0; let y = if i % 2 == 0 { 7.0 } else { 3.0 };
        rod3(x, y, 0, x + 2, y, 12, 1.5, "#a8763f", GRAIN);
        for k in 6 { let a = k * 1.05; rod3(x + 2, y, 12, x + 2 + 6 * cos(a), y + 6 * sin(a), 10.4, 1.7, "#4fae4a"); }
    }
    for k in 2 {
        for l in 3 {
            let x, y, a = oval(whole * (0.33 + k * 0.5), HALF, R + l * 5 - 5);
            push3(80 + x, 55 + y, 4 + sin(t * 3 + l), t * 1.6 + l, 0.5);
            shape3(BLOCK, 0, 0, 0, 3.9, 3.9, 3.9, ["#7fe0ff", "#ffd24a", "#ff9ad0"][l], METAL);
            shape3(CUBE, 0, 0, 0, 1.5, 4.1, 4.1, "#ffffff", NEON);
            pop3();
        }
    }
    for p in w.peels { if p.at > -900 { let x, y, _ = oval(p.at, HALF, R + p.lane); item3(0, 80 + x, 55 + y, 0.3, 1.2, 0); } }
    for a, i in w.all {
        let x, y, yaw = oval(a.at, HALF, R + a.lane);
        push3(80 + x, 55 + y, 0.4, yaw + (if a.spin > 0 { a.spin * 4 * PI } else { 0.0 }));
        // A toy kart with a driver.
        shape3(ROUND, 0, 0, 1.6, 9, 5, 2.2, PAINT[i], METAL); shape3(BLOCK, 3.8, 0, 1.2, 2, 6, 1.2, "#fff6e6");
        for k in 4 { shape3(DRUM, (k % 2) * 5.6 - 2.8, (k / 2) * 6 - 3.0, 1.3, 2.7, 2.7, 1.7, "#22264a", 0, 0, PI / 2); }
        shape3(BALL, -0.6, 0, 3.6, 3, 3.4, 3.4, PAINT[i]); shape3(BALL, -0.6, 0, 6.2, 3.7, 3.7, 3.7, "#ffd9b8"); shape3(BALL, -0.9, 0, 6.9, 4.3, 4.3, 3.6, PAINT[i], METAL);
        for k in 2 { shape3(BALL, 1.1, k * 1.5 - 0.75, 6.2, 0.5, 0.6, 0.9, "#22264a"); }
        if a.boost > 0 { shape3(CONE, -6.4, 0, 1.8, 2.8, 2.8, 5 + 1.4 * sin(t * 40), "#ff8a2a", NEON, 0, 0, -PI / 2); }
        pop3();
        if a.item >= 0 { item3(a.item, 80 + x, 55 + y, 9.4 + 0.6 * sin(t * 4 + i), 0.85, t * 2); }
        if i == 4 { shape3(CONE, 80 + x, 55 + y, 16.6 + (if a.item >= 0 { 4.0 } else { 0.0 }) + sin(t * 5), 3, 3, 3.4, "#ff4b5c", NEON, 0, 0, PI); }
    }
    let fly = (t - w.shell) / 0.35;
    if fly >= 0 && fly < 1 { item3(1, 80 + w.sx + (w.tx - w.sx) * fly, 55 + w.sy + (w.ty - w.sy) * fly, 1, 1, t * 20); }
    if fly >= 1 && fly < 2.4 { burst3(80 + w.tx, 55 + w.ty, 4, (fly - 1) / 1.4, 10, "#a6ffc4", 10); }
    finish3();
    counter("YOUR PLACE", w.all[4].place, 4, 3, 46, "#ff8d98");
    counter("FIRST TO LAST", w.gap, 54, 3, 56, if w.gap < 90 { "#7df7a8" } else { "#ffe27a" });
    counter("LEADERS", w.swaps, 114, 3, 42);
    if table {
        // Your row of the table, live.
        for n in ITEMS {
            let v = odds(w.all[4].place, n, fair);
            let x = 30 + n * 26.0;
            round_rect(x, 88.6, 24, 9, 1.8, PANEL_INK);
            label(NAMES[n], x + 12, 89.8, "#c9d2f4", 3.4, 1);
            label_number(v, 0, x + 12, 93, if v > 30 { "#ffe27a" } else { "#f3f4ff" }, 4.4, 1);
        }
    }
}
