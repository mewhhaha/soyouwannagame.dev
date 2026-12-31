namespace wall_kicks_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// A turn that doesn't fit is tried again a little to the side. The game walks down a list of five
// small moves and takes the first one that is free.

let LOOP = 21.0;
let COLS = 10;
let ROWS = 16;
let S = 5.5;             // the size of a cell on the stage
let X0 = 34.0;
let Y0 = 8.0;

// The cells of each piece in its first turn, inside a 3 by 3 square. Kinds: T, J, L, S, Z.
let SHAPES = [[0, 1, 1, 1, 2, 1, 1, 0], [0, 0, 0, 1, 1, 1, 2, 1], [2, 0, 0, 1, 1, 1, 2, 1], [1, 0, 2, 0, 0, 1, 1, 1], [0, 0, 1, 0, 1, 1, 2, 1]];
// The five tries for a turn to the right out of each of the four turns: across, then down.
let KICKS = [[0, 0, -1, 0, -1, -1, 0, 2, -1, 2], [0, 0, 1, 0, 1, 1, 0, -2, 1, -2],
             [0, 0, 1, 0, 1, -1, 0, 2, 1, 2], [0, 0, -1, 0, -1, 1, 0, -2, -1, -2]];

struct World {
    grid: u8[160] = [0; 160],
    kind: i64 = 0, turn: i64 = 0, x: i64 = 4, y: i64 = 0, fall: f64 = 0, rest: f64 = 0, slide: f64 = 0, count: i64 = 0,
    tried: i64 = 0, won: i64 = -1, at: f64 = -9, fx: i64 = 0, fy: i64 = 0, from: i64 = 0, lines: i64 = 0, clear: f64 = -9,
    spin: f64 = 0,
}
var w = World {};

// Turn a cell of the 3 by 3 square to the right, `turn` times.
fn cell(kind: i64, turn: i64, i: i64) -> i64, i64 {
    var x = SHAPES[kind][i * 2];
    var y = SHAPES[kind][i * 2 + 1];
    for n in turn { let k = x; x = 2 - y; y = k; }
    return x, y;
}

fn fits(kind: i64, turn: i64, px: i64, py: i64) -> bool {
    for i in 4 {
        let cx, cy = cell(kind, turn, i);
        let x = px + cx;
        let y = py + cy;
        if x < 0 || x >= COLS || y >= ROWS { return false; }
        if y >= 0 && w.grid[y * COLS + x] != 0 { return false; }
    }
    return true;
}

let ORDER = [0, 0, 1, 2, 3, 4, 0, 1];
fn spawn() {
    w.kind = ORDER[w.count % 8];
    w.turn = if w.count == 0 { 1 } else { 0 };
    w.x = if w.count == 0 { 1 } else { 4 };
    w.y = 0; w.rest = 0; w.fall = 0;
    w.count += 1;
}

fn start() {
    w = World {};
    // A stack with a hole that only a turn can reach.
    let rows = ["..........", ".......XX.", "XXXXX..XXX", "XXXXX...XX", "XXXXXX.XXX", "XXXXXXX.XX"];
    for r in 6 { for c in COLS { w.grid[(ROWS - 6 + r) * COLS + c] = if rows[r][c] == 'X' { 6 } else { 0 }; } }
    spawn();
}

fn turn_right(kicks: bool) {
    let next = (w.turn + 1) % 4;
    w.at = sim_time(); w.fx = w.x; w.fy = w.y; w.from = w.turn; w.won = -1; w.tried = 0;
    for i in if kicks { 5 } else { 1 } {
        w.tried = i + 1;
        let nx = w.x + KICKS[w.turn][i * 2];
        let ny = w.y + KICKS[w.turn][i * 2 + 1];
        if fits(w.kind, next, nx, ny) {
            w.x = nx; w.y = ny; w.turn = next; w.won = i; w.rest = 0; w.spin = 1;
            return;
        }
    }
}

fn settle_piece() {
    for i in 4 {
        let cx, cy = cell(w.kind, w.turn, i);
        if w.y + cy >= 0 { w.grid[(w.y + cy) * COLS + w.x + cx] = (w.kind + 1) as u8; }
    }
    for r in ROWS {
        var full = true;
        for c in COLS { if w.grid[r * COLS + c] == 0 { full = false; } }
        if !full { continue; }
        w.lines += 1; w.clear = sim_time();
        for k in r { for c in COLS { w.grid[(r - k) * COLS + c] = w.grid[(r - k - 1) * COLS + c]; } }
        for c in COLS { w.grid[c] = 0; }
    }
    spawn();
    if !fits(w.kind, w.turn, w.x, w.y) { start(); }
}

fn step(ctrl: Pad, was_x: f64, kicks: bool) {
    w.spin = max(w.spin - 9 * STEP, 0.0);
    w.slide -= STEP;
    if ctrl.x != 0 && (was_x != ctrl.x || w.slide <= 0) {
        w.slide = if was_x != ctrl.x { 0.22 } else { 0.07 };
        if fits(w.kind, w.turn, w.x + ctrl.x as i64, w.y) { w.x += ctrl.x as i64; }
    }
    if ctrl.action_pressed || ctrl.jump_pressed { turn_right(kicks); }
    if fits(w.kind, w.turn, w.x, w.y + 1) {
        w.fall += STEP * (if ctrl.y > 0 { 16.0 } else { 2.2 });
        w.rest = 0;
        if w.fall >= 1 { w.fall = 0; w.y += 1; }
    } else {
        w.fall = 0;
        w.rest += STEP;
        if w.rest > (if ctrl.y > 0 { 0.8 } else { 1.2 }) { settle_piece(); }
    }
}

// The replay's fingers: from, to, and which key. 1 left, 2 right, 3 down, 4 turn.
let KEYS = [[0.6, 1.0, 1], [1.8, 1.9, 4], [3.4, 4.5, 3], [5.6, 5.7, 4], [6.2, 7.0, 3], [7.3, 7.4, 4], [9.2, 9.9, 3], [11.0, 11.1, 4], [11.4, 12.2, 1], [13.2, 13.3, 4], [14.2, 15.2, 3], [16.0, 16.8, 2], [17.4, 17.5, 4], [18.4, 19.4, 3]];
fn pilot(t: f64) -> Input {
    var out = Input {};
    for k in KEYS {
        if t < k[0] || t > k[1] { continue; }
        if k[2] == 1 { out.x = -1; } else if k[2] == 2 { out.x = 1; } else if k[2] == 3 { out.y = 1; } else { out.action = true; }
    }
    return out;
}

let PAINT = ["#b56cff", "#4f86ff", "#ff9a3d", "#3fd07a", "#ff5468", "#7d8cb8"];
fn brick(x: f64, y: f64, z: f64, kind: i64, size: f64 = 1.0) {
    let sx = X0 + (x + 0.5) * S;
    let sy = Y0 + (y + 0.5) * S;
    shape3(BLOCK, sx, sy, z + 2.4, 5.2 * size, 5.2 * size, 4.8 * size, PAINT[kind]);
    shape3(BLOCK, sx, sy, z + 4.9, 3.2 * size, 3.2 * size, 0.6, PAINT[kind], METAL);
}

export "wall-kicks" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let kicks = toggle("kicks");
    let shown = toggle("tries");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev.x; step(tick(pilot(sim_time())), was, kicks); }
    let t = sim_time();
    scene3(t, 0, 1.12, 1.0, "#241a4e", "#3a2a72", 80, 50, 0, 420);
    // The well: a tray with a rim, on a table of dark blocks.
    for i in 60 {
        let u = scenic_seed(i * 3.0);
        shape3(BLOCK, -30 + (i % 12) * 20.0, -20 + (i / 12) * 30.0, -10 - 5 * u, 19.4, 29.4, 14, if u < 0.5 { "#3c2f7a" } else { "#453789" });
    }
    let wide = COLS * S;
    let tall = ROWS * S;
    shape3(BLOCK, X0 + wide / 2, Y0 + tall / 2, -1, wide + 6, tall + 6, 3, "#ffcf5a");
    shape3(BLOCK, X0 + wide / 2, Y0 + tall / 2, 0.2, wide, tall, 1.2, "#1d1846");
    for s in 2 { shape3(ROUND, X0 - 2 + s * (wide + 4), Y0 + tall / 2, 2, 3.4, tall + 8, 6, "#ffd96e"); }
    shape3(ROUND, X0 + wide / 2, Y0 + tall + 2, 2, wide + 7, 3.4, 6, "#ffd96e");
    for i in COLS * ROWS { if (i % COLS + i / COLS) % 2 == 0 { shape3(CUBE, X0 + (i % COLS + 0.5) * S, Y0 + (i / COLS + 0.5) * S, 0.85, S, S, 0.1, "#272058"); } }
    for i in COLS * ROWS { if w.grid[i] != 0 { brick(i % COLS, i / COLS, 0.8, w.grid[i] - 1); } }
    let age = t - w.at;
    // The places that were tried: red ones were taken, the green one was free.
    if shown && age >= 0 && age < 1.1 {
        for i in w.tried {
            if age < i * 0.13 { continue; }
            let good = i == w.won;
            for c in 4 {
                let cx, cy = cell(w.kind, (w.from + 1) % 4, c);
                let x = X0 + (w.fx + KICKS[w.from][i * 2] + cx + 0.5) * S;
                let y = Y0 + (w.fy + KICKS[w.from][i * 2 + 1] + cy + 0.5) * S;
                let r = S / 2 - 0.3;
                for e in 4 {
                    let a = e * PI / 2;
                    shape3(CUBE, x + r * cos(a), y + r * sin(a), 7.6 + i * 0.3, 0.6, S - 0.4, 0.6, if good { "#66ffa6" } else { "#ff4b5c" }, NEON, a);
                }
            }
        }
    }
    // The falling piece, which leans into its turn for a moment.
    let mx = X0 + (w.x + 1.5) * S;
    let my = Y0 + (w.y + 1.5 + w.fall * 0) * S;
    push3(mx, my, 1.6 + 2 * w.spin, -w.spin * PI / 2);
    for i in 4 {
        let cx, cy = cell(w.kind, w.turn, i);
        shape3(BLOCK, (cx - 1.0) * S, (cy - 1.0) * S, 2.4, 5.2, 5.2, 4.8, PAINT[w.kind]);
        shape3(BLOCK, (cx - 1.0) * S, (cy - 1.0) * S, 4.9, 3.2, 3.2, 0.6, PAINT[w.kind], METAL);
    }
    pop3();
    if t - w.clear < 0.5 && w.clear > 0 { for i in 7 { burst3(X0 + 4 + i * 8.0, Y0 + tall - 8, 5, (t - w.clear) / 0.5, 12, "#ffe27a", 6); } }
    finish3();
    // The list of tries, with the one in use lit up.
    round_rect(99, 14, 56, 58, 3, PANEL_INK);
    label("TURN: 5 TRIES", 127, 18, "#c9d2f4", 4.2, 1);
    let words = ["STAY", "ACROSS", "ACROSS + UP", "TWO DOWN", "BOTH"];
    let words2 = ["STAY", "ACROSS", "ACROSS + DOWN", "TWO UP", "BOTH"];
    for i in 5 {
        let on = age >= i * 0.13 && age < 1.6 && i < w.tried;
        let ink = if !on { "rgba(255,255,255,0.35)" } else if i == w.won { "#66ffa6" } else { "#ff8d98" };
        if on { round_rect(102, 25 + i * 9.0, 50, 7.6, 2, "rgba(255,255,255,0.10)"); }
        label_number(i + 1, 0, 105, 26.6 + i * 9.0, ink, 4.6);
        label(if w.from % 2 == 0 { words[i] } else { words2[i] }, 111, 26.9 + i * 9.0, if !kicks && i > 0 { "rgba(255,255,255,0.15)" } else { ink }, 4.2);
    }
    if age >= 0 && age < 1.6 {
        plate(if w.won < 0 { "TURN REFUSED" } else if w.won == 0 { "IT FITS" } else { "KICKED" }, 99, 76, 56, if w.won < 0 { "#ff8d98" } else { "#66ffa6" });
    }
    counter("LINES", w.lines, 4, 3, 26);
}
