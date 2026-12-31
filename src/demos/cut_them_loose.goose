namespace cut_them_loose_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Three of a colour pop. Then a second search starts at the ceiling and goes from bubble to
// bubble. Whatever it can't reach hangs on nothing, so it falls, and that is where the points are.

let LOOP = 28.0;
let COLS = 11;
let ROWS = 9;
let ALL = 99;
let D = 9.0;

struct Drop { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, c: i64 = -1, at: f64 = -9 }
struct World { cell: i64[99] = [-1; 99], drops: Drop[30] = [Drop {}; 30], next_drop: i64 = 0, aim: f64 = 0, ball: i64 = 0, next: i64 = 1, fly: bool = false, x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, seed: i64 = 9, popped: i64 = 0, fell: i64 = 0, shots: i64 = 0, wait: f64 = 0, last: f64 = -9, lost: i64 = 0 }
var w = World {};

fn cell_x(i: i64) -> f64 { return 80 + (i % COLS - 5) * D + (if (i / COLS) % 2 == 1 { D / 2 } else { 0.0 }) - D / 4; }
fn cell_y(i: i64) -> f64 { return 17 + (i / COLS) * D * 0.87; }
// The six neighbours; odd rows are shifted by half a bubble.
fn near(i: i64, k: i64) -> i64 {
    let r = i / COLS; let c = i % COLS; let o = r % 2;
    let x = c + [[1, -1, 0, -1, 0, -1], [1, -1, 0, 1, 0, 1]][o][k];
    let y = r + [0, 0, -1, -1, 1, 1][k];
    return if x < 0 || x >= COLS || y < 0 || y >= ROWS { -1 } else { y * COLS + x };
}

let HANG = ["RRBBYYGGRRB", "R..B.Y.G..B", ".R.BY..GB.B", ".G.YY..B..G", "..GR.R.BG.G", "..G..RY..G.", "...G..Y..R."];
fn start() {
    let a = w.popped; let b = w.fell; let s = w.shots;
    w = World {};
    for row, r in HANG { for c in COLS { let k = row[c]; w.cell[r * COLS + c] = if k == 'R' { 0 } else if k == 'B' { 1 } else if k == 'Y' { 2 } else if k == 'G' { 3 } else { -1 }; } }
    if sim_time() > 1 { w.popped = a; w.fell = b; w.shots = s; }
}

fn let_go(i: i64, up: f64) {
    w.drops[w.next_drop % 30] = Drop { cell_x(i), cell_y(i), (roll_dice(w.seed) - 0.5) * 24, up, w.cell[i], sim_time() };
    w.next_drop += 1;
    w.cell[i] = -1;
}

fn settle_at(i: i64, drops: bool) {
    w.cell[i] = w.ball;
    // First search: the same colour, starting from the new bubble.
    var stack = [0; 99]; var n = 1; var seen = [false; 99];
    var group = [0; 99]; var many = 0;
    stack[0] = i; seen[i] = true;
    while n > 0 {
        n -= 1; let a = stack[n]; group[many] = a; many += 1;
        for k in 6 { let b = near(a, k); if b >= 0 && !seen[b] && w.cell[b] == w.ball { seen[b] = true; stack[n] = b; n += 1; } }
    }
    if many < 3 { return; }
    for k in many { let_go(group[k], -34); }
    w.popped += many; w.last = sim_time(); w.lost = 0;
    if !drops { return; }
    // Second search: everything that is connected to the ceiling.
    seen = [false; 99]; n = 0;
    for c in COLS { if w.cell[c] >= 0 { seen[c] = true; stack[n] = c; n += 1; } }
    while n > 0 { n -= 1; let a = stack[n]; for k in 6 { let b = near(a, k); if b >= 0 && !seen[b] && w.cell[b] >= 0 { seen[b] = true; stack[n] = b; n += 1; } } }
    for k in ALL { if w.cell[k] >= 0 && !seen[k] { let_go(k, 0); w.fell += 1; w.lost += 1; } }
}

fn step(ctrl: Pad, drops: bool, speed: f64) {
    for &d in w.drops { if d.c >= 0 { d.vy += 150 * STEP; d.x += d.vx * STEP; d.y += d.vy * STEP; if d.y > 112 { d.c = -1; } } }
    w.wait -= STEP;
    w.aim = clamp(w.aim + ctrl.x * 1.3 * STEP, -1.25, 1.25);
    if !w.fly {
        if (ctrl.action_pressed || ctrl.jump_pressed) && w.wait <= 0 { w.fly = true; w.shots += 1; w.x = 80; w.y = 90; w.vx = speed * sin(w.aim); w.vy = -speed * cos(w.aim); }
        return;
    }
    for sub in 3 {
        w.x += w.vx * STEP / 3; w.y += w.vy * STEP / 3;
        if w.x < 32 { w.x = 32; w.vx = abs(w.vx); } if w.x > 128 { w.x = 128; w.vx = -abs(w.vx); }
        var stop = w.y < 17;
        for i in ALL { if w.cell[i] >= 0 && hypot(cell_x(i) - w.x, cell_y(i) - w.y) < D * 0.86 { stop = true; } }
        if !stop { continue; }
        // Snap to the closest empty place.
        var best = -1; var close = 99.0;
        for i in ALL { if w.cell[i] < 0 { let d = hypot(cell_x(i) - w.x, cell_y(i) - w.y); if d < close { close = d; best = i; } } }
        w.fly = false; w.wait = 0.5;
        if best >= 0 { settle_at(best, drops); }
        w.ball = w.next; w.next = (roll_dice(w.seed) * 4) as i64;
        var left = 0; for c in w.cell { if c >= 0 { left += 1; } }
        if left < 9 || w.shots % 14 == 13 { start(); }
        return;
    }
}

// The replay tries every angle in its head and takes the one that pops the most.
fn guess(a: f64) -> f64 {
    var x = 80.0; var y = 90.0; var vx = sin(a); let vy = -cos(a);
    for n in 80 {
        x += vx * 2; y += vy * 2;
        if x < 32 || x > 128 { vx = -vx; }
        var hit = y < 17;
        for i in ALL { if w.cell[i] >= 0 && hypot(cell_x(i) - x, cell_y(i) - y) < D * 0.86 { hit = true; break; } }
        if !hit { continue; }
        var best = -1; var close = 99.0;
        for i in ALL { if w.cell[i] < 0 { let d = hypot(cell_x(i) - x, cell_y(i) - y); if d < close { close = d; best = i; } } }
        var same = 0;
        for k in 6 { let b = near(best, k); if b >= 0 && w.cell[b] == w.ball { same += 1; for j in 6 { let e = near(b, j); if e >= 0 && e != best && w.cell[e] == w.ball { same += 1; } } } }
        // High up is better: more can fall.
        return same * 10.0 + (if same >= 2 { 60 - y } else { 0.0 });
    }
    return 0;
}
var goal = 0.0;
var planned = -1;
fn pilot(t: f64) -> Input {
    if t < 0.1 { planned = -1; }
    if w.fly || w.wait > 0 || t < 0.8 { return Input {}; }
    if planned != w.shots { planned = w.shots; var most = -1.0; for k in 49 { let a = (k - 24) * 0.048; let v = guess(a); if v > most { most = v; goal = a; } } }
    let d = goal - w.aim;
    if abs(d) < 0.022 { return Input { action: (t % 0.2) < 0.1 }; }
    return Input { x: clamp(d * 12, -1, 1), .. };
}

let SKIN = ["#ff4b6a", "#3f9bff", "#ffc93c", "#43d07a"];
fn bubble(x: f64, y: f64, z: f64, c: i64, s: f64, t: f64) {
    shape3(BALL, x, y, z, D * s, D * s, D * s, SKIN[c], METAL);
    // A face for each colour, looking out.
    push3(x, y, z + D * 0.36 * s, 0, 0, 0, s);
    for k in 2 { shape3(BALL, k * 2.6 - 1.3, -0.3, 0.6, 1.5, 1.9, 1, "#ffffff"); shape3(BALL, k * 2.6 - 1.3, -0.1, 1.2, 0.8, 1.1, 0.6, "#22264a"); }
    shape3(BALL, -1.8, -2.4, 0, 1.6, 1, 1, "#ffffff", NEON);
    pop3();
}

export "cut-them-loose" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drops = toggle("drop");
    let speed = number_control("speed", 130);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); w.popped = 0; w.fell = 0; w.shots = 0; }
    for i in steps { step(tick(pilot(sim_time())), drops, speed); }
    let t = sim_time();
    scene3(t, 0, 1.12, 1.0, "#3a2a7a", "#8a5cc4", 80, 53, 0, 420);
    // A cave wall lying flat, with crystals at both sides.
    for i in 60 { let x = -20 + 200 * scenic_seed(i * 3.0); let y = -20 + 150 * scenic_seed(i * 3.0 + 1); if abs(x - 80) < 50 { continue; } shape3(ROCK, x, y, -4, 26, 22, 9, if i % 2 == 0 { "#5a48a0" } else { "#6450ac" }, GRAIN, i); }
    shape3(BLOCK, 80, 54, -4, 108, 118, 5, "#2f2a6a", GRAIN);
    for i in 24 { shape3(DRUM, 32 + 96 * scenic_seed(i * 5.0), 6 + 94 * scenic_seed(i * 5.0 + 1), -1.3, 3 + 7 * scenic_seed(i + 2.0), 3 + 7 * scenic_seed(i + 2.0), 0.3, "#3a3480"); }
    for s in 2 { let x = 80 + (s * 2 - 1) * 55.0; for k in 9 { shape3(BLOCK, x, 6 + k * 12.0, 2, 7, 11.4, 10, if k % 2 == 0 { "#ffb45c" } else { "#ff9a4d" }, GRAIN); shape3(BALL, x, 6 + k * 12.0, 7.4, 4, 4, 2, "#fff0c4"); } }
    for k in 10 { shape3(BLOCK, 30 + k * 11.2, 9, 2, 10.6, 7, 10, if k % 2 == 0 { "#ff9a4d" } else { "#ffb45c" }, GRAIN); }
    for k in 8 { let s = k % 2 * 2 - 1.0; push3(80 + s * (67 + 6 * scenic_seed(k + 1.0)), 16 + k * 10.0, 0, k, 0.4); shape3(CONE, 0, 0, 7, 6, 6, 16, ["#7ff0ff", "#ff9ad0", "#c8a0ff"][k % 3], METAL); shape3(CONE, 4, 2, 4, 4, 4, 10, ["#7ff0ff", "#ff9ad0", "#c8a0ff"][k % 3], METAL); pop3(); }
    // The strings that hold: a line from every bubble to a neighbour above.
    for i in ALL {
        if w.cell[i] < 0 { continue; }
        for k in 2 { let b = near(i, 2 + k); if b >= 0 && w.cell[b] >= 0 { rod3(cell_x(i), cell_y(i), 3, cell_x(b), cell_y(b), 3, 1.7, "#fff0c4"); } }
        bubble(cell_x(i), cell_y(i), 5 + 0.3 * sin(t * 3 + i), w.cell[i], 0.97, t);
    }
    for d in w.drops { if d.c >= 0 { let pop = d.vy < 0 && t - d.at < 0.2; if pop { burst3(d.x, d.y, 7, (t - d.at) / 0.2, 9, SKIN[d.c], 7); } bubble(d.x, d.y, 8, d.c, if pop { 1.15 } else { 0.9 }, t); } }
    // The launcher with the line of flight.
    if !w.fly {
        var x = 80.0; var y = 90.0; var vx = sin(w.aim);
        for k in 70 { x += vx * 1.6; y -= cos(w.aim) * 1.6; if x < 32 || x > 128 { vx = -vx; } var hit = y < 17; for i in ALL { if w.cell[i] >= 0 && hypot(cell_x(i) - x, cell_y(i) - y) < D * 0.86 { hit = true; break; } } if hit { break; } if (k + (t * 12) as i64) % 4 == 0 && k > 5 { shape3(BALL, x, y, 5, 1.5, 1.5, 1.5, "#ffffff", NEON); } }
        bubble(80, 90, 6, w.ball, 1, t);
    } else { bubble(w.x, w.y, 6, w.ball, 1, t); }
    push3(80, 92, 2, w.aim); for k in 2 { shape3(BLOCK, k * 11 - 5.5, 0, 1, 2.4, 17, 4, "#ffd24a", METAL); } shape3(WEDGE, 0, -13, 1, 6, 5, 3, "#ff4b5c", 0, PI); pop3();
    shape3(DRUM, 80, 95, 0, 26, 18, 4, "#8a5a34", GRAIN); bubble(98, 95, 4, w.next, 0.8, t);
    // Two little helpers turn the wheel.
    slime3(62, 95, 0, -0.6, 1.0, 0.12 * sin(t * 6), "#6fe0c0");
    finish3();
    counter("POPPED", w.popped, 2, 3, 31, "#c9d2f4");
    counter("FELL", w.fell, 2, 14, 31, "#7df7a8");
    if t - w.last < 1.2 && w.lost > 0 { counter("CUT LOOSE", w.lost, 57, 44, 46, "#ffe27a"); }
}
