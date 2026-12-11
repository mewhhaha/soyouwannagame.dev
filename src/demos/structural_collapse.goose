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

// ---- Teardown Daytime Coastal & 3D-Shaded Voxel Rendering ----

fn brick(x: i64, y: i64) -> const u8[:] {
    let v = (x * 5 + y * 11 + (y / 2) * 3) % 4;
    return if v == 0 { "#cc5d42" } else if v == 1 { "#b84e36" } else if v == 2 { "#d66b4c" } else { "#c2563c" };
}

fn concrete(x: i64, y: i64) -> const u8[:] {
    let v = (x * 3 + y * 7) % 3;
    return if v == 0 { "#d2d9e6" } else if v == 1 { "#c4ccd9" } else { "#dce2ee" };
}

fn paint_cell(x: f64, y: f64, kind: i64, gx: i64, gy: i64) {
    // Crisp 3D-shaded Teardown voxel block: dark underside bevel, sunlit top-left rim, textured core!
    let base_shadow = if kind == 2 { "#7c889e" } else { "#752c1e" };
    let hi_rim = if kind == 2 { "#f2f6ff" } else { "#ed987b" };
    let face = if kind == 2 { concrete(gx, gy) } else { brick(gx, gy) };
    rect(x, y, CELL, CELL, base_shadow);
    rect(x, y, CELL - 0.35, CELL - 0.35, hi_rim);
    rect(x + 0.32, y + 0.32, CELL - 0.65, CELL - 0.65, face);
}

fn draw_coastal_backdrop(t: f64) {
    // Bright sunlit Teardown Nordic coastal sky gradient!
    grad_rect(0.0, 0.0, 160.0, 62.0, "#4c9beb", "#c9ebff");
    additive(true);
    opacity(0.65);
    radial_glow(22.0, 14.0, 32.0, "#fff8d6", "#00000000");
    additive(false);
    opacity(1.0);
    ell(22.0, 14.0, 5.2, 5.2, "#fffbe8");

    // Soft sunlit daytime cumulus clouds drifting slowly.
    for c in 4 {
        let cx = ((c * 44.0 + t * (1.2 + (c % 2) * 0.5)) % 184.0) - 12.0;
        let cy = 11.0 + (c % 3) * 8.5;
        opacity(0.88);
        ell(cx, cy, 13.0, 4.2, "#ffffff");
        ell(cx - 7.0, cy + 1.2, 8.0, 3.2, "#f0f7ff");
        ell(cx + 8.0, cy + 1.4, 9.0, 3.0, "#f0f7ff");
        ell(cx + 2.0, cy - 2.2, 7.0, 3.6, "#ffffff");
        opacity(1.0);
    }

    // Distant Nordic coastal hills & evergreen island silhouette.
    tri(0.0, 62.0, 28.0, 48.0, 68.0, 62.0, "#6fa0bd");
    tri(55.0, 62.0, 96.0, 45.0, 142.0, 62.0, "#5e91b0");
    tri(120.0, 62.0, 154.0, 50.0, 160.0, 62.0, "#6fa0bd");

    // Sunlit ocean horizon (y = 62..80) with sparkling surface sheen.
    grad_rect(0.0, 62.0, 160.0, 18.0, "#2f89cf", "#1a5f99");
    line_w(0.0, 62.2, 160.0, 62.2, "#d8f4ff", 0.9);
    for k in 9 {
        let wx = ((k * 19.0 + t * 2.5) % 156.0) + 2.0;
        let wy = 65.0 + (k % 4) * 3.4;
        opacity(0.45);
        line_w(wx, wy, wx + 6.5, wy, "#d6f4ff", 0.6);
    }
    opacity(1.0);

    // Coastal seawall terrace, emerald lawn & concrete foundation at GROUND (y = 80).
    grad_rect(0.0, GROUND, 160.0, 20.0, "#75808f", "#48505e");
    grad_rect(0.0, GROUND, 160.0, 4.2, "#58bd53", "#368a39");
    rect(0.0, GROUND, 160.0, 1.1, "#98ed7e");
    line_w(0.0, GROUND + 4.4, 160.0, GROUND + 4.4, "#9aa6b8", 0.8);
    // Concrete retaining wall seams.
    for k in 10 {
        line_w(k * 16.0 + 6.0, GROUND + 4.6, k * 16.0 + 6.0, 100.0, "#3b424f", 0.7);
    }
}

fn draw_back_apartment_cell(x: i64, y: i64) {
    let sx = x * CELL;
    let sy = y * CELL;
    // Reflective sky-blue glass window bays & sunlit mullions inside the apartment towers!
    let in_left = x >= 8 && x <= 21;
    let in_right = x >= 42 && x <= 55;
    var is_window = false;
    if in_left && ((y >= 17 && y <= 19) || (y >= 24 && y <= 25)) && ((x >= 11 && x <= 13) || (x >= 16 && x <= 18) || x <= 9 || x >= 20) {
        is_window = true;
    }
    if in_right && ((y >= 11 && y <= 13) || (y >= 18 && y <= 20) || (y >= 25 && y <= 27)) && ((x >= 45 && x <= 47) || (x >= 50 && x <= 52) || x <= 43 || x >= 54) {
        is_window = true;
    }
    if is_window {
        rect(sx, sy, CELL, CELL, "#4c6a85");
        rect(sx + 0.2, sy + 0.2, CELL - 0.4, CELL - 0.4, if (x + y) % 3 == 0 { "#a8e6ff" } else { "#7cc6f0" });
        // Crisp diagonal glass sky reflection!
        line_w(sx + 0.3, sy + CELL - 0.3, sx + CELL - 0.3, sy + 0.3, "#e8f8ff", 0.45);
    } else {
        // Warm recessed Nordic apartment interior wall.
        rect(sx, sy, CELL, CELL, "#586278");
        rect(sx + 0.15, sy + 0.15, CELL - 0.3, CELL - 0.3, if y % 2 == 0 { "#6b748a" } else { "#626b80" });
    }
}

fn draw_rooftop_vents() {
    // Metallic rooftop HVAC vents & antenna that remain only while roof concrete cells are intact!
    if solid[14 * W + 12] == 2 && solid[14 * W + 15] == 2 {
        let rx = 12.0 * CELL;
        let ry = 14.0 * CELL;
        rect(rx, ry - 4.2, 8.5, 4.2, "#8c98ad");
        rect(rx + 0.5, ry - 3.8, 7.5, 1.0, "#d4deed");
        for v in 3 { line_w(rx + 1.5, ry - 2.4 + v * 0.85, rx + 7.0, ry - 2.4 + v * 0.85, "#4a5366", 0.45); }
    }
    if solid[8 * W + 45] == 2 && solid[8 * W + 49] == 2 {
        let rx = 45.0 * CELL;
        let ry = 8.0 * CELL;
        rect(rx, ry - 5.0, 9.5, 5.0, "#7f8ca3");
        rect(rx + 0.6, ry - 4.5, 8.3, 1.2, "#dce4f2");
        rect(rx + 2.0, ry - 2.8, 5.5, 2.0, "#414a5c");
        // Rooftop steel radio mast.
        if solid[8 * W + 53] == 2 {
            let ax = 53.5 * CELL;
            line_w(ax, ry, ax, ry - 7.5, "#3a4254", 0.8);
            line_w(ax - 2.2, ry - 5.5, ax + 2.2, ry - 5.5, "#6c7890", 0.6);
            ell(ax, ry - 7.7, 0.8, 0.8, "#ff4d5e");
        }
    }
}

fn draw_world(show: bool, t: f64) {
    draw_coastal_backdrop(t);

    // Subtle ground contact shadow beneath the two apartment towers.
    opacity(0.28);
    ell(37.0, GROUND + 0.8, 19.0, 2.2, "#1c2836");
    ell(122.0, GROUND + 0.8, 19.0, 2.2, "#1c2836");
    opacity(1.0);

    // Interior walls & reflective sky-blue glass windows behind intact towers.
    for y in H {
        for x in W {
            let i = y * W + x;
            if back[i] != 0 && solid[i] == 0 {
                draw_back_apartment_cell(x, y);
            }
        }
    }

    draw_rooftop_vents();

    // Solid 3D-shaded terracotta brick & concrete voxel blocks.
    for y in H {
        for x in W {
            let i = y * W + x;
            if solid[i] != 0 {
                paint_cell(x * CELL, y * CELL, solid[i], x, y);
                if show && tint[i] == 1 {
                    opacity(0.38);
                    rect(x * CELL, y * CELL, CELL, CELL, "#29b6ff");
                    opacity(1.0);
                }
            }
        }
    }

    // Falling disconnected chunks tumbling smoothly!
    for b in MAXBODY {
        if b_on[b] == 0 { continue; }
        let ox = round(b_dx[b]);
        for n in b_len[b] {
            let at = b_start[b] + n;
            let px = (pool_x[at] + ox) * CELL;
            let py = (pool_y[at] + b_dy[b]) * CELL;
            // Subtle drop shadow behind detached falling chunk.
            opacity(0.22);
            rect(px + 0.8, py + 0.8, CELL, CELL, "#0b1220");
            opacity(1.0);
            paint_cell(px, py, pool_k[at], pool_x[at], pool_y[at]);
            if show {
                opacity(0.55);
                rect(px, py, CELL, CELL, "#ff3b52");
                opacity(1.0);
            }
        }
    }

    // Billowing volumetric demolition dust clouds & tumbling shaded voxel rubble chips!
    for s in MAXSPARK {
        if s_life[s] > 0.0 {
            let u = clamp(s_life[s] / 1.1, 0.0, 1.0);
            if s % 3 == 0 {
                // Volumetric expanding dust puff!
                let dr = 1.6 + (1.0 - u) * 4.5;
                opacity(0.38 * u);
                ell(s_x[s], s_y[s], dr, dr * 0.88, if s_k[s] == 2 { "#e4eaf2" } else { "#d9b49c" });
                opacity(0.22 * u);
                ell(s_x[s] - dr * 0.25, s_y[s] - dr * 0.25, dr * 0.65, dr * 0.6, "#ffffff");
                opacity(1.0);
            } else {
                // Shaded tumbling voxel debris chip.
                opacity(min(1.0, s_life[s] * 2.5));
                rect(s_x[s], s_y[s], 1.7, 1.7, if s_k[s] == 2 { "#7c889e" } else { "#752c1e" });
                rect(s_x[s], s_y[s], 1.25, 1.25, if s_k[s] == 2 { "#dce2ee" } else { "#d66b4c" });
                opacity(1.0);
            }
        }
    }

    // Flying iron demolition cannonballs with fiery ember smoke trails.
    for p in 4 {
        if p_on[p] == 1 {
            let speed = max(1.0, hypot(p_vx[p], p_vy[p]));
            let tx = p_x[p] - p_vx[p] / speed * 8.0;
            let ty = p_y[p] - p_vy[p] / speed * 8.0;
            opacity(0.55);
            line_w(p_x[p], p_y[p], tx, ty, "#ff9e42", 2.4);
            opacity(1.0);
            ell(p_x[p], p_y[p], 2.2, 2.2, "#1b202e");
            ell(p_x[p] - 0.6, p_y[p] - 0.6, 0.85, 0.85, "#c4d0e6");
        }
    }

    // Dramatic Teardown impact blast flash, shockwave ring & expanding smoke burst!
    let age = tick * STEP - flash_t;
    if age >= 0.0 && age < 0.42 {
        let u = age / 0.42;
        opacity((1.0 - u) * 0.55);
        ell(flash_x, flash_y, 3.0 + u * 13.0, 2.6 + u * 11.5, "#e8dfd5");
        if age < 0.25 {
            let fu = age / 0.25;
            additive(true);
            opacity(1.0 - fu);
            radial_glow(flash_x, flash_y, 7.0 + fu * 16.0, "#ffae38", "#00000000");
            ring_w(flash_x, flash_y, 4.0 + fu * 18.0, "#fff2b0", 1.3);
            additive(false);
        }
        opacity(1.0);
    }

    // Crisp top-left status & connectivity legend pill.
    opacity(0.82);
    round_rect(3.0, 3.0, if show { 68.0 } else { 44.0 }, if show { 15.0 } else { 9.0 }, 1.8, "#0f1726");
    opacity(1.0);
    box(3.0, 3.0, if show { 68.0 } else { 44.0 }, if show { 15.0 } else { 9.0 }, "#7a94bd");
    label(if check_on { "COLLAPSE ON" } else { "NO COLLAPSE" }, 6.0, 5.2, if check_on { "#6effb2" } else { "#ffb86b" }, 3.5);
    if show {
        rect(6.0, 12.2, 3.2, 3.2, "#29b6ff");
        label("GROUNDED", 10.6, 12.0, "#cceaff", 3.1);
        rect(43.0, 12.2, 3.2, 3.2, "#ff3b52");
        label("LOOSE", 47.6, 12.0, "#ffb8c0", 3.1);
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

    draw_world(show, time);
}
