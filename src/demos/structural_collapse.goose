namespace structural_collapse_lesson;
import stage;
import std;
import math;

// A building is a grid of blocks. When blocks are destroyed, the question is what is still
// holding up the rest. Start from every block that touches the ground and flood outward through
// neighbouring blocks, marking each one reached. Whatever is left unmarked is not connected to
// the ground any more. Gather those blocks into pieces, take them out of the grid, and let each
// piece fall as one body. When it lands, its blocks go back into the grid.

let W = 64;
let H = 32;
let CELLS = 2048;
let CELL = 2.5;          // one block is 2.5 x 2.5 stage units
let GROUND = 80.0;       // the top of the earth, 32 rows down
let STEP = 1.0 / 60.0;
let LOOP = 15.0;
let GRAVITY = 70.0;      // blocks per second per second
let MAXBODY = 24;
let POOL = 2400;         // blocks that can be in falling pieces at once
let MAXSPARK = 240;

var solid: u8[2048] = [0; 2048];   // 0 empty, 1 brick, 2 concrete
var back: u8[2048] = [0; 2048];    // the dim wall behind a room, drawn where the front is missing
var tint: u8[2048] = [0; 2048];    // set on every block connected to the ground
var stack: i64[2048] = [0; 2048];
var mark: i64[2048] = [0; 2048];

// Falling pieces. Each owns a run of blocks in the pool, stored as offsets from the grid cell.
var pool_x: i64[2400] = [0; 2400];
var pool_y: i64[2400] = [0; 2400];
var pool_k: u8[2400] = [0; 2400];
var pool_top = 0;
var b_start: i64[24] = [0; 24];
var b_len: i64[24] = [0; 24];
var b_dy: f64[24] = [0.0; 24];    // how far it has fallen, in blocks
var b_dx: f64[24] = [0.0; 24];
var b_vy: f64[24] = [0.0; 24];
var b_vx: f64[24] = [0.0; 24];
var b_on: u8[24] = [0; 24];

// Sparks and dust.
var s_x: f64[240] = [0.0; 240];
var s_y: f64[240] = [0.0; 240];
var s_vx: f64[240] = [0.0; 240];
var s_vy: f64[240] = [0.0; 240];
var s_life: f64[240] = [0.0; 240];
var s_k: u8[240] = [0; 240];
var spark_next = 0;

// Shots in the air: a cannon ball flying sideways or a shell dropping.
var p_x: f64[4] = [0.0; 4];
var p_y: f64[4] = [0.0; 4];
var p_vx: f64[4] = [0.0; 4];
var p_vy: f64[4] = [0.0; 4];
var p_on: u8[4] = [0; 4];

var tick = 0;
var seed = 7;
var ready = false;
var last_fire = -10.0;
var flash_x = 0.0;
var flash_y = 0.0;
var flash_t = -10.0;
var check_on = true;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn inside(x: i64, y: i64) -> bool { x >= 0 && x < W && y >= 0 && y < H }

fn put(x0: i64, y0: i64, x1: i64, y1: i64, kind: i64) {
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            solid[y * W + x] = kind as u8;
        }
    }
}

fn clear(x0: i64, y0: i64, x1: i64, y1: i64) {
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            solid[y * W + x] = 0;
        }
    }
}

// A tower: brick walls two blocks thick, a concrete roof, and concrete floors where the list says.
fn tower(x0: i64, x1: i64, top: i64, floor1: i64, floor2: i64) {
    for y in top..H {
        for x in x0..(x1 + 1) { back[y * W + x] = 1; }
    }
    put(x0, top, x0 + 1, H - 1, 1);
    put(x1 - 1, top, x1, H - 1, 1);
    put(x0, top, x1, top + 1, 2);
    put(x0, floor1, x1, floor1 + 1, 2);
    put(x0, floor2, x1, floor2 + 1, 2);
    // Windows in the side walls, on the two upper storeys.
    clear(x0, top + 3, x0 + 1, top + 5);
    clear(x1 - 1, top + 3, x1, top + 5);
    clear(x0, floor1 + 3, x0 + 1, floor1 + 5);
    clear(x1 - 1, floor1 + 3, x1, floor1 + 5);
}

fn build_world() {
    for i in CELLS {
        solid[i] = 0;
        back[i] = 0;
        tint[i] = 0;
    }
    pool_top = 0;
    for b in MAXBODY { b_on[b] = 0; }
    for s in MAXSPARK { s_life[s] = 0.0; }
    for p in 4 { p_on[p] = 0; }
    seed = 7;
    tick = 0;
    last_fire = -10.0;
    flash_t = -10.0;
    // Two towers and a walkway between them.
    tower(8, 21, 14, 21, 27);
    tower(42, 55, 8, 15, 22);
    put(22, 17, 41, 18, 2);
    for x in 5 { put(23 + 4 * x, 15, 23 + 4 * x, 16, 1); }
    mark_ground();
}

// ---- the trick: flood fill from the ground ----

// Every block in the bottom row is held up by the earth. Spread from them through touching
// blocks (up, down, left, right). The blocks reached are connected to the ground.
fn mark_ground() {
    for i in CELLS { tint[i] = 0; }
    var top = 0;
    for x in W {
        let i = (H - 1) * W + x;
        if solid[i] != 0 {
            tint[i] = 1;
            stack[top] = i;
            top += 1;
        }
    }
    while top > 0 {
        top -= 1;
        let i = stack[top];
        let x = i % W;
        let y = i / W;
        for d in 4 {
            let nx = if d == 0 { x - 1 } else if d == 1 { x + 1 } else { x };
            let ny = if d == 2 { y - 1 } else if d == 3 { y + 1 } else { y };
            if inside(nx, ny) {
                let j = ny * W + nx;
                if solid[j] != 0 && tint[j] == 0 {
                    tint[j] = 1;
                    stack[top] = j;
                    top += 1;
                }
            }
        }
    }
}

// Anything solid that was not reached is loose. Pick a loose block, flood fill its piece, and turn
// the piece into a falling body. Repeat until nothing loose is left.
fn free_loose_pieces() {
    for i in CELLS { mark[i] = 0; }
    for start in CELLS {
        if solid[start] == 0 || tint[start] == 1 || mark[start] == 1 { continue; }
        var b = -1;
        for k in MAXBODY { if b < 0 && b_on[k] == 0 { b = k; } }
        if b < 0 { return; }
        b_start[b] = pool_top;
        var top = 0;
        stack[0] = start;
        top = 1;
        mark[start] = 1;
        var count = 0;
        while top > 0 {
            top -= 1;
            let i = stack[top];
            if pool_top < POOL {
                pool_x[pool_top] = i % W;
                pool_y[pool_top] = i / W;
                pool_k[pool_top] = solid[i];
                pool_top += 1;
                count += 1;
            }
            let x = i % W;
            let y = i / W;
            for d in 4 {
                let nx = if d == 0 { x - 1 } else if d == 1 { x + 1 } else { x };
                let ny = if d == 2 { y - 1 } else if d == 3 { y + 1 } else { y };
                if inside(nx, ny) {
                    let j = ny * W + nx;
                    if solid[j] != 0 && tint[j] == 0 && mark[j] == 0 {
                        mark[j] = 1;
                        stack[top] = j;
                        top += 1;
                    }
                }
            }
        }
        // Take the piece out of the grid.
        for n in count {
            let at = b_start[b] + n;
            solid[pool_y[at] * W + pool_x[at]] = 0;
        }
        b_len[b] = count;
        b_dy[b] = 0.0;
        b_dx[b] = 0.0;
        b_vy[b] = 0.0;
        b_vx[b] = (rnd() - 0.5) * 2.0;
        b_on[b] = 1;
    }
}

// After any change: find what is still connected, and let the rest fall.
fn settle() {
    mark_ground();
    if check_on { free_loose_pieces(); }
}

// ---- falling pieces ----

fn spark(x: f64, y: f64, kind: i64, speed: f64) {
    let s = spark_next;
    spark_next = (spark_next + 1) % MAXSPARK;
    s_x[s] = x;
    s_y[s] = y;
    let a = rnd() * 6.2832;
    let v = speed * (0.3 + rnd());
    s_vx[s] = cos(a) * v;
    s_vy[s] = sin(a) * v - speed * 0.4;
    s_life[s] = 0.5 + rnd() * 0.7;
    s_k[s] = kind as u8;
}

fn body_hits(b: i64, sx: i64, sy: i64) -> bool {
    for n in b_len[b] {
        let at = b_start[b] + n;
        let x = pool_x[at] + sx;
        let y = pool_y[at] + sy;
        if x < 0 || x >= W || y >= H { return true; }
        if y >= 0 && solid[y * W + x] != 0 { return true; }
    }
    return false;
}

fn land(b: i64) {
    let sx = round(b_dx[b]) as i64;
    var sy = floor(b_dy[b]) as i64;
    // Hard landings break some blocks.
    let speed = b_vy[b];
    let chance = clamp((speed - 12.0) / 90.0, 0.0, 0.35);
    for n in b_len[b] {
        let at = b_start[b] + n;
        let x = pool_x[at] + sx;
        let y = pool_y[at] + sy;
        if !inside(x, y) { continue; }
        if rnd() < chance {
            spark((x + 0.5) * CELL, (y + 0.5) * CELL, pool_k[at], 22.0);
        } else {
            solid[y * W + x] = pool_k[at];
        }
    }
    b_on[b] = 0;
    // The pool is reset once no piece is falling.
    var any = false;
    for k in MAXBODY { if b_on[k] == 1 { any = true; } }
    if !any { pool_top = 0; }
}

fn step_bodies() {
    var landed = false;
    for b in MAXBODY {
        if b_on[b] == 0 { continue; }
        b_vy[b] = b_vy[b] + GRAVITY * STEP;
        let target = b_dy[b] + b_vy[b] * STEP;
        let sx = round(b_dx[b]) as i64;
        var cur = floor(b_dy[b]) as i64;
        var blocked = false;
        // Move down one block at a time so it cannot skip through a floor.
        while !blocked && cur < floor(target) as i64 {
            if body_hits(b, sx, cur + 1) { blocked = true; } else { cur += 1; }
        }
        if blocked {
            b_dy[b] = cur;
            land(b);
            landed = true;
        } else {
            b_dy[b] = target;
            b_dx[b] = b_dx[b] + b_vx[b] * STEP;
        }
    }
    if landed { settle(); }
}

// ---- shots ----

fn crater(cx: f64, cy: f64, radius: f64) {
    var count = 0;
    let x0 = max(0.0, floor(cx - radius)) as i64;
    let x1 = min(W - 1.0, ceil(cx + radius)) as i64;
    let y0 = max(0.0, floor(cy - radius)) as i64;
    let y1 = min(H - 1.0, ceil(cy + radius)) as i64;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let i = y * W + x;
            if solid[i] != 0 && hypot(x - cx, y - cy) <= radius {
                if rnd() < 0.5 && count < 40 { spark((x + 0.5) * CELL, (y + 0.5) * CELL, solid[i], 38.0); count += 1; }
                solid[i] = 0;
            }
        }
    }
    flash_x = cx * CELL;
    flash_y = cy * CELL;
    flash_t = tick * STEP;
    settle();
}

fn fire(kind: i64, at: i64) {
    for p in 4 {
        if p_on[p] == 0 {
            p_on[p] = 1;
            if kind == 0 {
                p_x[p] = -3.0; p_y[p] = (at + 0.5) * CELL; p_vx[p] = 200.0; p_vy[p] = 0.0;
            } else if kind == 1 {
                p_x[p] = 163.0; p_y[p] = (at + 0.5) * CELL; p_vx[p] = -200.0; p_vy[p] = 0.0;
            } else {
                p_x[p] = (at + 0.5) * CELL; p_y[p] = -3.0; p_vx[p] = 0.0; p_vy[p] = 170.0;
            }
            return;
        }
    }
}

fn step_shots() {
    for p in 4 {
        if p_on[p] == 0 { continue; }
        p_x[p] = p_x[p] + p_vx[p] * STEP;
        p_y[p] = p_y[p] + p_vy[p] * STEP;
        let cx = floor(p_x[p] / CELL) as i64;
        let cy = floor(p_y[p] / CELL) as i64;
        if p_x[p] < -8.0 || p_x[p] > 168.0 || p_y[p] > GROUND + 4.0 {
            p_on[p] = 0;
        } else if inside(cx, cy) && solid[cy * W + cx] != 0 {
            p_on[p] = 0;
            crater(p_x[p] / CELL, p_y[p] / CELL, 3.6);
        }
    }
}

// The autopilot's shots: the left tower's wall, the walkway twice, then both walls of the right tower.
let SHOT_AT = [1.2, 3.0, 4.8, 7.0, 8.8];
fn script(k: i64) {
    if k == 0 { fire(0, 23); }
    if k == 1 { fire(2, 38); }
    if k == 2 { fire(2, 25); }
    if k == 3 { fire(1, 27); }
    if k == 4 { fire(1, 27); }
}

fn step_sparks() {
    for s in MAXSPARK {
        if s_life[s] <= 0.0 { continue; }
        s_life[s] = s_life[s] - STEP;
        s_vy[s] = s_vy[s] + 140.0 * STEP;
        s_x[s] = s_x[s] + s_vx[s] * STEP;
        s_y[s] = s_y[s] + s_vy[s] * STEP;
        if s_y[s] > GROUND { s_y[s] = GROUND; s_vy[s] = 0.0; s_vx[s] = s_vx[s] * 0.8; }
    }
}

fn world_step() {
    // The scripted shots happen on whole steps, so a rebuilt timeline fires them in the same places.
    for k in 5 {
        if tick == round(SHOT_AT[k] / STEP) as i64 { script(k); }
    }
    step_shots();
    step_bodies();
    step_sparks();
    tick += 1;
}

// ---- drawing ----

// The street stands upright: row 0 is the top, and every block runs the full depth of the wall.
let DEEP = 20.0;
fn high(y: f64) -> f64 { (H - y) * CELL }

// Draw a grid of blocks, two cells to a brick where two match. Odd rows start one cell later,
// so the joints step sideways the way a bricklayer lays them.
fn draw_blocks(grid: const u8[2048]&, dx: f64, dy: f64, show: bool, loose: bool) {
    for y in H {
        var x = 0;
        while x < W {
            let i = y * W + x;
            let kind = grid[i];
            if kind == 0 { x += 1; continue; }
            var wide = 1;
            if (x + y) % 2 == 0 && x + 1 < W { if grid[i + 1] == kind { wide = 2; } }
            let shade = (x * 5 + y * 11 + (y / 2) * 3) % 4;
            var c = if kind == 2 { if shade % 2 == 0 { "#f2ead8" } else { "#e6dcc6" } }
                    else if shade == 0 { "#e2603f" } else if shade == 1 { "#cf5236" } else if shade == 2 { "#ee7350" } else { "#d95a3b" };
            if show {
                c = if !loose && tint[i] == 1 { if kind == 2 { "#c4e6ff" } else if shade % 2 == 0 { "#3f8fe8" } else { "#4f9ef0" } }
                    else { if kind == 2 { "#ffc2cb" } else if shade % 2 == 0 { "#ff3f60" } else { "#f03356" } };
            }
            shape3(BLOCK, (x + dx + wide / 2.0) * CELL, 45, high(y + dy + 0.5), wide * CELL - 0.14, if kind == 2 { DEEP + 1.4 } else { DEEP }, CELL - 0.14, c, GRAIN);
            x += wide;
        }
    }
}

var piece: u8[2048] = [0; 2048];

fn draw_falling(b: i64, show: bool) {
    // Put the piece back on an empty grid, at the place it broke off, and draw that grid lower down.
    for i in CELLS { piece[i] = 0; }
    for n in b_len[b] {
        let at = b_start[b] + n;
        piece[pool_y[at] * W + pool_x[at]] = pool_k[at];
    }
    draw_blocks(piece, round(b_dx[b]), b_dy[b], show, true);
}

fn crane(x: f64, y: f64, high: f64, t: f64) {
    let swing = 0.25 * sin(t * 0.3 + x);
    for i in 2 { rod3(x - 2 + i * 4, y, 0, x - 2 + i * 4, y, high, 0.6, "#ffc02e"); }
    for i in 9 { rod3(x - 2, y, i * high / 9, x + 2, y, (i + 1) * high / 9, 0.4, "#ffc02e"); }
    push3(x, y, high, swing);
    shape3(ROUND, 0, 0, 1, 6, 5, 6, "#ffc02e");
    rod3(-16, 0, 4, 44, 0, 4, 0.8, "#ffc02e");
    rod3(0, 0, 12, 40, 0, 4, 0.3, "#5a6480");
    rod3(0, 0, 12, -14, 0, 4, 0.3, "#5a6480");
    rod3(0, 0, 2, 0, 0, 12, 0.6, "#ffc02e");
    shape3(BLOCK, -14, 0, 1, 7, 4, 5, "#5a6480");
    rod3(32, 0, 4, 32, 0, -14, 0.25, "#5a6480");
    shape3(HEX, 32, 0, -15, 3, 3, 3, "#ff5a3c");
    pop3();
}

fn harbour(t: f64) {
    shape3(BLOCK, 80, -150, -8, 700, 260, 2, "#3fa7d8", WAVES);
    shape3(BLOCK, 80, 40, -4, 420, 90, 8, "#c9b99a", GRAIN);
    shape3(BLOCK, 80, 74, -3.8, 420, 24, 8, "#8b93a6", GRAIN);
    for i in 14 { shape3(BLOCK, -30 + i * 17.0, 74, 0.3, 8, 1.2, 0.3, "#fff3d0"); }
    shape3(BLOCK, 80, 62, 0.4, 420, 1.4, 1.4, "#e8dcc4");
    for i in 8 { shape3(PEAK, -60 + i * 44.0, -260, -8, 90, 60, 40 + 40 * scenic_seed(i), if i % 2 == 0 { "#7fa6c8" } else { "#92b5d2" }); }
    crane(-2, 0, 84, t);
    crane(152, -14, 70, t + 9);
    // A ship crossing behind.
    let x = (t * 3 + 60) % 300.0 - 70;
    push3(x, -70, -5 + 0.5 * sin(t));
    shape3(ROUND, 0, 0, 3, 54, 12, 9, "#e2463c");
    for i in 7 { shape3(BLOCK, -20 + i * 5.6, 0, 10 + (i % 3) * 2, 5, 9, 6 + (i % 3) * 4, ["#ffc02e", "#3fc0a0", "#5a7df0", "#ff8a4c"][i % 4]); }
    shape3(ROUND, 21, 0, 14, 8, 9, 14, "#ffffff");
    pop3();
    for i in 5 {
        let u = (scenic_seed(i) * 260 + t * 2) % 260.0 - 50;
        for k in 3 { shape3(ROCK, u + k * 11.0, -180, 104 + 22 * scenic_seed(i + 5), 22 - 5 * abs(k - 1.0), 10, 10, "#ffffff"); }
    }
    // Cones and barriers keep people out.
    for i in 9 { shape3(CONE, 4 + i * 19.0, 62, 2.4, 3, 3, 5, "#ff7a2e"); }
}

fn draw_world(show: bool, t: f64) {
    harbour(t);
    draw_blocks(solid, 0, 0, show, false);
    for b in MAXBODY { if b_on[b] == 1 { draw_falling(b, show); } }

    // Chips and dust.
    for s in MAXSPARK {
        if s_life[s] <= 0 { continue; }
        let u = clamp(s_life[s] / 1.1, 0.0, 1.0);
        let y = 48 + 12 * sin(s * 2.4) * (1.2 - u);
        let z = GROUND - s_y[s];
        if s % 3 == 0 {
            let d = (3 + (1 - u) * 9) * min(1.0, u * 3);
            shape3(ROCK, s_x[s], y + 6, z + 2, d, d, d * 0.8, if s_k[s] == 2 { "#fff8ea" } else { "#ffd9c4" });
        } else {
            let d = 1.9 * min(1.0, s_life[s] * 2.5);
            shape3(GEM, s_x[s], y + 8, z + 0.8, d * 1.4, d * 1.4, d * 1.4, if s_k[s] == 2 { "#f2ead8" } else { "#e2603f" }, 0, s + t * 6);
        }
    }

    for p in 4 {
        if p_on[p] == 0 { continue; }
        shape3(BALL, p_x[p], 45, GROUND - p_y[p], 6.4, 6.4, 6.4, "#3a4058", METAL);
        let speed = max(1.0, hypot(p_vx[p], p_vy[p]));
        for k in 6 {
            let d = 3.6 - k * 0.5;
            shape3(ROCK, p_x[p] - p_vx[p] / speed * (4 + k * 3), 45, GROUND - p_y[p] + p_vy[p] / speed * (4 + k * 3), d, d, d, if k < 3 { "#ffd45c" } else { "#ff8a3c" }, NEON);
        }
    }
    let age = tick * STEP - flash_t;
    if age >= 0 && age < 0.35 {
        let u = age / 0.35;
        for k in 12 {
            let a = k * 0.52;
            let d = 7 * (1 - u);
            shape3(ROCK, flash_x + 15 * sqrt(u) * cos(a), 57, GROUND - flash_y + 15 * sqrt(u) * sin(a), d, d, d, if k % 2 == 0 { "#fff0a8" } else { "#ff8a3c" }, NEON, a);
        }
    }
    finish3();

    round_rect(3, 3, if show { 92 } else { 45 }, 9.4, 3, "rgba(30,40,80,0.90)");
    label(if check_on { "COLLAPSE ON" } else { "NO COLLAPSE" }, 7, 5.7, if check_on { "#8dffbe" } else { "#ffc07a" }, 4);
    if show {
        round_rect(46, 5.6, 4, 4, 1, "#2f9dff");
        label("HELD", 52, 5.7, "#ffffff", 4);
        round_rect(68, 5.6, 4, 4, 1, "#ff2f55");
        label("LOOSE", 74, 5.7, "#ffffff", 4);
    }
}

export "structural-collapse" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(time, -0.16, 0.13, 0.96, "#4aa8f0", "#e4f6ff", 80, 45, 38, 440);
    check_on = toggle("check");
    let show = toggle("tint");
    if !ready { build_world(); ready = true; }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if target < tick * STEP - 0.05 { build_world(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 1000 } else { 6 };
    for n in min(behind, cap) { world_step(); }

    // The pointer fires a ball at the height it is over, from the nearer side.
    if hover && tick * STEP - last_fire > 0.55 {
        last_fire = tick * STEP;
        let row = clamp(floor((GROUND - pick3(2, px, py, 55, true)) / CELL) as i64, 0, H - 1);
        fire(if px < 80.0 { 0 } else { 1 }, row);
    }

    draw_world(show, time);
}
