namespace path_smoothing_lesson;
import stage;
import kit;
import std;
import math;

let COLS = 32;
let ROWS = 20;
let CELL = 5.0;
let SPEED = 36.0;
let LOOP = 90.0;
let PAUSE = 0.7;     // how long the units rest at each stop

// Walls as blocks of cells: x, y, width, height.
let BLOCKS = [[9, 7, 3, 4], [22, 6, 4, 3], [15, 2, 2, 5], [6, 13, 5, 2], [21, 14, 3, 3], [26, 10, 3, 4]];
// The stops the two units travel between.
let STOPS = [[3, 3], [18, 17], [29, 4], [10, 12]];

struct World {
    leg: i64 = 0, rest: f64 = 0,
    rx: f64[200] = [0.0; 200], ry: f64[200] = [0.0; 200], rn: i64 = 0, rlen: f64 = 0,
    sx: f64[200] = [0.0; 200], sy: f64[200] = [0.0; 200], sn: i64 = 0, slen: f64 = 0,
    a: f64 = 0, b: f64 = 0,    // distance walked along the grid path and along the smoothed path
    smooth: bool = true,
}
var w = World {};

fn blocked(cx: i64, cy: i64) -> bool {
    if cx < 0 || cy < 0 || cx >= COLS || cy >= ROWS { return true; }
    for k in BLOCKS {
        if cx >= k[0] && cx < k[0] + k[2] && cy >= k[1] && cy < k[1] + k[3] { return true; }
    }
    return false;
}
fn wall_at(x: f64, y: f64) -> bool { return blocked(floor(x / CELL) as i64, floor(y / CELL) as i64); }

// A* over the grid, four neighbours. The straight-line distance as a guess keeps the route near
// the direct line, and moving only along the axes turns that line into stairs.
fn find_path(sx: i64, sy: i64, gx: i64, gy: i64) {
    var g = [999999.0; 640];
    var from = [-1; 640];
    var open = [false; 640];
    var done = [false; 640];
    let start = sy * COLS + sx;
    let goal = gy * COLS + gx;
    g[start] = 0;
    open[start] = true;
    for round in 640 {
        var best = -1;
        var best_f = 999999.0;
        for c in 640 {
            if !open[c] { continue; }
            let dx = (c % COLS - gx) as f64;
            let dy = (c / COLS - gy) as f64;
            // Among equal guesses, prefer cells close to the straight line from start to goal.
            let off = abs(dx * (sy - gy) - dy * (sx - gx));
            let f = g[c] + hypot(dx, dy) + 0.001 * off;
            if f < best_f { best_f = f; best = c; }
        }
        if best < 0 || best == goal { break; }
        open[best] = false;
        done[best] = true;
        for k in 4 {
            let nx = best % COLS + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = best / COLS + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if blocked(nx, ny) { continue; }
            let n = ny * COLS + nx;
            if done[n] || g[best] + 1 >= g[n] { continue; }
            g[n] = g[best] + 1;
            from[n] = best;
            open[n] = true;
        }
    }
    // Walk back from the goal, then store it start first.
    var count = 0;
    var c = goal;
    while c >= 0 && count < 200 {
        w.rx[count] = (c % COLS + 0.5) * CELL;
        w.ry[count] = (c / COLS + 0.5) * CELL;
        count += 1;
        c = from[c];
    }
    for i in count / 2 {
        let j = count - 1 - i;
        let x = w.rx[i];
        let y = w.ry[i];
        w.rx[i] = w.rx[j];
        w.ry[i] = w.ry[j];
        w.rx[j] = x;
        w.ry[j] = y;
    }
    w.rn = count;
}

// Can a unit about 3 units wide walk straight from one point to the other?
fn clear_line(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    let d = hypot(bx - ax, by - ay);
    if d < 0.01 { return true; }
    let nx = -(by - ay) / d * 1.5;
    let ny = (bx - ax) / d * 1.5;
    let n = floor(d / 1.0) as i64 + 1;
    for i in n + 1 {
        let f = (i as f64) / (n as f64);
        let x = ax + (bx - ax) * f;
        let y = ay + (by - ay) * f;
        if wall_at(x, y) || wall_at(x + nx, y + ny) || wall_at(x - nx, y - ny) { return false; }
    }
    return true;
}

// String pulling: from where you stand, skip ahead to the furthest waypoint you can see.
fn smooth_path() {
    var anchor = 0;
    w.sx[0] = w.rx[0];
    w.sy[0] = w.ry[0];
    var count = 1;
    while anchor < w.rn - 1 {
        var next = anchor + 1;
        var i = w.rn - 1;
        while i > anchor + 1 {
            if clear_line(w.rx[anchor], w.ry[anchor], w.rx[i], w.ry[i]) { next = i; break; }
            i -= 1;
        }
        w.sx[count] = w.rx[next];
        w.sy[count] = w.ry[next];
        count += 1;
        anchor = next;
    }
    w.sn = count;
}

fn length_of(xs: const f64[:], ys: const f64[:], n: i64) -> f64 {
    var total = 0.0;
    for i in n - 1 { total += hypot(xs[i + 1] - xs[i], ys[i + 1] - ys[i]); }
    return total;
}

// Where you are after walking `d` units along a path.
fn along(xs: const f64[:], ys: const f64[:], n: i64, d: f64) -> f64[2] {
    var left = d;
    for i in n - 1 {
        let len = hypot(xs[i + 1] - xs[i], ys[i + 1] - ys[i]);
        if left <= len {
            let f = if len > 0 { left / len } else { 0.0 };
            return [xs[i] + (xs[i + 1] - xs[i]) * f, ys[i] + (ys[i + 1] - ys[i]) * f];
        }
        left -= len;
    }
    return [xs[n - 1], ys[n - 1]];
}

fn start_leg() {
    let from = STOPS[w.leg % 4];
    let to = STOPS[(w.leg + 1) % 4];
    find_path(from[0], from[1], to[0], to[1]);
    smooth_path();
    w.rlen = length_of(w.rx[..], w.ry[..], w.rn);
    w.slen = length_of(w.sx[..], w.sy[..], w.sn);
    w.a = 0;
    w.b = 0;
    w.rest = 0;
}

fn step() {
    // The smoothed walker follows the stairs when smoothing is off.
    let stairs = !w.smooth;
    if w.a < w.rlen { w.a += SPEED * STEP; }
    if w.b < (if stairs { w.rlen } else { w.slen }) { w.b += SPEED * STEP; }
    let slow = if stairs { w.rlen } else { w.slen };
    if w.a >= w.rlen && w.b >= slow {
        w.rest += STEP;
        if w.rest > PAUSE {
            w.leg += 1;
            start_leg();
        }
    }
}

fn walker(x: f64, y: f64, color: const u8[:]) {
    ell(x, y, 2.6, 2.6, "rgba(0,0,0,0.5)");
    ell(x, y, 2.1, 2.1, color);
}

fn polyline(xs: const f64[:], ys: const f64[:], n: i64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0) {
    for i in n - 1 { line(xs[i], ys[i], xs[i + 1], ys[i + 1], color, dash, gap); }
}

export "path-smoothing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smooth = toggle("smooth");
    if smooth != w.smooth { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World { smooth: smooth, .. };
        start_leg();
    }
    for i in steps {
        tick(Input {});
        step();
    }

    draw_image("bg/reactor.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    for k in COLS + 1 { line(k * CELL, 0, k * CELL, 100, "rgba(120,130,200,0.07)"); }
    for k in ROWS + 1 { line(0, k * CELL, 160, k * CELL, "rgba(120,130,200,0.07)"); }
    for cy in ROWS {
        for cx in COLS {
            if blocked(cx, cy) {
                rect(cx * CELL, cy * CELL, CELL, CELL, "#2c3262");
                rect(cx * CELL, cy * CELL, CELL, 0.8, "#3d4585");
            }
        }
    }

    // The grid path: one waypoint per cell, so every turn is a stair step.
    polyline(w.rx[..], w.ry[..], w.rn, "rgba(255,93,108,0.85)");
    for i in w.rn { ell(w.rx[i], w.ry[i], 0.8, 0.8, RED); }
    // The smoothed path keeps only the waypoints that are still needed.
    if smooth {
        polyline(w.sx[..], w.sy[..], w.sn, "#8ae2cf");
        for i in w.sn { ring(w.sx[i], w.sy[i], 2.2, WHITE); }
    }

    let ra = along(w.rx[..], w.ry[..], w.rn, w.a);
    walker(ra[0], ra[1], RED);
    if smooth {
        let sa = along(w.sx[..], w.sy[..], w.sn, w.b);
        walker(sa[0], sa[1], MINT);
    }

    rect(100, 2, 58, if smooth { 17.0 } else { 9.0 }, "rgba(10,12,28,0.85)");
    label("GRID PATH", 102, 3.5, RED, 4);
    label_number(w.rn, 0, 156, 3.5, WHITE, 4, 2);
    if smooth {
        label("SMOOTHED", 102, 10.5, MINT, 4);
        label_number(w.sn, 0, 156, 10.5, WHITE, 4, 2);
    }
}
