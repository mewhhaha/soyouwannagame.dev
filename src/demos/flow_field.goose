namespace flow_field_lesson;
import stage;
import std;
import math;

// One flood fill from the goal gives every cell its distance to the goal.
// Each unit then reads its own cell and walks toward the neighbour with the smaller number.
// The fill runs once whatever the number of units: 600 units cost the same search as one.

let GW = 40;
let GH = 25;
let CELLS = 1000;
let TS = 4.0;
let MAXU = 600;
let STEP = 1.0 / 60.0;
let LOOP = 24.0;
let SPEED = 15.0;

var wall: u8[1000] = [0; 1000];
var dist: i64[1000] = [-1; 1000];   // steps to the goal, or -1 when the goal cannot be reached
var fx: f64[1000] = [0.0; 1000];    // the direction downhill, one per cell
var fy: f64[1000] = [0.0; 1000];
var queue: i64[1000] = [0; 1000];

var ux: f64[600] = [0.0; 600];
var uy: f64[600] = [0.0; 600];
var vx: f64[600] = [0.0; 600];
var vy: f64[600] = [0.0; 600];
var head: i64[1000] = [-1; 1000];   // first unit in each cell, for finding neighbours cheaply
var next: i64[600] = [-1; 600];

var seed = 1;
var ticks = 0;
var last_time = -1.0;
var goal_cell = -1;
var field_goal = -2;
var field_dirty = true;
var pointer_goal = -1;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn fill_walls(x0: i64, y0: i64, x1: i64, y1: i64) {
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            if x >= 0 && y >= 0 && x < GW && y < GH { wall[y * GW + x] = 1; }
        }
    }
}

fn build_map() {
    for i in CELLS { wall[i] = 0; }
    fill_walls(0, 0, GW - 1, 0);
    fill_walls(0, GH - 1, GW - 1, GH - 1);
    fill_walls(0, 0, 0, GH - 1);
    fill_walls(GW - 1, 0, GW - 1, GH - 1);
    // A wall with two doorways.
    fill_walls(13, 1, 14, 23);
    for y in 4..8 { wall[y * GW + 13] = 0; wall[y * GW + 14] = 0; }
    for y in 17..21 { wall[y * GW + 13] = 0; wall[y * GW + 14] = 0; }
    // A cup that opens to the east: a unit walking straight at the goal inside it gets stuck on the wrong side.
    fill_walls(29, 7, 30, 17);
    fill_walls(29, 7, 36, 8);
    fill_walls(29, 16, 36, 17);
    // Some rubble.
    fill_walls(19, 5, 20, 6);
    fill_walls(19, 15, 21, 16);
    fill_walls(23, 10, 24, 11);
    fill_walls(21, 20, 22, 21);
    fill_walls(5, 6, 6, 7);
    fill_walls(6, 17, 8, 18);
}

fn nearest_open(c: i64) -> i64 {
    if wall[c] == 0 { return c; }
    let cx = c % GW;
    let cy = c / GW;
    for r in 1..8 {
        for dy in -r..r + 1 {
            for dx in -r..r + 1 {
                let x = cx + dx;
                let y = cy + dy;
                if x > 0 && y > 0 && x < GW - 1 && y < GH - 1 && wall[y * GW + x] == 0 { return y * GW + x; }
            }
        }
    }
    return c;
}

// The one search. Start at the goal with distance 0 and spread outwards, one step per ring.
fn flood(goal: i64) {
    for i in CELLS { dist[i] = -1; }
    var qh = 0;
    var qt = 1;
    queue[0] = goal;
    dist[goal] = 0;
    while qh < qt {
        let c = queue[qh];
        qh = qh + 1;
        let cx = c % GW;
        let cy = c / GW;
        for d in 4 {
            let nx = cx + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
            let ny = cy + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
            if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
            let n = ny * GW + nx;
            if wall[n] == 0 && dist[n] < 0 {
                dist[n] = dist[c] + 1;
                queue[qt] = n;
                qt = qt + 1;
            }
        }
    }
    // Turn the numbers into directions: look east, west, south and north and head for the smallest.
    for i in CELLS {
        fx[i] = 0.0;
        fy[i] = 0.0;
        if dist[i] < 0 { continue; }
        let cx = i % GW;
        let cy = i / GW;
        let here = dist[i] as f64;
        var e = here + 1.0;
        var w = here + 1.0;
        var s = here + 1.0;
        var n = here + 1.0;
        if cx + 1 < GW && dist[i + 1] >= 0 { e = dist[i + 1] as f64; }
        if cx > 0 && dist[i - 1] >= 0 { w = dist[i - 1] as f64; }
        if cy + 1 < GH && dist[i + GW] >= 0 { s = dist[i + GW] as f64; }
        if cy > 0 && dist[i - GW] >= 0 { n = dist[i - GW] as f64; }
        let gx = w - e;
        let gy = n - s;
        let len = hypot(gx, gy);
        if len > 0.0 {
            fx[i] = gx / len;
            fy[i] = gy / len;
        }
    }
    field_goal = goal;
}

// ---- the crowd ----

fn is_wall_at(x: f64, y: f64) -> bool {
    let cx = floor(x / TS) as i64;
    let cy = floor(y / TS) as i64;
    if cx < 0 || cy < 0 || cx >= GW || cy >= GH { return true; }
    return wall[cy * GW + cx] == 1;
}

fn place_units() {
    seed = 99;
    for i in MAXU {
        var x = 0.0;
        var y = 0.0;
        var tries = 0;
        x = 8.0 + rnd() * 144.0;
        y = 8.0 + rnd() * 84.0;
        while is_wall_at(x, y) && tries < 40 {
            x = 8.0 + rnd() * 144.0;
            y = 8.0 + rnd() * 84.0;
            tries = tries + 1;
        }
        ux[i] = x;
        uy[i] = y;
        vx[i] = 0.0;
        vy[i] = 0.0;
    }
}

fn restart() {
    build_map();
    place_units();
    ticks = 0;
    field_dirty = true;
}

// Where the goal is: it visits five spots, gliding between them.
fn goal_point(t: f64) -> f64[2] {
    let px = [6.5, 22.5, 33.5, 24.5, 6.5];
    let py = [12.5, 19.5, 12.5, 4.5, 12.5];
    let seg = 24.0 / 5.0;
    let k = floor(t / seg) as i64 % 5;
    let prev = (k + 4) % 5;
    let local = t - k * seg;
    let glide = clamp(local / 1.6, 0.0, 1.0);
    let e = glide * glide * (3.0 - 2.0 * glide);
    return [px[prev] + (px[k] - px[prev]) * e, py[prev] + (py[k] - py[prev]) * e];
}

fn sim_tick(n: i64) {
    let t = ticks * STEP;
    let gp = goal_point(t);
    goal_cell = if pointer_goal >= 0 { pointer_goal } else { nearest_open(floor(gp[1]) as i64 * GW + floor(gp[0]) as i64) };
    if goal_cell != field_goal || field_dirty {
        flood(goal_cell);
        field_dirty = false;
    }
    ticks = ticks + 1;
    // Put every unit in a bucket for its cell, so that neighbours are quick to find.
    for i in CELLS { head[i] = -1; }
    for i in n {
        let c = clamp(floor(uy[i] / TS) as i64, 0, GH - 1) * GW + clamp(floor(ux[i] / TS) as i64, 0, GW - 1);
        next[i] = head[c];
        head[c] = i;
    }
    for i in n {
        let cx = clamp(floor(ux[i] / TS) as i64, 0, GW - 1);
        let cy = clamp(floor(uy[i] / TS) as i64, 0, GH - 1);
        let c = cy * GW + cx;
        // Walk downhill, the only thing the unit needs to know.
        var dx = fx[c] * SPEED;
        var dy = fy[c] * SPEED;
        // Do not crowd: push away from units that are too close.
        var sx = 0.0;
        var sy = 0.0;
        for oy in -1..2 {
            for ox in -1..2 {
                let nx = cx + ox;
                let ny = cy + oy;
                if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
                var j = head[ny * GW + nx];
                while j >= 0 {
                    if j != i {
                        let ex = ux[i] - ux[j];
                        let ey = uy[i] - uy[j];
                        let d2 = ex * ex + ey * ey;
                        if d2 < 6.0 && d2 > 0.0001 {
                            let d = sqrt(d2);
                            sx = sx + ex / d * (2.4 - d);
                            sy = sy + ey / d * (2.4 - d);
                        }
                    }
                    j = next[j];
                }
            }
        }
        dx = dx + sx * 14.0;
        dy = dy + sy * 14.0;
        vx[i] = vx[i] + (dx - vx[i]) * 0.2;
        vy[i] = vy[i] + (dy - vy[i]) * 0.2;
        // Move one axis at a time, so a unit slides along a wall instead of sticking to it.
        let nx = ux[i] + vx[i] * STEP;
        let ny = uy[i] + vy[i] * STEP;
        if !is_wall_at(nx, uy[i]) { ux[i] = nx; } else { vx[i] = 0.0; }
        if !is_wall_at(ux[i], ny) { uy[i] = ny; } else { vy[i] = 0.0; }
        if is_wall_at(ux[i], uy[i]) {
            // A wall was drawn on top of it: step out to the nearest open cell.
            let o = nearest_open(c);
            ux[i] = (o % GW) * TS + TS / 2;
            uy[i] = (o / GW) * TS + TS / 2;
        }
    }
}

// ---- drawing ----

// Near the goal is warm, far away is cold, in bands of five steps.
let RAMP = ["#ffe66d", "#ffbe55", "#ff8f5a", "#ff6b78", "#e2509a", "#b94bb4", "#8a4fc4", "#6657c9",
            "#4a68cc", "#3a7ac4", "#318bb5", "#2c98a4", "#289c93", "#259a88"];

fn draw_field() {
    for i in CELLS {
        if wall[i] == 1 { continue; }
        let x = (i % GW) * TS;
        let y = (i / GW) * TS;
        if dist[i] < 0 { continue; }
        let band = min(dist[i] / 5, 13);
        opacity(0.6);
        rect(x, y, TS, TS, RAMP[band]);
        opacity(1.0);
    }
    // One arrow per cell: where a unit standing here would walk.
    for i in CELLS {
        if wall[i] == 1 || dist[i] <= 0 { continue; }
        let cx = (i % GW) * TS + TS / 2;
        let cy = (i / GW) * TS + TS / 2;
        let ax = fx[i];
        let ay = fy[i];
        let tx = cx + ax * 1.5;
        let ty = cy + ay * 1.5;
        line(cx - ax * 1.3, cy - ay * 1.3, tx, ty, "rgba(10,12,28,0.55)");
        line(tx, ty, tx - ax * 1.0 - ay * 0.8, ty - ay * 1.0 + ax * 0.8, "rgba(10,12,28,0.55)");
        line(tx, ty, tx - ax * 1.0 + ay * 0.8, ty - ay * 1.0 - ax * 0.8, "rgba(10,12,28,0.55)");
    }
}

let UNIT = ["#f3f4ff", "#8ae2cf", "#ff9fc0", "#ffe08a"];

export "flow-field" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 {
        restart();
    }
    last_time = t;
    let n = clamp(number_control("units", 300) as i64, 20, MAXU);
    let target = floor(t * 60.0) as i64;
    while ticks < target { sim_tick(n); }

    // The pointer moves the goal, or draws walls if that control is on.
    pointer_goal = -1;
    if hover {
        let cx = floor(px / TS) as i64;
        let cy = floor(py / TS) as i64;
        if toggle("draw") {
            for oy in -1..2 {
                for ox in -1..2 {
                    let x = cx + ox;
                    let y = cy + oy;
                    if x > 0 && y > 0 && x < GW - 1 && y < GH - 1 && y * GW + x != goal_cell { wall[y * GW + x] = 1; }
                }
            }
            flood(goal_cell);
        } else if cx > 0 && cy > 0 && cx < GW - 1 && cy < GH - 1 && wall[cy * GW + cx] == 0 {
            pointer_goal = cy * GW + cx;
            if pointer_goal != field_goal {
                goal_cell = pointer_goal;
                flood(goal_cell);
            }
        }
    }

    draw_image("bg/hull.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    // Floor tiles in two shades.
    for i in CELLS {
        if wall[i] == 0 && ((i % GW) + (i / GW)) % 2 == 0 { rect((i % GW) * TS, (i / GW) * TS, TS, TS, "#17222c"); }
    }
    if toggle("field") { draw_field(); }
    for i in CELLS {
        if wall[i] == 1 {
            let x = (i % GW) * TS;
            let y = (i / GW) * TS;
            rect(x, y, TS, TS, "#3a4660");
            if i >= GW && wall[i - GW] == 0 { rect(x, y, TS, 0.9, "#5b6a8c"); }
            if i < CELLS - GW && wall[i + GW] == 0 { rect(x, y + TS - 1.0, TS, 1.0, "#262f44"); }
        }
    }
    for i in n {
        ell(ux[i], uy[i], 1.5, 1.5, "#0b1020");
        ell(ux[i], uy[i], 1.1, 1.1, UNIT[i % 4]);
    }
    // The goal.
    let gx = (goal_cell % GW) * TS + TS / 2;
    let gy = (goal_cell / GW) * TS + TS / 2;
    ring(gx, gy, 3.4, "#ffffff");
    ring(gx, gy, 2.2, "#ffd447");
    rect(gx - 0.5, gy - 1.5, 1.0, 3.0, "#ffd447");
}
