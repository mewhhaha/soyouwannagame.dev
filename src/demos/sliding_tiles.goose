namespace sliding_tiles_lesson;
import stage;
import kit;
import std;
import math;

// A sliding-tile board. The left board is the game: a move is worked out in one go. The right
// board is what you see: it only plays back where each tile came from, so it can take its time.

let POP = 0.26;      // seconds for merged and new tiles to pop in
let LOOP = 120.0;

// Tile colours by value: 2, 4, 8 ... 2048.
let TINT = ["#4aa8e8", "#38cfc4", "#52d273", "#b4dd45", "#ffd035", "#ff9f2e", "#ff6b3d", "#f5426c", "#d63fc0", "#8c52f0", "#f8e7a0"];

// Where the two boards stand on the desk: the middle of each, the size of a cell and the gap.
struct Place { x: f64, y: f64, cell: f64, gap: f64 }
let LOGIC = Place { x: 31.0, y: 45.0, cell: 10.8, gap: 1.5 };
let VIEW = Place { x: 112.0, y: 46.0, cell: 16.6, gap: 2.1 };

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

fn at_x(p: Place, i: i64) -> f64 { p.x + (i % 4 - 1.5) * (p.cell + p.gap) }
fn at_y(p: Place, i: i64) -> f64 { p.y + (i / 4 - 1.5) * (p.cell + p.gap) }

// 2 is level 0, 4 is level 1, 8 is level 2 and so on.
fn level(v: i64) -> i64 {
    var n = 0;
    var rest = v;
    while rest > 2 { rest = rest / 2; n += 1; }
    return min(n, 10);
}
fn digits(v: i64, size: f64) -> f64 { return size * (if v >= 1024 { 0.36 } else if v >= 128 { 0.44 } else if v >= 16 { 0.56 } else { 0.66 }); }

// Numbers go on after the 3D is finished, so each tile leaves a note of where its number belongs.
struct Mark { v: i64 = 0, x: f64 = 0, y: f64 = 0, z: f64 = 0, size: f64 = 0 }
var marks: Mark[64] = [Mark {}; 64];
var mark_count = 0;

// A block of candy. The bigger the number, the taller it stands.
fn candy(v: i64, x: f64, y: f64, lift: f64, scale: f64, stretch: f64, numbered: bool = true) {
    if v == 0 || scale < 0.02 { return; }
    let n = level(v);
    let w = VIEW.cell * scale;
    let h = (4.0 + 0.85 * n) * scale * stretch;
    let z = 1.6 + lift;
    shape3(ROUND, x, y, z + h * 0.5, w, w, h, TINT[n]);
    shape3(ROUND, x, y, z + h * 0.97, w * 0.86, w * 0.86, h * 0.2, TINT[n]);
    // A strip of shine along the back edge.
    shape3(ROUND, x - w * 0.12, y - w * 0.355, z + h * 1.06, w * 0.46, w * 0.055, 0.25, "#ffffff", NEON);
    if n >= 6 { shape3(ROUND, x, y, z + 0.5, w * 1.05, w * 1.05, 0.7, TINT[n], NEON); }
    if numbered && mark_count < 64 {
        marks[mark_count] = Mark { v: v, x: x, y: y + w * 0.02, z: z + h * 1.07, size: digits(v, w) };
        mark_count += 1;
    }
}

fn sparks(x: f64, y: f64, z: f64, age: f64, c: const u8[:]) {
    for k in 14 {
        let a = k * PI / 7 + 0.2;
        let v = 26 + 16 * scenic_seed(k);
        let fade = max(0.0, 1 - age / 0.55);
        shape3(GEM, x + cos(a) * v * age, y + sin(a) * v * age, z + 34 * age - 70 * age * age, 1.7 * fade, 1.7 * fade, 1.7 * fade, if k % 2 == 0 { c } else { "#fff6cf" }, NEON, a);
    }
    let ring = 9 + 26 * age;
    if age < 0.35 { hoop3(x, y, 2.2, ring, 0.5 * (1 - age / 0.35), "#ffffff", NEON); }
}

// A flat tray with a rounded rim.
fn tray(x: f64, y: f64, w: f64, h: f64, floor_colour: const u8[:], rim: const u8[:], shine: f64) {
    shape3(BLOCK, x, y, 1.2, w, h, 2.4, floor_colour, shine);
    let a = [-w / 2, w / 2, w / 2, -w / 2];
    let b = [-h / 2, -h / 2, h / 2, h / 2];
    for i in 4 {
        let j = (i + 1) % 4;
        rod3(x + a[i], y + b[i], 1.8, x + a[j], y + b[j], 1.8, 1.8, rim, shine);
        shape3(BALL, x + a[i], y + b[i], 1.8, 3.6, 3.6, 3.6, rim, shine);
    }
}

fn desk(time: f64) {
    for i in 11 {
        // Floorboards of the desk, each a slightly different brown.
        let c = ["#b9764a", "#c5835a", "#ad6d45", "#bd7c50"][i * 7 % 4];
        shape3(BLOCK, 80, -44 + i * 17, -2, 330, 16.6, 4, c, GRAIN);
    }
    // A plant, a mug and a pencil.
    shape3(DRUM, 62, -9, 5, 13, 13, 11, "#f4efe6");
    shape3(DRUM, 62, -9, 10.5, 11.6, 11.6, 0.5, "#5a3c2c", GRAIN);
    for i in 13 {
        let a = i * 2.4;
        let lean = 4 + 5 * scenic_seed(i);
        let tip = 17 + 8 * scenic_seed(i + 9);
        let sway = 0.4 * sin(time * 1.3 + i);
        rod3(62, -9, 10, 62 + cos(a) * lean + sway, -9 + sin(a) * lean, tip, 0.3, "#3f8f4e");
        shape3(BALL, 62 + cos(a) * lean * 1.15 + sway, -9 + sin(a) * lean * 1.15, tip, 6.5, 3.4, 1.6, if i % 2 == 0 { "#4fb963" } else { "#379a55" }, 0, a, 0, 0.5);
    }
    shape3(DRUM, 146, -10, 5, 13, 13, 12, "#ff6f61");
    shape3(DRUM, 146, -10, 10.9, 11, 11, 0.5, "#4a2a20");
    for i in 9 {
        let a = -1.2 + i * 0.3;
        let b = a + 0.3;
        rod3(152 + 4 * cos(a), -10, 5.5 + 4 * sin(a), 152 + 4 * cos(b), -10, 5.5 + 4 * sin(b), 0.9, "#ff6f61");
    }
    push3(33, 97, 0.9, -0.12);
    rod3(-22, 0, 0, 18, 0, 0, 1.1, "#ffc83d");
    rod3(18, 0, 0, 21, 0, 0, 0.8, "#f3d9b1");
    rod3(21, 0, 0, 22.4, 0, 0, 0.35, "#2c2433");
    rod3(-25, 0, 0, -22, 0, 0, 1.15, "#ff7f96");
    pop3();
}

// The rules as they are held in memory: a flat screen, and nothing on it ever moves.
fn tablet() {
    let side = 4 * LOGIC.cell + 5 * LOGIC.gap;
    tray(LOGIC.x, LOGIC.y + 6, side + 2, side + 14, "#0b1226", "#5d6b98", METAL);
    for i in 16 {
        let v = g.grid[i];
        let x = at_x(LOGIC, i);
        let y = at_y(LOGIC, i);
        shape3(ROUND, x, y, 2.8, LOGIC.cell, LOGIC.cell, 0.4, if v == 0 { "#1a2646" } else { TINT[level(v)] }, if v == 0 { 0.0 } else { NEON });
        var just = false;
        for k in g.move.n { if g.move.merged[k] == 1 && g.move.to[k] == i && g.t < 0.6 { just = true; } }
        if just || (i == g.spawn && g.t < 0.6) {
            // White: just merged. Blue: the tile the game added.
            let c = if just { "#ffffff" } else { "#6fd3ff" };
            let e = LOGIC.cell / 2 + 0.5;
            for q in 4 {
                let side_x = [-1.0, 1.0, 1.0, -1.0];
                let side_y = [-1.0, -1.0, 1.0, 1.0];
                rod3(x + e * side_x[q], y + e * side_y[q], 3.3, x + e * side_x[(q + 1) % 4], y + e * side_y[(q + 1) % 4], 3.3, 0.45, c, NEON);
            }
        }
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

    scene3(time, 0.05 * sin(time * 0.35) + angle3(), 1.0, 0.95, "#f6c48e", "#7d4a34", 78, 45, 2, 430);
    desk(time);
    tablet();

    // The tray on the right. It gets a small shove in the direction of the move.
    let shove = 1.5 * exp(-9 * g.t) * sin(min(g.t * 30, PI));
    let sx = (if g.dir == 0 { -shove } else if g.dir == 1 { shove } else { 0.0 }) * (if animate { 1 } else { 0 });
    let sy = (if g.dir == 2 { -shove } else if g.dir == 3 { shove } else { 0.0 }) * (if animate { 1 } else { 0 });
    let side = 4 * VIEW.cell + 5 * VIEW.gap;
    tray(VIEW.x + sx, VIEW.y + sy + 4.6, side + 2, side + 11, "#f7e3c6", "#fff6e8", 0);
    shape3(BLOCK, VIEW.x + sx, VIEW.y + sy, 1.5, side, side, 2.0, "#dcb78f");
    for i in 16 { shape3(ROUND, at_x(VIEW, i) + sx, at_y(VIEW, i) + sy, 2.6, VIEW.cell, VIEW.cell, 1.0, "#c49a71"); }

    // Each tile slides from where it was to where the logic put it, then merged and new tiles
    // pop. The tween only changes the picture, never the board.
    mark_count = 0;
    let span = if animate { tween } else { 0.0 };
    if g.t < span {
        let p = ease(g.t / span);
        for k in g.move.n {
            let a = g.move.from[k];
            let b = g.move.to[k];
            let far = if a == b { 0.0 } else { 1.0 };
            // The tile underneath a merge hides its number once the other one is on top of it.
            var covered = false;
            for q in g.move.n {
                if g.move.merged[q] == 1 && q != k && g.move.to[q] == b && p > 0.35 { covered = true; }
            }
            candy(g.move.val[k], mix_value(at_x(VIEW, a), at_x(VIEW, b), p) + sx, mix_value(at_y(VIEW, a), at_y(VIEW, b), p) + sy,
                  1.4 + far * 2.4 * sin(PI * p) + g.move.merged[k] * 1.5 * p, 1.0, 1.0, !covered);
        }
    } else {
        let since = g.t - span;
        let u = clamp(since / POP, 0.0, 1.0);
        for i in 16 {
            var size = 1.0;
            var lift = 1.4;
            var stretch = 1.0;
            var pops = false;
            if animate {
                if i == g.spawn && u < 1.0 { size = min(1.0, u * 2.2); lift = 1.4 + 26 * (1 - u) * (1 - u); }
                for k in g.move.n {
                    if g.move.merged[k] == 1 && g.move.to[k] == i { pops = true; }
                }
                if pops {
                    size = 1.0 + 0.13 * sin(PI * u);
                    lift = 1.4 + 6 * sin(PI * u);
                    stretch = 1 + 0.5 * exp(-7 * since) * cos(since * 26);
                }
            }
            candy(g.grid[i], at_x(VIEW, i) + sx, at_y(VIEW, i) + sy, lift, size, stretch);
            if pops && since < 0.55 { sparks(at_x(VIEW, i) + sx, at_y(VIEW, i) + sy, 7, since, TINT[level(g.grid[i])]); }
        }
    }
    // How far the picture has got with this move.
    let front = VIEW.y + side / 2 + 8.2;
    let left = VIEW.x - side / 2 + 1;
    rod3(left, front, 2.9, left + side - 2, front, 2.9, 0.7, "#d6b48e");
    let done = if span > 0 { clamp(g.t / span, 0.0, 1.0) } else { 1.0 };
    if done > 0.01 { rod3(left, front, 3.1, left + (side - 2) * done, front, 3.1, 0.8, "#ff7a3d", NEON); }
    finish3();

    for i in mark_count {
        let m = marks[i];
        number3(m.v as f64, 0, m.x, m.y, m.z, m.size, if level(m.v) >= 6 && level(m.v) < 10 { WHITE } else { "#2b2440" });
    }
    for i in 16 {
        if g.grid[i] != 0 { number3(g.grid[i] as f64, 0, at_x(LOGIC, i), at_y(LOGIC, i), 3.0, digits(g.grid[i], LOGIC.cell), "#10162c"); }
    }
    label3("THE BOARD", LOGIC.x, LOGIC.y + 29.6, 2.8, 4.4, "#8fe6ff");
    label3("done at once", LOGIC.x, LOGIC.y + 34.0, 2.8, 3.4, "#7f93c4");
    label3("WHAT YOU SEE", VIEW.x - 17, VIEW.y + side / 2 + 4.4, 2.8, 4.6, "#5a3c2c");
    label3("catching up", VIEW.x + 22, VIEW.y + side / 2 + 4.6, 2.8, 3.6, if done < 1 { "#e0552a" } else { "#c9a883" });

    opacity(0.84);
    round_rect(3.5, 3.5, 33, 15, 2.2, "#2a1c28");
    opacity(1);
    label("SCORE", 7, 6, "#ffcf9f", 3.0);
    label_number(g.score, 0, 7, 10.4, WHITE, 5.6);
    if playing() && stuck() {
        round_rect(38, 40, 84, 18, 3, "#2a1c28");
        label("NO MOVES LEFT", 80, 43.4, SUN, 5.6, 1.0);
        label("Space starts over", 80, 51, WHITE, 3.6, 1.0);
    }
}
