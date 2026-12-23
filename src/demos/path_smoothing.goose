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

// ---- the picture ----
fn yard(time: f64) {
    shape3(BLOCK, 80, 50, -3, 420, 340, 5, "#4d5987", GRAIN);
    for i in COLS / 2 * (ROWS / 2) {
        let x = i % 16;
        let y = i / 16;
        shape3(BLOCK, x * 10 + 5, y * 10 + 5, -0.45, 9.8, 9.8, 0.9, if (x + y) % 2 == 0 { "#7f8cb8" } else { "#7380ac" }, GRAIN);
    }
    for i in 2 {
        let y = -3.0 + 106 * i;
        for k in 16 { shape3(BLOCK, k * 11 - 2, y, 0.8, 5.4, 2.2, 2.4, if k % 2 == 0 { "#ffcb3d" } else { "#2c2f42" }); }
    }
    // Containers, stacked where the map says the way is blocked.
    let paint = ["#e4573d", "#2f9fc4", "#f0a92f", "#4fae6a", "#8a62c9", "#d9507f"];
    for k in BLOCKS.len {
        let b = BLOCKS[k];
        let along = b[2] >= b[3];
        let rows = if along { b[3] } else { b[2] };
        for i in rows {
            for level in 1 + (k + i) % 2 {
                let c = paint[(k + i * 2 + level * 3) % 6];
                let x = if along { (b[0] + b[2] / 2.0) * CELL } else { (b[0] + i + 0.5) * CELL };
                let y = if along { (b[1] + i + 0.5) * CELL } else { (b[1] + b[3] / 2.0) * CELL };
                let long = (if along { b[2] } else { b[3] }) * CELL;
                let z = 2.4 + level * 4.8;
                push3(x, y, z, if along { 0.0 } else { PI / 2 });
                shape3(BLOCK, 0, 0, 0, long - 0.3, 4.7, 4.6, c, GRAIN);
                let ribs = floor(long / 1.6) as i64;
                for q in ribs { shape3(BLOCK, -long / 2 + 1 + q * 1.6, 0, 0, 0.5, 4.95, 4.0, c); }
                for q in 2 { shape3(BLOCK, (q * 2 - 1) * (long / 2 - 0.35), 0, 0, 0.6, 5.0, 4.9, "#e8edf7"); }
                pop3();
            }
        }
    }
    // Lamps over the yard.
    for i in 4 {
        let x = [44, 100, 128, 12][i] * 1.0;
        let y = [-6, -6, 107, 107][i] * 1.0;
        rod3(x, y, 0, x, y, 20, 0.5, "#222841");
        shape3(BALL, x, y, 20, 3, 3, 2.4, "#ffe9b0", NEON);
    }
}

fn trail(xs: const f64[:], ys: const f64[:], n: i64, z: f64, thick: f64, color: const u8[:]) {
    for i in n - 1 { rod3(xs[i], ys[i], z, xs[i + 1], ys[i + 1], z, thick, color, NEON); }
}

// A delivery robot with a parcel, facing the way it is going.
fn courier(xs: const f64[:], ys: const f64[:], n: i64, walked: f64, len: f64, color: const u8[:], time: f64) {
    let at = along(xs, ys, n, walked);
    let ahead = along(xs, ys, n, min(walked + 1.5, len));
    let back = along(xs, ys, n, max(walked - 1.5, 0.0));
    let there = walked >= len;
    let hop = if there { 3 * abs(sin(time * 8)) } else { 0.0 };
    push3(at[0], at[1], hop, atan2(ahead[1] - back[1], ahead[0] - back[0]) - PI / 2, 0, 0, 0.52);
    bot3(if there { 0.0 } else { walked * 0.55 }, color);
    shape3(BLOCK, 0, -4, 6.4, 6, 3.4, 5, "#c9935a", GRAIN);
    shape3(BLOCK, 0, -4, 6.4, 1.1, 3.6, 5.2, "#f2dcae");
    pop3();
    hoop3(at[0], at[1], 0.4, 3.4, 0.3, color, NEON);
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

    scene3(time, 0.10 + 0.04 * sin(time * 0.25), 0.94, 0.84, "#27335f", "#f29a6b", 80, 49, 0, 380);
    yard(time);

    // The grid path: one waypoint per cell, so every turn is a stair step.
    trail(w.rx[..], w.ry[..], w.rn, 0.5, 0.34, "#ff4a5c");
    for i in w.rn { shape3(DRUM, w.rx[i], w.ry[i], 0.35, 2, 2, 0.6, "#ff8f98", NEON); }
    // The smoothed path keeps only the waypoints that are still needed.
    if smooth {
        trail(w.sx[..], w.sy[..], w.sn, 0.9, 0.55, "#35f0b8");
        for i in w.sn {
            // The line of sight is checked as wide as the robot: the two thin lines are its sides.
            if i + 1 < w.sn {
                let dx = w.sx[i + 1] - w.sx[i];
                let dy = w.sy[i + 1] - w.sy[i];
                let d = max(hypot(dx, dy), 0.01);
                for k in 2 {
                    let ox = -dy / d * (k * 3 - 1.5);
                    let oy = dx / d * (k * 3 - 1.5);
                    rod3(w.sx[i] + ox, w.sy[i] + oy, 0.5, w.sx[i + 1] + ox, w.sy[i + 1] + oy, 0.5, 0.14, "#b8ffe9", NEON);
                }
            }
            rod3(w.sx[i], w.sy[i], 0, w.sx[i], w.sy[i], 9, 0.3, "#eafff8");
            shape3(BALL, w.sx[i], w.sy[i], 9.6, 2.4, 2.4, 2.4, "#35f0b8", NEON);
        }
    }
    // The next stop.
    let gx = w.rx[w.rn - 1];
    let gy = w.ry[w.rn - 1];
    hoop3(gx, gy, 0.5, 5 + 0.6 * sin(time * 4), 0.5, "#ffd23f", NEON);
    rod3(gx + 3.4, gy - 3.4, 0, gx + 3.4, gy - 3.4, 15, 0.4, "#fff3cf");
    shape3(BLOCK, gx + 6.6, gy - 3.4 + 0.3 * sin(time * 5), 12.6, 6, 0.3, 4, "#ffd23f");

    courier(w.rx[..], w.ry[..], w.rn, w.a, w.rlen, "#ff4a5c", time);
    if smooth { courier(w.sx[..], w.sy[..], w.sn, w.b, w.slen, "#35d9a8", time); }
    finish3();

    opacity(0.86);
    round_rect(3, 3, 50, if smooth { 20.0 } else { 12.0 }, 2.4, "#141a33");
    opacity(1);
    label("GRID PATH", 7, 7, "#ff8f98", 3.8);
    label_number(w.rn, 0, 49, 6.6, WHITE, 4.6, 2);
    if smooth {
        label("SMOOTHED", 7, 15, "#5ff5c8", 3.8);
        label_number(w.sn, 0, 49, 14.6, WHITE, 4.6, 2);
    }
}
