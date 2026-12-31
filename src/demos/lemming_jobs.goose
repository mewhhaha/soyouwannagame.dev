namespace lemming_jobs_lesson;
import stage;
import kit;
import sideview;
import playset;
import std;
import math;

// Every walker runs the same few rules: walk, climb a small step, turn at a wall, fall off an edge.
// A job is one more rule for a while. Nobody looks ahead, so the crowd is only as safe as the ground.

let LOOP = 32.0;
let COLS = 80;
let ROWS = 50;
let MOST = 12;
let TICK = 0.1;          // everybody moves one cell per tick

let WALK = 0;
let FALL = 1;
let BLOCKS = 2;
let BUILD = 3;
let DIG = 4;
let SPLAT = 5;
let HOME = 6;

struct Walker { x: i64 = 0, y: i64 = 0, px: i64 = 0, py: i64 = 0, way: i64 = 1, job: i64 = 6, n: i64 = 0, fell: i64 = 0, at: f64 = -9 }
struct World { crowd: Walker[12] = [Walker {}; 12], out: i64 = 0, acc: f64 = 0, home: i64 = 0, lost: i64 = 0, dug: f64 = -9, dx: f64 = 0, dy: f64 = 0 }
var w = World {};
var dirt: u8[4000] = [0; 4000];

fn fill(x: i64, y: i64, wide: i64, tall: i64, kind: u8) {
    for j in tall { for i in wide { if x + i >= 0 && x + i < COLS && y + j >= 0 && y + j < ROWS { dirt[(y + j) * COLS + x + i] = kind; } } }
}
fn solid(x: i64, y: i64) -> bool {
    if x < 0 || x >= COLS { return true; }
    if y < 0 || y >= ROWS { return false; }
    return dirt[y * COLS + x] != 0;
}

fn start() {
    w = World {};
    for i in 4000 { dirt[i] = 0; }
    fill(0, 18, 34, 11, 1);
    fill(45, 14, 35, 11, 1);
    fill(75, 0, 5, 25, 1);
    fill(0, 43, 80, 7, 1);
    fill(75, 30, 5, 14, 1);
    fill(0, 34, 3, 10, 1);
    // A few humps, low enough to step over.
    fill(14, 17, 8, 1, 1); fill(16, 16, 5, 1, 1); fill(54, 13, 9, 1, 1); fill(40, 42, 12, 1, 1); fill(43, 41, 6, 1, 1);
}

fn lead() -> i64 {
    for c, i in w.crowd { if i < w.out && (c.job == WALK || c.job == FALL) { return i; } }
    return -1;
}

fn move(i: i64, climb: i64) {
    var c .= w.crowd[i];
    c.px = c.x; c.py = c.y;
    if c.job == HOME || c.job == SPLAT { return; }
    if c.job == BLOCKS {
        c.n -= 1;
        if c.n <= 0 { c.job = WALK; }
        return;
    }
    // Nothing underfoot: fall, whatever the job was.
    if !solid(c.x, c.y + 1) && !solid(c.x, c.y + 2) {
        if c.job != FALL { c.job = FALL; c.fell = 0; }
        c.y += 2; c.fell += 2;
        if c.y > ROWS + 4 { c.job = SPLAT; w.lost += 1; c.at = -9; }
        return;
    }
    if !solid(c.x, c.y + 1) { c.y += 1; return; }
    if c.job == FALL {
        if c.fell > 34 { c.job = SPLAT; c.at = sim_time(); w.lost += 1; return; }
        c.job = WALK;
    }
    if c.job == DIG {
        c.n += 1;
        if c.n % 3 == 0 {
            for k in 7 { if c.x + k - 3 >= 0 && c.x + k - 3 < COLS && c.y + 1 < ROWS { dirt[(c.y + 1) * COLS + c.x + k - 3] = 0; } }
            c.y += 1;
            w.dug = sim_time(); w.dx = c.x * 2 + 1; w.dy = c.y * 2;
        }
        return;
    }
    if c.job == BUILD {
        c.n += 1;
        if c.n % 4 == 0 {
            // A plank in front, then one step up onto it.
            fill(if c.way > 0 { c.x + 1 } else { c.x - 3 }, c.y, 3, 1, 2);
            c.x += c.way * 2; c.y -= 1;
            if c.n >= 28 || solid(c.x + c.way * 2, c.y) { c.job = WALK; }
        }
        return;
    }
    // Somebody blocking the way counts as a wall.
    let nx = c.x + c.way;
    for b, k in w.crowd { if k < w.out && b.job == BLOCKS && abs(b.y - c.y) < 4 && abs(b.x - nx) < 3 && (b.x - c.x) * c.way > 0 { c.way = -c.way; return; } }
    for up in climb + 1 {
        if !solid(nx, c.y - up) { c.x = nx; c.y -= up; return; }
    }
    c.way = -c.way;
}

fn step(ctrl: Pad, was: Input, climb: i64, crowd: i64) {
    let now = sim_time();
    if w.out < crowd && now > 0.6 + w.out * 1.1 { w.crowd[w.out] = Walker { x: 7, y: 6, px: 7, py: 6, job: FALL, .. }; w.out += 1; }
    let l = lead();
    if l >= 0 && w.crowd[l].job == WALK {
        if ctrl.jump_pressed { w.crowd[l].job = BUILD; w.crowd[l].n = 0; }
        if ctrl.action_pressed { w.crowd[l].job = DIG; w.crowd[l].n = 0; }
        if ctrl.y > 0 && was.y <= 0 { w.crowd[l].job = BLOCKS; w.crowd[l].n = 40; }
    }
    w.acc += STEP;
    if w.acc < TICK { return; }
    w.acc -= TICK;
    for i in w.out {
        move(i, climb);
        var c .= w.crowd[i];
        if c.job == WALK && abs(c.x - 10) <= 1 && c.y > 38 { c.job = HOME; c.at = now; w.home += 1; }
    }
}

// The replay gives three orders, each when somebody stands in the right spot.
fn pilot() -> Input {
    let l = lead();
    if l < 0 { return Input {}; }
    let c = w.crowd[l];
    if l == 0 && c.job == WALK {
        if c.x >= 32 && c.x < 34 && c.y == 17 { return Input { jump: true }; }
        if c.x == 60 && c.y < 20 && c.way > 0 { return Input { action: true }; }
    }
    if l == 1 && c.job == WALK && c.x == 28 && c.way > 0 && w.crowd[0].job == BUILD { return Input { y: 1 }; }
    return Input {};
}

export "lemming-jobs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let climb = number_control("climb", 2) as i64;
    let crowd = number_control("crowd", 9) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev; step(tick(pilot()), was, climb, crowd); }
    let t = sim_time();
    side3(t, 0.2, "#2b3f7a", "#7a6fb8");
    // A cave with a glow at the back, crystals and roots.
    for i in 14 { let s = scenic_seed(i * 3.0); shape3(ROCK, i * 14.0 - 12, -60 - 14 * s, 20 + 60 * scenic_seed(i + 9.0), 40, 24, 50 + 20 * s, if i % 2 == 0 { "#4a4f94" } else { "#565aa4" }, GRAIN, i); }
    for i in 12 { let x = i * 15.0 - 4; let s = scenic_seed(i + 4.0); shape3(PEAK, x, -34, 8 + 12 * s, 7, 7, 22 + 20 * s, "#6f6cc0", GRAIN, i); shape3(PEAK, x + 6, -30, 102 - 6 * s, 9, 9, 24 + 14 * s, "#4d4a8c", GRAIN, i, PI); }
    for i in 8 { let x = [22.0, 40.0, 78.0, 96.0, 118.0, 134.0, 60.0, 108.0][i]; let z = [36.0, 30.0, 40.0, 34.0, 42.0, 24.0, 58.0, 20.0][i]; for k in 3 { shape3(GEM, x + k * 3 - 3, -20, z + 3 * (k % 2), 3, 3, 9 - k, ["#6ff0e0", "#ff8ad0", "#ffd76a"][i % 3], NEON, 0, 0, k * 0.4 - 0.4); } }
    find_slabs(dirt[..], COLS, ROWS, 6);
    for i in slab_count {
        let s = slabs[i];
        let x = (s.x + s.w / 2.0) * 2;
        let z = high((s.y + s.h / 2.0) * 2);
        if s.kind == 2 { shape3(BLOCK, x, 0, z, s.w * 2, 9, s.h * 2, "#ffc46a", GRAIN); continue; }
        shape3(CUBE, x, 0, z, s.w * 2, 24, s.h * 2, if (s.y / 6) % 2 == 0 { "#b06a4c" } else { "#a56046" }, GRAIN);
    }
    // Turf wherever there is air above, in short runs.
    for r in 1..ROWS {
        var from = -1;
        for c in COLS + 1 {
            let top = c < COLS && dirt[r * COLS + c] == 1 && dirt[(r - 1) * COLS + c] != 1;
            if top && from < 0 { from = c; }
            if from >= 0 && (!top || c - from >= 9) { shape3(ROUND, (from + c), 1, high(r * 2) - 1.2, (c - from) * 2 + 0.6, 25, 3.4, if (from + r) % 2 == 0 { "#74d46a" } else { "#66c65f" }, GRAIN); from = if top { c } else { -1 }; }
        }
    }
    // The hatch they drop from, and the door home.
    push3(15, 0, 90);
    shape3(BLOCK, 0, -2, 4, 17, 14, 5, "#8a5a3c", GRAIN);
    for s in 2 { push3((s * 2 - 1.0) * 8, 0, 2, 0, 0, (s * 2 - 1.0) * 1.1); shape3(BLOCK, (s * 2 - 1.0) * -3.5, 0, 0, 7.6, 11, 1.4, "#c98c4e", GRAIN); pop3(); }
    pop3();
    push3(21, -6, high(86));
    shape3(BLOCK, 0, 0, 8, 15, 5, 16, "#8d93c8", GRAIN);
    shape3(BLOCK, 0, 2.2, 7, 9, 2, 13, "#fff0b0", NEON);
    for s in 2 { rod3((s * 2 - 1.0) * 7, 4, 0, (s * 2 - 1.0) * 7, 4, 18, 0.9, "#e0a05c"); shape3(CONE, (s * 2 - 1.0) * 7, 4, 20 + sin(t * 11 + s), 3.4, 3.4, 6, "#ffb03d", NEON); }
    pop3();
    side_light(21, 8, high(76), 34);
    let u = w.acc / TICK;
    let l = lead();
    for i in w.out {
        let c = w.crowd[i];
        if c.job == SPLAT { if c.at > 0 { burst3(c.x * 2 + 1, 4, high(c.y * 2) + 2, (t - c.at) / 0.6, 14, "#ff8ad0", 12); } continue; }
        if c.job == HOME { burst3(21, 4, high(80), (t - c.at) / 0.5, 11, "#fff0a0", 9); continue; }
        let x = (c.px + (c.x - c.px) * u) * 2 + 1;
        let z = high((c.py + (c.y - c.py) * u) * 2 + 2);
        let phase = if c.job == WALK { (c.x + u * c.way) * 1.4 } else if c.job == BUILD { t * 14 } else { 0.0 };
        let face = if c.job == DIG { PI / 2 } else if c.job == BLOCKS { PI / 2 } else if c.way > 0 { 0.5 } else { PI - 0.5 };
        peg3(x, 2, z - (if c.job == DIG { abs(sin(t * 18)) } else { 0.0 }), face, phase, if c.job == BLOCKS { "#ff6a5a" } else { "#4f7dff" }, "#5fe07a", 0.82);
        if c.job == BLOCKS { for s in 2 { rod3(x + (s * 2 - 1.0) * 1.6, 3, z + 5, x + (s * 2 - 1.0) * 5.6, 3, z + 6, 0.8, "#ff6a5a"); } }
        if c.job == FALL && c.fell > 8 { shape3(BALL, x, 2, z + 15, 11, 9, 6, "#ffd24a"); rod3(x - 4, 2, z + 14, x, 2, z + 7, 0.2, "#ffffff"); rod3(x + 4, 2, z + 14, x, 2, z + 7, 0.2, "#ffffff"); }
        if i == l { shape3(CONE, x, 3, z + 13 + sin(t * 6), 4, 3, 4, "#fff6c4", NEON, 0, 0, PI); }
    }
    if t - w.dug < 0.3 { burst3(w.dx, 8, high(w.dy), (t - w.dug) / 0.3, 7, "#d89a6a", 7); }
    finish_side3();
    for i in w.out {
        let c = w.crowd[i];
        if c.job == BUILD || c.job == DIG || c.job == BLOCKS { floating(if c.job == BUILD { "BUILD" } else if c.job == DIG { "DIG" } else { "BLOCK" }, side_x(c.x * 2 + 1), c.y * 2 - 14, "#ffe27a", 3.4); }
    }
    counter("HOME", w.home, 38, 3, 34, "#7df7a8");
    counter("LOST", w.lost, 76, 3, 34, if w.lost > 0 { "#ff8d98" } else { "#c9d2f4" });
}
