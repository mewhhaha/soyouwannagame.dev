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

fn brick(x: i64, y: i64) -> const u8[:] {
    let v = (x * 5 + y * 11 + (y / 2) * 3) % 4;
    return if v == 0 { "#b5533c" } else if v == 1 { "#a64a37" } else if v == 2 { "#bd5c43" } else { "#ad4f3a" };
}

fn concrete(x: i64, y: i64) -> const u8[:] {
    let v = (x * 3 + y * 7) % 3;
    return if v == 0 { "#aab0c8" } else if v == 1 { "#9fa6c0" } else { "#b2b8cf" };
}

fn paint_cell(x: f64, y: f64, kind: i64, gx: i64, gy: i64) {
    // A darker block underneath, with the face inset a little, makes the seams between blocks.
    rect(x, y, CELL, CELL, if kind == 2 { "#7d84a0" } else { "#7a3426" });
    rect(x + 0.12, y + 0.12, CELL - 0.24, CELL - 0.24, if kind == 2 { concrete(gx, gy) } else { brick(gx, gy) });
}

fn draw_world(show: bool) {
    rect(0, 0, 160, 100, "#243063");
    rect(0, 46, 160, 34, "#2f3b78");
    ell(24, 20, 6, 6, "#ffe9a6");
    for y in H {
        for x in W {
            let i = y * W + x;
            if back[i] != 0 && solid[i] == 0 { rect(x * CELL, y * CELL, CELL, CELL, "#363b6e"); }
        }
    }
    // The earth.
    rect(0, GROUND, 160, 20, "#5d4033");
    rect(0, GROUND, 160, 2.2, "#58bb5e");
    for y in H {
        for x in W {
            let i = y * W + x;
            if solid[i] != 0 {
                paint_cell(x * CELL, y * CELL, solid[i], x, y);
                if show && tint[i] == 1 {
                    opacity(0.3);
                    rect(x * CELL, y * CELL, CELL, CELL, "#43b0ff");
                    opacity(1);
                }
            }
        }
    }
    // Falling pieces, drawn at their own height.
    for b in MAXBODY {
        if b_on[b] == 0 { continue; }
        let ox = round(b_dx[b]);
        for n in b_len[b] {
            let at = b_start[b] + n;
            paint_cell((pool_x[at] + ox) * CELL, (pool_y[at] + b_dy[b]) * CELL, pool_k[at], pool_x[at], pool_y[at]);
            if show {
                opacity(0.5);
                rect((pool_x[at] + ox) * CELL, (pool_y[at] + b_dy[b]) * CELL, CELL, CELL, "#ff5d6c");
                opacity(1);
            }
        }
    }
    for s in MAXSPARK {
        if s_life[s] > 0.0 {
            opacity(min(1.0, s_life[s] * 2.5));
            rect(s_x[s], s_y[s], 1.3, 1.3, if s_k[s] == 2 { "#c8cde2" } else { "#d9694d" });
            opacity(1);
        }
    }
    for p in 4 {
        if p_on[p] == 1 {
            ell(p_x[p], p_y[p], 2.0, 2.0, "#1a1c33");
            ell(p_x[p] - 0.5, p_y[p] - 0.5, 0.7, 0.7, "#9aa0c8");
        }
    }
    // A flash where something hit.
    let age = tick * STEP - flash_t;
    if age >= 0.0 && age < 0.25 {
        opacity(1.0 - age / 0.25);
        ring(flash_x, flash_y, 4.0 + age * 40.0, "#ffe9a6");
        opacity(1);
    }
}

export "structural-collapse" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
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
        let row = clamp(floor(py / CELL) as i64, 0, H - 1);
        fire(if px < 80.0 { 0 } else { 1 }, row);
    }

    draw_world(show);
}
