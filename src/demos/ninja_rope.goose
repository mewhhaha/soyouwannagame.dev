namespace ninja_rope_lesson;
import stage;
import kit;
import std;
import math;

// A rope that bends around corners. The rope is a list of pivots: a hook, then one more for
// every corner it is wrapped around. Only the last piece, from the last pivot to the player,
// is free to swing. When that piece would cut through the terrain, the corner it cuts becomes a
// new pivot. When the player swings back and the corner is no longer in the way, it is dropped.

let GRAVITY = 300.0;
let RADIUS = 3.0;
let LOOP = 10.0;
let MAXP = 8;

let TERRAIN = [
    Solid { -10, -10, 180, 16 },   // ceiling
    Solid { -10, 90, 180, 20 },    // floor
    Solid { -10, -10, 10, 120 },   // left wall
    Solid { 160, -10, 10, 120 },   // right wall
    Solid { 0, 62, 34, 30 },       // ledge the player starts on
    Solid { 48, 0, 22, 36 },       // hanging rock
    Solid { 100, 0, 16, 52 },      // second hanging rock
    Solid { 124, 70, 36, 20 },     // landing block
];

struct World {
    x: f64 = 27, y: f64 = 59, vx: f64 = 0, vy: f64 = 0,
    face: f64 = 1,
    ground: bool = false,
    n: i64 = 0,                    // pivots in the rope; 0 means no rope
    pivot_x: f64[8] = [0.0; 8],
    pivot_y: f64[8] = [0.0; 8],
    bend: f64[8] = [0.0; 8],       // which way the rope turned at each pivot
    len: f64 = 0,                  // the rope's whole length
    held: f64 = 0,                 // seconds on this rope
    shots: i64 = 0,                // ropes fired so far (the autopilot counts them)
}
var w = World {};

// ---- geometry ----

// Where along the line from (ax, ay) to (bx, by) it first enters the box, from 0 to 1,
// or -1 when it misses. Clip the line against each of the four sides in turn.
fn enter_box(ax: f64, ay: f64, bx: f64, by: f64, x0: f64, y0: f64, x1: f64, y1: f64) -> f64 {
    let dx = bx - ax;
    let dy = by - ay;
    let p = [-dx, dx, -dy, dy];
    let q = [ax - x0, x1 - ax, ay - y0, y1 - ay];
    var t0 = 0.0;
    var t1 = 1.0;
    for k in 4 {
        if p[k] == 0 {
            if q[k] < 0 { return -1.0; }
        } else {
            let t = q[k] / p[k];
            if p[k] < 0 {
                if t > t1 { return -1.0; }
                if t > t0 { t0 = t; }
            } else {
                if t < t0 { return -1.0; }
                if t < t1 { t1 = t; }
            }
        }
    }
    return t0;
}

// Does the line cut through this rock? The rock is shrunk a little so grazing it is fine.
fn cuts(ax: f64, ay: f64, bx: f64, by: f64, s: Solid, shrink: f64) -> bool {
    return enter_box(ax, ay, bx, by, s.x + shrink, s.y + shrink, s.x + s.w - shrink, s.y + s.h - shrink) >= 0;
}

fn blocked(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    for s in TERRAIN {
        if cuts(ax, ay, bx, by, s, 0.4) { return true; }
    }
    return false;
}

fn cross2(ax: f64, ay: f64, bx: f64, by: f64) -> f64 { return ax * by - ay * bx; }

// ---- the rope ----

fn fixed_length() -> f64 {
    var total = 0.0;
    for i in 1..w.n {
        total = total + hypot(w.pivot_x[i] - w.pivot_x[i - 1], w.pivot_y[i] - w.pivot_y[i - 1]);
    }
    return total;
}

// Shoot up and ahead. The first thing the shot touches becomes the hook.
fn fire() {
    let dx = w.face * 0.5;
    let dy = -1.0;
    let n = hypot(dx, dy);
    let ex = w.x + dx / n * 90;
    let ey = w.y + dy / n * 90;
    var best = 2.0;
    for s in TERRAIN {
        let t = enter_box(w.x, w.y, ex, ey, s.x, s.y, s.x + s.w, s.y + s.h);
        if t >= 0 && t < best { best = t; }
    }
    if best <= 1 {
        w.pivot_x[0] = w.x + (ex - w.x) * best;
        w.pivot_y[0] = w.y + (ey - w.y) * best;
        w.n = 1;
        w.len = hypot(w.pivot_x[0] - w.x, w.pivot_y[0] - w.y);
        w.held = 0;
    }
    w.shots += 1;
}

// When the free piece cuts through a rock, wrap the rope round the corner that makes the
// shortest way past, and remember which side the rope bent to.
fn wrap_corners() {
    for pass in 4 {
        let m = w.n - 1;
        let ax = w.pivot_x[m];
        let ay = w.pivot_y[m];
        var found = false;
        var best_x = 0.0;
        var best_y = 0.0;
        var best_len = 9999.0;
        for s in TERRAIN {
            if cuts(ax, ay, w.x, w.y, s, 0.5) {
                for c in 4 {
                    // Corners are pushed out of the rock a little so the rope clears it.
                    let sx = if c % 2 == 0 { -1.0 } else { 1.0 };
                    let sy = if c < 2 { -1.0 } else { 1.0 };
                    let cx = s.x + (if sx > 0 { s.w } else { 0.0 }) + sx * 0.8;
                    let cy = s.y + (if sy > 0 { s.h } else { 0.0 }) + sy * 0.8;
                    let reach = hypot(cx - ax, cy - ay) + hypot(w.x - cx, w.y - cy);
                    if hypot(cx - ax, cy - ay) > 1.2 && reach < best_len
                        && !blocked(ax, ay, cx, cy) && !blocked(cx, cy, w.x, w.y) {
                        found = true;
                        best_len = reach;
                        best_x = cx;
                        best_y = cy;
                    }
                }
            }
        }
        if !found || w.n >= MAXP { return; }
        w.pivot_x[w.n] = best_x;
        w.pivot_y[w.n] = best_y;
        w.bend[w.n] = cross2(best_x - ax, best_y - ay, w.x - best_x, w.y - best_y);
        w.n += 1;
    }
}

// The last corner stays only while the rope still bends the way it did. Once the player swings
// back across the line, and nothing is in the way, the rope straightens and the pivot goes.
fn unwrap_corners() {
    while w.n > 1 {
        let m = w.n - 1;
        let ax = w.pivot_x[m - 1];
        let ay = w.pivot_y[m - 1];
        let turn = cross2(w.pivot_x[m] - ax, w.pivot_y[m] - ay, w.x - w.pivot_x[m], w.y - w.pivot_y[m]);
        if turn * w.bend[m] <= 0 && !blocked(ax, ay, w.x, w.y) {
            w.n -= 1;
        } else {
            return;
        }
    }
}

// ---- the player ----

fn push_out_of_rocks() {
    w.ground = false;
    for s in TERRAIN {
        let nx = clamp(w.x, s.x, s.x + s.w);
        let ny = clamp(w.y, s.y, s.y + s.h);
        let dx = w.x - nx;
        let dy = w.y - ny;
        let d = hypot(dx, dy);
        if d < RADIUS {
            var ux = 0.0;
            var uy = -1.0;
            if d > 0.0001 {
                ux = dx / d;
                uy = dy / d;
            } else {
                // The centre is inside the rock: leave through the nearest top.
                ux = 0.0;
                uy = -1.0;
            }
            w.x = nx + ux * RADIUS;
            w.y = ny + uy * RADIUS;
            let into = w.vx * ux + w.vy * uy;
            if into < 0 {
                w.vx -= into * ux * 1.3;
                w.vy -= into * uy * 1.3;
            }
            if uy < -0.5 { w.ground = true; }
        }
    }
}

fn step(ctrl: Pad, pump: f64, wrap: bool) {
    if ctrl.x != 0 { w.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    if ctrl.action_pressed {
        if w.n > 0 { w.n = 0; } else { fire(); }
    }
    if w.n > 0 && ctrl.jump_pressed {
        // Let go with a hop.
        w.n = 0;
        w.vy -= 30;
    } else if w.n == 0 && ctrl.jump_pressed && w.ground {
        w.vy = -135;
    }

    w.vy += GRAVITY * STEP;
    if w.n > 0 {
        // Swinging: lean on the rope to pump it, and reel it in or out.
        w.vx += ctrl.x * 190 * pump * STEP;
        w.len = clamp(w.len + ctrl.y * 34 * STEP, fixed_length() + 6.0, 95.0);
        w.held += STEP;
    } else if w.ground {
        w.vx = approach(w.vx, ctrl.x * 55, 500 * STEP);
    } else {
        w.vx = approach(w.vx, w.vx + ctrl.x * 20, 60 * STEP);
    }
    let sp = hypot(w.vx, w.vy);
    if sp > 230 {
        w.vx = w.vx / sp * 230;
        w.vy = w.vy / sp * 230;
    }
    w.x += w.vx * STEP;
    w.y += w.vy * STEP;

    if w.n > 0 {
        // The free piece cannot be longer than what is left of the rope.
        let free = w.len - (if wrap { fixed_length() } else { 0.0 });
        let m = if wrap { w.n - 1 } else { 0 };
        let dx = w.x - w.pivot_x[m];
        let dy = w.y - w.pivot_y[m];
        let d = hypot(dx, dy);
        if d > free {
            let ux = dx / d;
            let uy = dy / d;
            w.x = w.pivot_x[m] + ux * free;
            w.y = w.pivot_y[m] + uy * free;
            // Cancel the speed that points away from the pivot.
            let out = w.vx * ux + w.vy * uy;
            if out > 0 {
                w.vx -= out * ux;
                w.vy -= out * uy;
            }
        }
    }
    push_out_of_rocks();
    if w.n > 0 && wrap {
        unwrap_corners();
        wrap_corners();
    }
    if w.n > 0 && !wrap { w.n = 1; }
}

// Nobody playing: fire from the ledge and swing under the first rock, let go on the way up,
// fire again into the gap between the rocks and swing round the corners of both.
fn replay() -> Input {
    let t = sim_time();
    if w.n == 0 {
        if w.shots == 0 { return Input { action: t > 0.4 }; }
        if w.shots == 1 { return Input { x: 1, action: w.x > 64 && !w.ground }; }
        return Input { x: 1 };
    }
    // Push the way the player is already moving, so each swing is a little bigger.
    let pump = if w.vx > 1 { 1.0 } else if w.vx < -1 { -1.0 } else { w.face };
    var go = false;
    if w.shots == 1 { go = w.held > 3.3 && w.vx > 20 && w.vy < 0; }
    return Input { x: pump, jump: go };
}

// ---- drawing ----

fn draw_cave() {
    rect(0, 0, 160, 100, "#10142e");
    rect(0, 30, 160, 70, "#141a38");
    rect(0, 60, 160, 40, "#192042");
    for s in TERRAIN {
        rect(s.x, s.y, s.w, s.h, "#5a6290");
        rect(s.x + 1, s.y + 1, s.w - 2, s.h - 2, "#464d78");
    }
    // A lighter edge on top of each floor, a darker one underneath each roof.
    for s in TERRAIN {
        if s.y > 40 { rect(s.x, s.y, s.w, 1.2, "#8d93b8"); }
        if s.y + s.h < 60 && s.y + s.h < 90 { rect(s.x, s.y + s.h - 1.2, s.w, 1.2, "#2e3358"); }
    }
}

fn draw_rope(pivots: bool) {
    let last = w.n - 1;
    for i in 0..last {
        line(w.pivot_x[i], w.pivot_y[i], w.pivot_x[i + 1], w.pivot_y[i + 1], "#e8d9a8");
    }
    line(w.pivot_x[last], w.pivot_y[last], w.x, w.y - 0.5, "#e8d9a8");
    // The hook, and a ring on every corner the rope has turned.
    ell(w.pivot_x[0], w.pivot_y[0], 1.6, 1.6, "#ffffff");
    if pivots {
        for i in 1..w.n {
            ring(w.pivot_x[i], w.pivot_y[i], 2.6, GOLD);
            ell(w.pivot_x[i], w.pivot_y[i], 1.2, 1.2, GOLD);
        }
    }
}

// The player: a round ninja with a headband whose eyes look where it is going.
fn draw_player() {
    let f = w.face;
    ell(w.x, w.y + 0.4, RADIUS + 0.4, RADIUS + 0.4, "#1a1d3c");
    ell(w.x, w.y, RADIUS, RADIUS, "#f0dbb4");
    rect(w.x - RADIUS + 0.4, w.y - 1.6, RADIUS * 2 - 0.8, 1.6, RED);
    ell(w.x + f * 1.1, w.y + 0.9, 0.7, 0.8, INK);
    ell(w.x - f * 0.9, w.y + 0.9, 0.7, 0.8, INK);
    // The tails of the headband flutter behind.
    line(w.x - f * RADIUS, w.y - 0.8, w.x - f * (RADIUS + 3.2), w.y - 0.8 + clamp(w.vy * 0.01, -1.5, 1.5), RED);
}

export "ninja-rope" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wrap = toggle("wrap");
    let pivots = toggle("pivots");
    let pump = number_control("pump", 1);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), pump, wrap);
    }
    draw_cave();
    if w.n > 0 {
        draw_rope(pivots);
    } else {
        // No rope: a dotted line shows where a shot would go.
        let n = hypot(w.face * 0.5, -1.0);
        line(w.x, w.y, w.x + w.face * 0.5 / n * 12, w.y - 1.0 / n * 12, "#9aa3d6", 1.0, 1.5);
    }
    draw_player();
}
