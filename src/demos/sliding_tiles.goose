namespace sliding_tiles_lesson;
import stage;
import kit;
import std;
import math;

// A sliding-tile board. The left board is the game: a move is worked out in one go. The right
// board is what you see: it only plays back where each tile came from, so it can take its time.

let CELL = 15.0;
let GAP = 2.0;
let LEFT_X = 6.0;
let RIGHT_X = 84.0;
let TOP = 17.0;
let POP = 0.14;      // seconds for merged and new tiles to pop in
let LOOP = 120.0;

// Tile colours by value: 2, 4, 8 ... 2048.
let TINT = ["#2d6a8f", "#2f8f9d", "#37a888", "#6bbf59", "#b5c94a", "#f0c83e", "#f29a3c", "#ef6a47", "#e04a6f", "#b04ab8", "#7a57e0"];

struct Slide {
    cells: i64[16] = [0; 16], gain: i64 = 0, changed: bool = false,
    n: i64 = 0,
    from: i64[16] = [0; 16], to: i64[16] = [0; 16], val: i64[16] = [0; 16], merged: i64[16] = [0; 16],
}

struct Game {
    grid: i64[16] = [0; 16],
    move: Slide = Slide {},       // what the last move did, kept for the picture
    spawn: i64 = -1, t: f64 = 99, wait: f64 = 0.5, seed: i64 = 5, score: i64 = 0, dir: i64 = 0,
    dx: i64 = 0, dy: i64 = 0,
}
var g = Game {};

// Cell number for the k-th place along line `l` when sliding in direction `dir`.
// Place 0 is the end the tiles slide toward: 0 left, 1 right, 2 up, 3 down.
fn cell(dir: i64, l: i64, k: i64) -> i64 {
    if dir == 0 { return l * 4 + k; }
    if dir == 1 { return l * 4 + 3 - k; }
    if dir == 2 { return k * 4 + l; }
    return (3 - k) * 4 + l;
}

// The whole move, at once. In each line: pack the tiles toward the wall, and when a tile meets an
// equal one that has not merged yet, they become one. Each tile merges at most once per move.
fn slide(src: i64[16], dir: i64) -> Slide {
    var r = Slide {};
    for l in 4 {
        var out = 0;
        var last = 0;
        var last_cell = -1;
        var fresh = false;
        for k in 4 {
            let i = cell(dir, l, k);
            let v = src[i];
            if v != 0 {
                if last_cell >= 0 && last == v && !fresh {
                    r.cells[last_cell] = 2 * v;
                    r.gain = r.gain + 2 * v;
                    r.from[r.n] = i;
                    r.to[r.n] = last_cell;
                    r.val[r.n] = v;
                    r.merged[r.n] = 1;
                    r.n = r.n + 1;
                    fresh = true;
                    r.changed = true;
                } else {
                    let to = cell(dir, l, out);
                    r.cells[to] = v;
                    r.from[r.n] = i;
                    r.to[r.n] = to;
                    r.val[r.n] = v;
                    r.n = r.n + 1;
                    if to != i { r.changed = true; }
                    last = v;
                    last_cell = to;
                    fresh = false;
                    out += 1;
                }
            }
        }
    }
    return r;
}

fn rnd() -> f64 {
    g.seed = (g.seed * 48271) % 2147483647;
    return g.seed / 2147483647.0;
}

fn empties() -> i64 {
    var n = 0;
    for i in 16 { if g.grid[i] == 0 { n += 1; } }
    return n;
}

fn add_tile() {
    var pick = (rnd() * empties()) as i64;
    for i in 16 {
        if g.grid[i] == 0 {
            if pick == 0 {
                g.grid[i] = if rnd() < 0.9 { 2 } else { 4 };
                g.spawn = i;
            }
            pick -= 1;
        }
    }
}

fn new_game() {
    g = Game {};
    // A start with one merge and a pair that must not merge twice.
    let start = [2, 2, 4, 8, 0, 4, 0, 8, 2, 0, 0, 4, 0, 0, 2, 0];
    for i in 16 { g.grid[i] = start[i]; }
}

fn move_tiles(dir: i64) -> bool {
    let r = slide(g.grid, dir);
    if !r.changed { return false; }
    g.move = r;
    for i in 16 { g.grid[i] = r.cells[i]; }
    g.score += r.gain;
    g.dir = dir;
    add_tile();
    g.t = 0;
    return true;
}

fn stuck() -> bool {
    if empties() > 0 { return false; }
    for d in 4 {
        if slide(g.grid, d).changed { return false; }
    }
    return true;
}

// Autopilot: try each direction and keep the one that merges the most and leaves the most room.
// Left and down are preferred, which keeps big tiles in a corner.
fn choose() -> i64 {
    var best = -1000.0;
    var pick = 0;
    for k in 4 {
        let d = if k == 0 { 0 } else if k == 1 { 3 } else if k == 2 { 1 } else { 2 };
        let r = slide(g.grid, d);
        if r.changed {
            var free = 0;
            for i in 16 { if r.cells[i] == 0 { free += 1; } }
            let value = r.gain * 0.25 + free - k * 0.6;
            if value > best { best = value; pick = d; }
        }
    }
    return pick;
}

fn ease(p: f64) -> f64 { 1.0 - (1.0 - p) * (1.0 - p) * (1.0 - p) }

fn tile(v: i64, cx: f64, cy: f64, scale: f64) {
    if v == 0 || scale <= 0.01 { return; }
    var level = 0;
    var rest = v;
    while rest > 2 { rest = rest / 2; level += 1; }
    let colour = if level < 11 { TINT[level] } else { WHITE };
    let half = CELL / 2.0 * scale;
    rect(cx - half + 0.5, cy - half + 0.5, 2 * half - 1.0, 2 * half - 1.0, colour);
    let size = (if v >= 1024 { 5.0 } else if v >= 128 { 6.2 } else { 7.6 }) * scale;
    label_number(v, 0, cx, cy - size / 2.0, if level >= 3 && level <= 5 { INK } else { WHITE }, size, 1);
}

fn slot(i: i64, x0: f64) -> f64 { x0 + GAP + (i % 4) * (CELL + GAP) + CELL / 2.0 }
fn slot_y(i: i64) -> f64 { TOP + GAP + (i / 4) * (CELL + GAP) + CELL / 2.0 }

fn board(x0: f64) {
    let size = 4 * CELL + 5 * GAP;
    rect(x0, TOP, size, size, "#10122a");
    for i in 16 {
        rect(slot(i, x0) - CELL / 2.0, slot_y(i) - CELL / 2.0, CELL, CELL, "#1b1d33");
    }
}

export "sliding-tiles" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let animate = toggle("animate");
    let tween = number_control("tween", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { new_game(); }
    for i in steps {
        let ctrl = tick(Input {});
        g.t += STEP;
        if playing() {
            let dx = if ctrl.x > 0.5 { 1 } else if ctrl.x < -0.5 { -1 } else { 0 };
            let dy = if ctrl.y > 0.5 { 1 } else if ctrl.y < -0.5 { -1 } else { 0 };
            if (dx != 0 && dx != g.dx) { move_tiles(if dx > 0 { 1 } else { 0 }); }
            else if (dy != 0 && dy != g.dy) { move_tiles(if dy > 0 { 3 } else { 2 }); }
            g.dx = dx;
            g.dy = dy;
        } else {
            g.wait -= STEP;
            if g.wait <= 0 {
                if stuck() { new_game(); } else { move_tiles(choose()); }
                g.wait = tween + 0.25;
            }
        }
        if playing() && ctrl.jump_pressed && stuck() { new_game(); }
    }

    label("LOGIC", LEFT_X, 5, STONE, 4.6);
    label("RIGHT AWAY", LEFT_X + 23, 5.6, STONE2, 3.6);
    label("WHAT YOU SEE", RIGHT_X, 5, STONE, 4.6);
    label("SLIDES AND POPS", RIGHT_X + 41, 5.6, STONE2, 3.6);
    let side = 4 * CELL + 5 * GAP;

    // Left: the finished board, the moment the move is made.
    board(LEFT_X);
    for i in 16 { tile(g.grid[i], slot(i, LEFT_X), slot_y(i), 1.0); }
    for k in g.move.n {
        if g.move.merged[k] == 1 && g.t < 0.6 {
            let i = g.move.to[k];
            box(slot(i, LEFT_X) - CELL / 2.0, slot_y(i) - CELL / 2.0, CELL, CELL, WHITE);
        }
    }
    if g.spawn >= 0 && g.t < 0.6 {
        dash_box(slot(g.spawn, LEFT_X) - CELL / 2.0, slot_y(g.spawn) - CELL / 2.0, CELL, CELL, SKY, 2.0);
    }

    // Right: each tile slides from where it was to where the logic put it, then merges and new
    // tiles pop. The tween only changes the picture, never the board.
    board(RIGHT_X);
    let span = if animate { tween } else { 0.0 };
    if g.t < span {
        let p = ease(g.t / span);
        for k in g.move.n {
            let a = g.move.from[k];
            let b = g.move.to[k];
            let cx = slot(a, RIGHT_X) + (slot(b, RIGHT_X) - slot(a, RIGHT_X)) * p;
            let cy = slot_y(a) + (slot_y(b) - slot_y(a)) * p;
            tile(g.move.val[k], cx, cy, 1.0);
        }
    } else {
        let u = clamp((g.t - span) / POP, 0.0, 1.0);
        for i in 16 {
            var s = 1.0;
            if animate && u < 1.0 {
                if i == g.spawn { s = u; }
                for k in g.move.n {
                    if g.move.merged[k] == 1 && g.move.to[k] == i { s = 1.0 + 0.2 * sin(PI * u); }
                }
            }
            tile(g.grid[i], slot(i, RIGHT_X), slot_y(i), s);
        }
    }
    // Where the picture is in its tween.
    rect(RIGHT_X, TOP + side + 2.0, side, 2.0, BG2);
    if animate && span > 0 {
        rect(RIGHT_X, TOP + side + 2.0, side * clamp(g.t / span, 0.0, 1.0), 2.0, SUN);
    }
    label("SCORE", LEFT_X, 93.5, STONE, 4.2);
    label_number(g.score, 0, LEFT_X + 24, 93.5, WHITE, 4.2);
}
