namespace carry_together_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// A thing has a weight, which is how many carriers it takes to lift it. Up to twice as many can
// help, and every extra pair of hands makes it move faster.

let LOOP = 26.0;
let MOST = 20;
let RUN = 30.0;

struct Helper { x: f64 = 0, y: f64 = 0, a: f64 = 0, walk: f64 = 0, slot: i64 = -1, there: bool = false }
struct World {
    crew: Helper[20] = [Helper {}; 20], at: f64 = 0, lift: f64 = 0, item: i64 = 0, home: i64 = 0, glad: f64 = -9, hold: f64 = 0, speed: f64 = 0,
}
var w = World {};

let PATH = [[30.0, 78.0], [62.0, 80.0], [84.0, 62.0], [78.0, 40.0], [100.0, 26.0], [132.0, 32.0]];
let NAMES = ["#ff5d5d", "#ffb347", "#8d6bff"];

fn along(d: f64) -> f64, f64, f64 {
    var left = d;
    for i in 5 {
        let dx = PATH[i + 1][0] - PATH[i][0];
        let dy = PATH[i + 1][1] - PATH[i][1];
        let long = hypot(dx, dy);
        if left <= long || i == 4 { let u = min(left / long, 1.0); return PATH[i][0] + dx * u, PATH[i][1] + dy * u, atan2(dy, dx); }
        left -= long;
    }
    return 0.0, 0.0, 0.0;
}
fn whole() -> f64 {
    var sum = 0.0;
    for i in 5 { sum += hypot(PATH[i + 1][0] - PATH[i][0], PATH[i + 1][1] - PATH[i][1]); }
    return sum;
}

fn start() {
    w = World {};
    for i in MOST { w.crew[i] = Helper { x: 126 + (i % 5) * 5.0, y: 50 + (i / 5) * 5.4, a: PI, .. }; }
}

fn hands(there: bool) -> i64 {
    var n = 0;
    for h in w.crew { if h.slot >= 0 && (h.there || !there) { n += 1; } }
    return n;
}

fn step(ctrl: Pad, weight: i64, more: bool) {
    let slots = weight * 2;
    // Each press sends one more helper to a free place around the load.
    if (ctrl.action_pressed || ctrl.jump_pressed) && w.glad < 0 {
        let n = hands(false);
        if n < slots {
            var best = -1;
            var near_by = 9999.0;
            let x, y, a = along(w.at);
            for h, i in w.crew { let d = hypot(h.x - x, h.y - y); if h.slot < 0 && d < near_by { near_by = d; best = i; } }
            if best >= 0 { w.crew[best].slot = n; }
        }
    }
    let n = hands(true);
    let up = n >= weight;
    w.lift += ((if up { 1.0 } else { 0.0 }) - w.lift) * 7 * STEP;
    w.speed = if !up || w.glad >= 0 { 0.0 } else if more { 12.0 * (n + 1 - weight) / (weight + 1) + 6 } else { 6 };
    if w.lift > 0.8 { w.at = min(w.at + w.speed * STEP, whole()); }
    if w.at >= whole() && w.glad < 0 { w.glad = 0; w.home += 1; for &h in w.crew { h.slot = -1; h.there = false; } }
    if w.glad >= 0 {
        w.glad += STEP;
        if w.glad > 2.2 { w.glad = -9; w.at = 0; w.lift = 0; w.item += 1; }
    }
    let x, y, a = along(w.at);
    for &h, i in w.crew {
        var tx = 124 + (i % 5) * 5.4;
        var ty = 52 + (i / 5) * 5.6;
        if h.slot >= 0 {
            let b = h.slot * 2 * PI * (if h.slot % 2 == 0 { 1.0 } else { -1.0 }) / slots + PI * (h.slot % 2);
            tx = x + 10.5 * cos(b);
            ty = y + 10.5 * sin(b);
        }
        let dx = tx - h.x;
        let dy = ty - h.y;
        let d = hypot(dx, dy);
        let pace = min(d, (if h.there { 60.0 } else { RUN * 1.5 }) * STEP);
        if d > 0.01 { h.x += dx / d * pace; h.y += dy / d * pace; }
        h.walk += pace * 0.7;
        if h.slot >= 0 && d < 0.8 { h.there = true; }
        let face = if h.there { a } else if d > 0.6 { atan2(dy, dx) } else { 2.2 };
        h.a += angle_delta(h.a, face) * 9 * STEP;
    }
}

fn pilot(t: f64) -> Input {
    // Four helpers can't lift it, the fifth can, and five more hurry it home.
    let calls = [0.8, 1.1, 1.4, 1.7, 4.2, 7.4, 7.7, 8.0, 8.3, 8.6, 17.0, 17.3, 17.6, 17.9, 18.2, 18.5, 18.8, 19.1, 19.4, 19.7];
    for c in calls { if t >= c && t < c + 0.1 { return Input { action: true }; } }
    return Input {};
}

fn sprout(h: Helper, i: i64, t: f64, lift: f64) {
    let c = ["#ff6b57", "#4f9bff", "#ffd23f"][i % 3];
    let s = sin(h.walk);
    push3(h.x, h.y, 0, h.a);
    for k in 2 {
        let e = k * 2 - 1.0;
        rod3(0, e * 0.8, 2, e * s * 1.2, e * 0.9, 0.4, 0.45, c);
        // Arms go up under the load.
        rod3(0, e * 1, 3.6, if h.there { 0.6 } else { -e * s }, e * 1.7, if h.there { 6.6 + lift } else { 2.6 }, 0.4, c);
    }
    shape3(BALL, 0, 0, 3, 2.6, 2.6, 3.4, c);
    shape3(BALL, 0, 0, 5.6, 3.4, 3.4, 3.4, c);
    for k in 2 { shape3(BALL, 1.5, k * 1.5 - 0.75, 5.9, 0.8, 1.0, 1.1, "#ffffff"); shape3(BALL, 1.85, k * 1.4 - 0.7, 5.9, 0.4, 0.6, 0.7, "#1d2340"); }
    let sway = 0.5 * sin(t * 4 + i);
    rod3(0, 0, 7, sway * 0.5, sway, 10, 0.25, "#5fae48");
    shape3(BALL, sway * 0.5 + 1, sway, 10.3, 2.8, 1.6, 0.6, "#8fe05c");
    shape3(BALL, sway * 0.5 - 0.6, sway, 10.5, 2, 1.4, 0.6, "#8fe05c");
    pop3();
}

fn fruit(kind: i64, x: f64, y: f64, z: f64, size: f64, a: f64) {
    push3(x, y, z, a, 0, 0, size);
    if kind % 3 == 0 {
        // A strawberry on its side.
        shape3(BALL, 0, 0, 7, 17, 14, 14, "#ff3f55");
        shape3(CONE, 6.6, 0, 7, 11.6, 11.6, 9, "#ff3f55", 0, 0, 0, PI / 2);
        for i in 22 { let b = i * 2.4; let u = -6 + i * 0.62; let r = 6.9 * sqrt(max(1 - (u / 9.2) * (u / 9.2), 0.1)); shape3(BALL, u, r * cos(b), 7 + r * sin(b), 0.9, 0.6, 0.6, "#ffe27a"); }
        for i in 6 { let b = i * PI / 3; shape3(BALL, -8.4, 3 * cos(b), 7 + 3 * sin(b), 1.6, 5, 2.6, "#5fc04c", 0, 0, b); }
    } else if kind % 3 == 1 {
        shape3(BALL, 0, 0, 7.4, 15, 15, 14, "#ff9b2f");
        shape3(BALL, -2, -1, 9.6, 11, 11, 9, "#ffb04d");
        rod3(0, 0, 14, 0.4, 0, 16.4, 0.5, "#7a5230");
        shape3(BALL, 2.4, 0, 16, 5, 2.6, 0.7, "#5fc04c");
    } else {
        for i in 12 { let b = i * 2.4; let r = 4.6 * sqrt((i % 6) / 6.0); shape3(BALL, r * cos(b), r * sin(b), 4 + (i / 4) * 3.4, 6, 6, 6, if i % 2 == 0 { "#7a4be0" } else { "#8f63f0" }); }
        rod3(0, 0, 12, 0, 0, 17, 0.5, "#7a5230");
    }
    pop3();
}

export "carry-together" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let weight = number_control("weight", 5) as i64;
    let more = toggle("more");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), weight, more); }
    let t = sim_time();
    scene3(t, 0, 0.92, 1.06, "#8fd6ea", "#d8f3d4", 80, 52, 0, 380);
    meadow3(t, 12);
    woods3(8, 2);
    // The way home, worn into the grass.
    for i in 60 { let x, y, a = along(whole() * i / 59); shape3(ROCK, x, y, -0.7, 14, 11, 1.8, if i % 2 == 0 { "#d8b77c" } else { "#cfaa6e" }, GRAIN, i); }
    for i in 9 { shape3(ROCK, 14 + i * 5.0, 60 - 8 * scenic_seed(i), 0.5, 6, 5, 4 * scenic_seed(i + 5) + 1.5, "#a9adb8", GRAIN, i); }
    leafy3(12, 40, 0, 1.6); leafy3(152, 90, 0, 1.5); leafy3(106, 84, 0, 1.0);
    // Giant mushrooms show how small everybody is.
    for i in 4 {
        let x = [40.0, 52.0, 112.0, 60.0][i];
        let y = [34.0, 24.0, 74.0, 46.0][i];
        let s = [1.4, 0.9, 1.0, 0.7][i];
        rod3(x, y, 0, x, y, 9 * s, 2 * s, "#fff2dc");
        shape3(BALL, x, y, 9.6 * s, 15 * s, 15 * s, 9 * s, if i % 2 == 0 { "#f2574d" } else { "#8f7bf0" });
        for k in 5 { shape3(BALL, x + 4.6 * s * cos(k * 1.26), y + 4.6 * s * sin(k * 1.26), 13.2 * s, 2.4 * s, 2.4 * s, 1 * s, "#fff8ec"); }
    }
    // Home: a small rocket with a light on the ground.
    let glad = if w.glad >= 0 { w.glad } else { 0.0 };
    ring3(138, 32, 0.6, 12, 1, "#fff0a0");
    for i in 3 { let a = i * 2.09 + 0.4; rod3(140 + 8 * cos(a), 28 + 8 * sin(a), 0, 140 + 4 * cos(a), 28 + 4 * sin(a), 9, 1, "#c9d2e6", METAL); }
    shape3(BALL, 140, 28, 17, 15, 15, 24, "#f4f6ff", METAL);
    shape3(CONE, 140, 28, 31, 10, 10, 9, "#ff5d5d");
    shape3(BALL, 139, 34.6, 19, 6, 3, 6, "#58c8f0", NEON);
    let x, y, a = along(w.at);
    if w.glad < 0 { fruit(w.item, x, y, 2 + 3.4 * w.lift + 0.4 * sin(t * 12) * w.lift * min(w.speed / 6, 1.0), 1, a); }
    else if glad < 0.8 { fruit(w.item, 134 + 5 * glad, 32 - 3 * glad, 5 + 24 * glad, 1 - glad, t * 6); }
    if w.glad >= 0 { burst3(140, 32, 18, w.glad / 0.9, 18, NAMES[w.item % 3], 14); }
    for h, i in w.crew { sprout(h, i, t, w.lift * 3); }
    finish3();
    let n = hands(true);
    if w.glad < 0 {
        // The count over the load, like a fraction: how many carry, over how many it needs.
        let sx = screen3(0, x, y, 24);
        let sy = screen3(1, x, y, 24);
        round_rect(sx - 8, sy - 10, 16, 14, 3, PANEL_INK);
        label_number(n, 0, sx, sy - 8.8, if n >= weight { "#7df7a8" } else { "#ff8d98" }, 5.4, 1);
        rect(sx - 4, sy - 3.4, 8, 0.6, "rgba(255,255,255,0.7)");
        label_number(weight, 0, sx, sy - 2.4, WHITE, 5.0, 1);
    }
    gauge("SPEED", w.speed / 18, 4, 3, 52, if w.speed > 0 { "#7df7a8" } else { "#ff8d98" });
    counter("HOME", w.home, 124, 3, 32);
}
