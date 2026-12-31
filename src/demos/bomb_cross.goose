namespace bomb_cross_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A blast walks outward from the bomb, one tile at a time, in four directions. A pillar stops it,
// a crate stops it and breaks, and another bomb goes off at once.

let LOOP = 20.0;
let S = 11.0;
let COLS = 13;
let ROWS = 8;
let FUSE = 2.4;
let PACE = 3.6;          // tiles per second

struct Bomb { x: i64 = 0, y: i64 = 0, left: f64 = -1 }
struct World {
    crate: u8[104] = [0; 104], hot: f64[104] = [-9.0; 104], bombs: Bomb[8] = [Bomb {}; 8],
    x: f64 = 0, y: f64 = 0, face: f64 = 0, walk: f64 = 0, going: f64 = 0, hurt: f64 = -9, broke: i64 = 0, chain: i64 = 0, last: f64 = -9, shake: f64 = -9,
}
var w = World {};

fn pillar(x: i64, y: i64) -> bool { return x % 2 == 1 && y % 2 == 1; }
fn inside(x: i64, y: i64) -> bool { return x >= 0 && x < COLS && y >= 0 && y < ROWS; }

fn start() {
    w = World {};
    for i in 104 {
        let x = i % COLS;
        let y = i / COLS;
        // Leave the corner free where the hero starts.
        if !pillar(x, y) && x + y > 2 && scenic_seed(i * 1.9 + 4) > 0.42 { w.crate[i] = 1; }
    }
    for c in 5 { w.crate[COLS * 2 + c] = 0; w.crate[c] = 0; }
    w.crate[COLS * 2 + 5] = 1; w.crate[COLS * 2 + 6] = 1; w.crate[5] = 1; w.crate[COLS + 4] = 1; w.crate[COLS * 3 + 4] = 1; w.crate[COLS * 4 + 4] = 1;
    w.crate[COLS] = 0; w.crate[COLS + 2] = 0; w.crate[COLS * 3] = 1; w.crate[COLS * 3 + 2] = 1;
}

fn blocked(x: f64, y: f64) -> bool {
    let cx = floor(x + 0.5) as i64;
    let cy = floor(y + 0.5) as i64;
    return !inside(cx, cy) || pillar(cx, cy) || w.crate[cy * COLS + cx] == 1;
}

recursive fn explode(at: i64, reach: i64, chain: bool) {
    let b = w.bombs[at];
    w.bombs[at].left = -1;
    let now = sim_time();
    w.chain = if now - w.last < 0.08 { w.chain + 1 } else { 1 };
    w.last = now; w.shake = now;
    w.hot[b.y * COLS + b.x] = now;
    for d in 4 {
        for n in 1..reach + 1 {
            let x = b.x + [1, -1, 0, 0][d] * n;
            let y = b.y + [0, 0, 1, -1][d] * n;
            if !inside(x, y) || pillar(x, y) { break; }
            w.hot[y * COLS + x] = now;
            if w.crate[y * COLS + x] == 1 { w.crate[y * COLS + x] = 0; w.broke += 1; break; }
            if chain { for i in 8 { if w.bombs[i].left > 0.05 && w.bombs[i].x == x && w.bombs[i].y == y { explode(i, reach, chain); } } }
        }
    }
}

fn step(ctrl: Pad, reach: i64, chain: bool) {
    let go = PACE * STEP;
    var moved = 0.0;
    // Walk along one axis at a time, and slide toward the middle of the lane on the other.
    if abs(ctrl.x) > 0.3 {
        let lane = floor(w.y + 0.5);
        let nx = w.x + ctrl.x * go;
        if !blocked(nx + ctrl.x * 0.45, lane) && !blocked(nx, lane) { w.x = nx; moved = go; w.y += clamp(lane - w.y, -go, go); }
        w.face += angle_delta(w.face, if ctrl.x > 0 { 0.0 } else { PI }) * 14 * STEP;
    } else if abs(ctrl.y) > 0.3 {
        let lane = floor(w.x + 0.5);
        let ny = w.y + ctrl.y * go;
        if !blocked(lane, ny + ctrl.y * 0.45) && !blocked(lane, ny) { w.y = ny; moved = go; w.x += clamp(lane - w.x, -go, go); }
        w.face += angle_delta(w.face, if ctrl.y > 0 { PI / 2 } else { -PI / 2 }) * 14 * STEP;
    }
    w.walk += moved * S;
    w.going += ((if moved > 0 { 1.0 } else { 0.0 }) - w.going) * 14 * STEP;
    let cx = floor(w.x + 0.5) as i64;
    let cy = floor(w.y + 0.5) as i64;
    if ctrl.action_pressed || ctrl.jump_pressed {
        var free = -1;
        for b, i in w.bombs { if b.left <= 0 { free = i; } else if b.x == cx && b.y == cy { free = -2; break; } }
        if free >= 0 { w.bombs[free] = Bomb { cx, cy, FUSE }; }
    }
    for i in 8 {
        if w.bombs[i].left <= 0 { continue; }
        w.bombs[i].left -= STEP;
        if w.bombs[i].left <= 0 { explode(i, reach, chain); }
    }
    if sim_time() - w.hot[cy * COLS + cx] < 0.3 && sim_time() - w.hurt > 1.5 { w.hurt = sim_time(); }
}

// Seconds, tile, and whether to leave a bomb on arrival.
let TOUR = [[0.6, 4, 0, 1], [2.0, 0, 0, 0], [3.2, 0, 1, 0], [5.0, 0, 2, 0], [5.6, 4, 2, 1], [7.2, 2, 2, 1], [8.0, 2, 0, 0], [8.9, 3, 0, 0], [9.2, 4, 0, 1], [9.9, 2, 0, 0], [10.6, 2, 1, 0], [12.6, 2, 2, 0], [13.3, 6, 2, 1], [14.8, 4, 2, 0], [15.4, 4, 3, 1], [15.9, 4, 2, 0], [16.4, 0, 2, 0], [17.8, 0, 1, 0]];
fn pilot(t: f64) -> Input {
    var at = -1;
    for i in 18 { if t >= TOUR[i][0] { at = i; } }
    if at < 0 { return Input {}; }
    let dx = TOUR[at][1] - w.x;
    let dy = TOUR[at][2] - w.y;
    if abs(dx) > 0.05 { return Input { x: if dx > 0 { 1.0 } else { -1.0 } }; }
    if abs(dy) > 0.05 { return Input { y: if dy > 0 { 1.0 } else { -1.0 } }; }
    // Only bomb a tile that has none yet.
    var here = false;
    for b in w.bombs { if b.left > 0 && abs(b.x - w.x) < 0.5 && abs(b.y - w.y) < 0.5 { here = true; } }
    let next = if at < 17 { TOUR[at + 1][0] } else { LOOP };
    return Input { action: TOUR[at][3] == 1 && !here && next - t > 0.12 };
}

fn at_x(c: f64) -> f64 { return 80 + (c - 6) * S; }
fn at_y(r: f64) -> f64 { return 55 + (r - 3.5) * S; }

export "bomb-cross" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let reach = number_control("reach", 3) as i64;
    let chain = toggle("chain");
    let shown = toggle("preview");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), reach, chain); }
    let t = sim_time();
    let jolt = max(0.0, 1 - (t - w.shake) / 0.3);
    scene3(t, 0, 1.0, 1.0, "#2a4a8c", "#5fa0d8", 80 + jolt * sin(t * 70), 52 + jolt * cos(t * 83), 0, 400);
    shape3(BLOCK, 80, 50, -9, 600, 500, 6, "#5bbf6a", GRAIN);
    paving3(at_x(-0.5), at_y(-0.5), COLS * S, ROWS * S, S, "#a5dd7d", "#98d271", "#b0e58a");
    for i in COLS + 2 { for s in 2 { shape3(BLOCK, at_x(i - 1.0), at_y(-1.0 + s * 9), 3, S - 0.4, S - 0.4, 8, if i % 2 == 0 { "#8f9bd0" } else { "#8290c8" }, GRAIN); } }
    for i in ROWS { for s in 2 { shape3(BLOCK, at_x(-1.0 + s * 14), at_y(i), 3, S - 0.4, S - 0.4, 8, if i % 2 == 0 { "#8290c8" } else { "#8f9bd0" }, GRAIN); } }
    for i in 104 {
        let x = i % COLS;
        let y = i / COLS;
        if pillar(x, y) {
            shape3(BLOCK, at_x(x), at_y(y), 4, S - 1, S - 1, 9, "#7d8ac4", GRAIN);
            shape3(BLOCK, at_x(x), at_y(y), 8.8, S - 2.6, S - 2.6, 1.4, "#a9b5e6", GRAIN);
        } else if w.crate[i] == 1 { crate3(at_x(x), at_y(y), 0, 8.6); }
        let age = t - w.hot[i];
        if age < 0.42 {
            // Fire that swells and goes out.
            let u = age / 0.42;
            let s = S * (0.5 + 1.6 * u) * (1 - u);
            for k in 3 { shape3(BALL, at_x(x) + 2 * sin(k * 2.1 + i), at_y(y) + 2 * cos(k * 2.1 + i), 4 + 5 * u * k, s, s, s, ["#fff6c4", "#ffc23d", "#ff6a2a"][k], NEON); }
            shape3(CUBE, at_x(x), at_y(y), 0.2, S * (1 - u), S * (1 - u), 0.6, "#ffd24a", NEON);
        }
    }
    for b in w.bombs {
        if b.left <= 0 { continue; }
        let x = at_x(b.x);
        let y = at_y(b.y);
        let beat = 1 + 0.09 * sin(b.left * b.left * 5);
        shape3(BALL, x, y, 4.2, 8.2 * beat, 8.2 * beat, 8.2 * beat, if b.left < 0.5 && (b.left * 14) as i64 % 2 == 0 { "#ff5a4a" } else { "#2b2f4e" }, METAL);
        shape3(DRUM, x, y, 8.6, 3, 3, 1.4, "#59627c", METAL);
        rod3(x, y, 9, x + 1.6, y, 11.4, 0.4, "#e8d8b0");
        shape3(GEM, x + 1.8, y, 11.8, 2.6, 2.6, 2.6, "#fff0a0", NEON, t * 20);
        if !shown { continue; }
        // Where the blast will reach.
        for d in 4 {
            for n in 1..reach + 1 {
                let cx = b.x + [1, -1, 0, 0][d] * n;
                let cy = b.y + [0, 0, 1, -1][d] * n;
                if !inside(cx, cy) || pillar(cx, cy) { break; }
                shape3(CUBE, at_x(cx), at_y(cy), 0.12, if d < 2 { S } else { 3.0 }, if d < 2 { 3.0 } else { S }, 0.4, "#ff7a4a", NEON);
                if w.crate[cy * COLS + cx] == 1 { break; }
            }
        }
    }
    var p = Pose {};
    p.phase = w.walk / STEP_LEN; p.stride = w.going; p.lean = 0.14 * w.going;
    let dizzy = max(0.0, 1 - (t - w.hurt) / 1.0);
    push3(at_x(w.x), at_y(w.y), 6 * dizzy * (1 - dizzy), w.face + dizzy * 9, 0, 0, 0.72);
    traveller3(p, if dizzy > 0.7 { "#ffffff" } else { "#f4f6ff" }, "#ff5d8f", "#4f7dff");
    pop3();
    finish3();
    counter("CRATES", w.broke, 4, 3, 40);
    if t - w.last < 1.2 && w.chain > 1 { counter("CHAIN", w.chain, 60, 3, 40, "#ff9f5a"); }
    counter("REACH", reach, 122, 3, 34, "#8fe8ff");
}
