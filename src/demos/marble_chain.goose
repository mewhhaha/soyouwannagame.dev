namespace marble_chain_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// A marble doesn't know where it is on the table. It only knows how far along the groove it is.
// The last one pushes, and every other one stands one marble's width ahead of the one behind it.

let LOOP = 30.0;
let WIDE = 7.0;
let MOST = 48;

struct World { s: f64[48] = [0; 48], c: i64[48] = [0; 48], n: i64 = 0, seed: i64 = 12, aim: f64 = -1.2, ball: i64 = 0, next: i64 = 1, fly: bool = false, bx: f64 = 0, by: f64 = 0, vx: f64 = 0, vy: f64 = 0, popped: i64 = 0, shots: i64 = 0, pop_x: f64[8] = [0; 8], pop_y: f64[8] = [0; 8], pop_c: i64[8] = [0; 8], pop_t: f64 = -9, pop_n: i64 = 0, combo: i64 = 0, link: i64 = -1, over: f64 = -9, best: i64 = 0, wait: f64 = 0 }
var w = World {};

// The groove: a spiral round the middle, 0 at the start.
let TURNS = 2.1;
let TRACK = 460.0;
fn groove(s: f64) -> f64, f64 {
    let u = clamp(s / TRACK, -0.06, 1);
    // Outer rounds are longer, so equal steps need less angle there.
    let v = 1 - sqrt(max(0.0, 1 - u * 0.84));
    let a = -2.6 + v / (1 - sqrt(0.16)) * TURNS * 2 * PI;
    let r = 1 - v * 0.92;
    return 80 + 67 * r * cos(a), 55 + 41 * r * sin(a);
}

fn start() {
    let seed = w.seed;
    w = World { seed: seed, .. };
    w.n = 30;
    for i in w.n { w.s[i] = i * WIDE - 150; w.c[i] = (roll_dice(w.seed) * 4) as i64; if i > 0 && roll_dice(w.seed) < 0.42 { w.c[i] = w.c[i - 1]; } if i > 1 && w.c[i] == w.c[i - 1] && w.c[i] == w.c[i - 2] { w.c[i] = (w.c[i] + 1) % 4; } }
}

fn check(at: i64, pulls: bool) -> bool {
    // Count the same colour to both sides, as long as they touch.
    var a = at; var b = at;
    while a > 0 && w.c[a - 1] == w.c[at] && w.s[a] - w.s[a - 1] < WIDE + 0.6 { a -= 1; }
    while b < w.n - 1 && w.c[b + 1] == w.c[at] && w.s[b + 1] - w.s[b] < WIDE + 0.6 { b += 1; }
    let many = b - a + 1;
    if many < 3 { return false; }
    w.pop_n = min(many, 8); w.pop_t = sim_time(); w.popped += many; w.combo += 1; w.best = max(w.best, w.combo);
    for k in w.pop_n { let x, y = groove(w.s[a + k]); w.pop_x[k] = x; w.pop_y[k] = y; w.pop_c[k] = w.c[a + k]; }
    var i = a;
    while i + many < w.n { w.s[i] = w.s[i + many]; w.c[i] = w.c[i + many]; i += 1; }
    w.n -= many;
    // Two equal colours across the new gap pull together.
    w.link = if pulls && a > 0 && a < w.n && w.c[a - 1] == w.c[a] { a } else { -1 };
    return true;
}

fn insert(at: i64, s: f64, c: i64) {
    if w.n >= MOST { return; }
    var i = w.n;
    while i > at { w.s[i] = w.s[i - 1]; w.c[i] = w.c[i - 1]; i -= 1; }
    w.s[at] = s; w.c[at] = c; w.n += 1;
}

fn step(ctrl: Pad, speed: f64, pulls: bool) {
    let now = sim_time();
    if w.over > 0 { if now - w.over > 2 { start(); } return; }
    if w.n < 9 && now - w.pop_t > 1.6 { let p = w.popped; let s = w.shots; let b = w.best; let k = w.seed; start(); w.popped = p; w.shots = s; w.best = b; w.seed = k; }
    // Only the last marble has a motor. It pushes the ones in front when they touch.
    w.s[0] += speed * (if w.s[0] < -10 { 6.0 } else { 1.0 }) * STEP;
    for i in w.n - 1 { if w.s[i + 1] < w.s[i] + WIDE { w.s[i + 1] = min(w.s[i] + WIDE, w.s[i + 1] + 60 * STEP); } }
    if w.link > 0 && w.link < w.n && pulls {
        // The front part rolls back, faster and faster, until it hits.
        let gap = w.s[w.link] - w.s[w.link - 1] - WIDE;
        if gap > 0.4 { let v = min(gap, (26 + 40 * (now - w.pop_t)) * STEP); var i = w.link; while i < w.n { if i > w.link && w.s[i] - w.s[i - 1] > WIDE + v + 2 { break; } w.s[i] -= v; i += 1; } }
        else { let at = w.link; w.link = -1; if !check(at, pulls) { w.combo = 0; } }
    } else if w.link < 0 && now - w.pop_t > 1 { w.combo = 0; }
    if w.n > 0 && w.s[w.n - 1] > TRACK - 6 { w.over = now; return; }
    w.aim += ctrl.x * 2.2 * STEP; w.wait -= STEP;
    if (ctrl.action_pressed || ctrl.jump_pressed) && !w.fly && w.wait <= 0 { w.fly = true; w.bx = 80 + 9 * cos(w.aim); w.by = 55 + 9 * sin(w.aim); w.vx = 135 * cos(w.aim); w.vy = 135 * sin(w.aim); w.shots += 1; }
    if ctrl.y != 0 && !w.fly && w.wait <= 0 { let k = w.ball; w.ball = w.next; w.next = k; w.wait = 0.3; }
    if !w.fly { return; }
    w.bx += w.vx * STEP; w.by += w.vy * STEP;
    var hit = -1; var near = WIDE * 0.92;
    for i in w.n { if w.s[i] < 0 { continue; } let x, y = groove(w.s[i]); let d = hypot(x - w.bx, y - w.by); if d < near { near = d; hit = i; } }
    if hit >= 0 {
        // In front of or behind the marble it touched: whichever side is closer.
        let ax, ay = groove(w.s[hit] + 2); let bx, by = groove(w.s[hit] - 2);
        let ahead = hypot(ax - w.bx, ay - w.by) < hypot(bx - w.bx, by - w.by);
        let at = if ahead { hit + 1 } else { hit };
        insert(at, w.s[hit] + (if ahead { WIDE } else { 0.0 }), w.ball);
        if w.link >= at { w.link += 1; }
        // Make room at once for the check, the push does the rest.
        for i in w.n - 1 { if w.s[i + 1] < w.s[i] + WIDE { w.s[i + 1] = w.s[i] + WIDE; } }
        w.fly = false; w.wait = 0.25; w.ball = w.next; w.next = (roll_dice(w.seed) * 4) as i64;
        let _ = check(at, pulls);
    } else if abs(w.bx - 80) > 90 || abs(w.by - 55) > 60 { w.fly = false; w.ball = w.next; w.next = (roll_dice(w.seed) * 4) as i64; }
}

fn pilot(t: f64) -> Input {
    if t < 2.6 || w.fly || w.wait > 0 || w.link > 0 { return Input {}; }
    // Look for a pair of the loaded colour that can be hit from the middle.
    var best = -1; var close = 99.0;
    for i in w.n - 1 {
        if w.s[i] < 12 || w.c[i] != w.ball || w.c[i + 1] != w.ball { continue; }
        let x, y = groove(w.s[i] + 3.5);
        let a = atan2(y - 55, x - 80);
        var free = true;
        for k in w.n { if k == i || k == i + 1 || w.s[k] < 0 { continue; } let u, v = groove(w.s[k]); let along = (u - 80) * cos(a) + (v - 55) * sin(a); let off = abs((v - 55) * cos(a) - (u - 80) * sin(a)); if along > 0 && along < hypot(x - 80, y - 55) - 3 && off < 6.4 { free = false; } }
        let d = abs(angle_delta(w.aim, a));
        if free && d < close { close = d; best = i; }
    }
    if best < 0 { return Input { y: if (t % 0.7) < 0.1 { 1.0 } else { 0.0 }, .. }; }
    let x, y = groove(w.s[best] + 3.5);
    let d = angle_delta(w.aim, atan2(y - 55, x - 80));
    if abs(d) < 0.05 { return Input { action: (t % 0.2) < 0.1 }; }
    return Input { x: clamp(d * 9, -1, 1), .. };
}

let GLASS = ["#ff4b5c", "#3f9bff", "#ffc93c", "#43d07a"];
fn marble(x: f64, y: f64, z: f64, c: i64, roll: f64) {
    push3(x, y, z, 0, 0, roll);
    shape3(BALL, 0, 0, 0, WIDE, WIDE, WIDE, GLASS[c], METAL);
    shape3(DRUM, 0, 0, 0, WIDE * 1.01, WIDE * 1.01, 1.2, "#ffffff", 0, 0.5, 0.9);
    pop3();
}

export "marble-chain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 5);
    let pulls = toggle("pull");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w.seed = 12; start(); }
    for i in steps { step(tick(pilot(sim_time())), speed, pulls); }
    let t = sim_time();
    scene3(t, 0, 1.02, 1.0, "#3f7a5a", "#c8e8b0", 80, 54, 0, 420);
    shape3(BLOCK, 80, 50, -6, 700, 600, 8, "#5f9f58", GRAIN);
    shape3(ROUND, 80, 55, 0.4, 158, 98, 3, "#c9b48c", GRAIN); shape3(ROUND, 80, 55, 1.2, 152, 92, 2.6, "#d8c69c", GRAIN);
    for i in 130 { let x, y = groove(i * TRACK / 129); shape3(DRUM, x, y, 2.2, 9.4, 9.4, 0.9, if i % 2 == 0 { "#8a7452" } else { "#94805c" }); }
    // Jungle around the stone, a skull at the end.
    for i in 26 { let a = i * 0.2417; let x = 80 + 86 * cos(a) * (1 + 0.1 * scenic_seed(i + 3.0)); let y = 54 + 57 * sin(a) * (1 + 0.1 * scenic_seed(i + 6.0)); if y < 6 { continue; } if i % 2 == 0 { for k in 6 { let b = k * 1.05 + i; rod3(x, y, 0, x + 7 * cos(b), y + 7 * sin(b), 5, 2, if k % 2 == 0 { "#3f8f3c" } else { "#55ab48" }); } shape3(BALL, x, y, 4, 4, 4, 4, ["#ff6f9a", "#ffc93c", "#b98cff"][i % 3]); } else { shape3(ROCK, x, y, 1, 9, 7, 7, "#a8a090", GRAIN, i); } }
    let ex, ey = groove(TRACK);
    push3(ex, ey, 3, 0, 0, 0, if w.over > 0 { 1.5 + 0.2 * sin(t * 20) } else { 1.0 });
    shape3(DRUM, 0, 0, 0, 13, 13, 2, "#4a3a2c"); shape3(BALL, 0, 0, 2, 9, 9, 5, "#ffd24a", METAL); for k in 2 { shape3(BALL, k * 4 - 2.0, 0.6, 4.2, 2.4, 2.4, 1, "#2b1a10"); } shape3(CUBE, 0, 3.4, 3.8, 3.4, 1.2, 1, "#2b1a10");
    pop3();
    for i in w.n { if w.s[i] > -14 { let x, y = groove(w.s[i]); marble(x, y, 5.4, w.c[i], w.s[i] / 3.5); } }
    if w.link > 0 && w.link < w.n && pulls { let x, y = groove(w.s[w.link]); let u, v = groove(w.s[w.link - 1]); for k in 5 { let q = (k + (t * 4) % 1) / 5; shape3(BALL, x + (u - x) * q, y + (v - y) * q, 9, 1.4, 1.4, 1.4, "#ffffff", NEON); } }
    let age = t - w.pop_t;
    if age < 0.45 { for k in w.pop_n { burst3(w.pop_x[k], w.pop_y[k], 6, age / 0.45, 8, GLASS[w.pop_c[k]], 7); } }
    // A stone frog that spits marbles.
    let kick = if w.fly { 0.8 } else { 0.0 };
    push3(80, 55, 3, w.aim, 0, 0, 1);
    shape3(DRUM, 0, 0, -0.4, 21, 21, 1.4, "#b8a680", GRAIN);
    shape3(BALL, -1.6 - kick, 0, 3.4, 15, 14, 8, "#5fb070", GRAIN); shape3(BALL, 4 - kick, 0, 3, 9, 11, 5.4, "#7fcf88");
    for k in 2 { let m = k * 2 - 1.0; shape3(BALL, 1.6, m * 4.6, 7.4, 4.6, 4.6, 4.6, "#7fcf88"); shape3(BALL, 2.8, m * 4.8, 8, 2.9, 3, 3.2, "#fff6c4"); shape3(BALL, 3.9, m * 4.8, 8.4, 1.4, 1.4, 1.8, "#22264a"); shape3(BALL, -5, m * 7, 1.4, 8, 4.6, 3, "#4f9f60", GRAIN); }
    pop3();
    if !w.fly { marble(80 + 9.4 * cos(w.aim), 55 + 9.4 * sin(w.aim), 6.4, w.ball, 0); for k in 9 { let d = 18 + k * 6.0 + (t * 14) % 6; shape3(BALL, 80 + d * cos(w.aim), 55 + d * sin(w.aim), 8, 1.1, 1.1, 1.1, "#ffffff", NEON); } }
    else { marble(w.bx, w.by, 6, w.ball, t * 10); }
    push3(80 - 5 * cos(w.aim), 55 - 5 * sin(w.aim), 8, 0, 0, 0, 0.55); marble(0, 0, 0, w.next, 0); pop3();
    finish3();
    counter("POPPED", w.popped, 4, 3, 38, "#7df7a8");
    counter("SHOTS", w.shots, 46, 3, 32);
    counter("BEST CHAIN", w.best, 110, 3, 46, "#ffe27a");
    if w.combo > 1 && age < 1 { plate("PULLED TOGETHER", 54, 14, 52, "#ffe27a"); }
    if w.over > 0 { plate("TOO LATE", 58, 44, 44, "#ff8d98"); }
}
