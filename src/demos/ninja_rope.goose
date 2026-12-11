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
    trail_x: f64[18] = [27.0; 18],
    trail_y: f64[18] = [59.0; 18],
    trail_i: i64 = 0,
    trail_n: i64 = 0,
    trail_tick: i64 = 0,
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

    // Record a subtle motion trail every 3 physics ticks.
    w.trail_tick += 1;
    if w.trail_tick % 3 == 0 {
        w.trail_x[w.trail_i] = w.x;
        w.trail_y[w.trail_i] = w.y;
        w.trail_i = (w.trail_i + 1) % 18;
        if w.trail_n < 18 { w.trail_n += 1; }
    }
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

// ---- Worms Cartoon Island & Rope Drawing ----

fn draw_grass_island(x: f64, y: f64, wd: f64, ht: f64) {
    // Rich cartoon brown soil cliff with dark ink outline & warm stone strata.
    round_rect(x - 0.8, y, wd + 1.6, ht, 2.4, "#2c1b18");
    grad_rect(x + 0.5, y + 3.0, wd - 1.0, ht - 3.0, "#9c6340", "#693e29");
    // Cartoon rock pebbles & soil speckles inside the cliff.
    let cols = max(1.0, floor((wd - 4.0) / 8.0)) as i64;
    for r in 3 {
        for c in cols {
            let px = x + 4.0 + c * 8.0 + (r % 2) * 3.5;
            let py = y + 8.0 + r * 7.0;
            if px < x + wd - 3.0 && py < y + ht - 3.0 {
                ell(px, py, 2.2, 1.4, if (c + r) % 2 == 0 { "#7d4b31" } else { "#b0744d" });
            }
        }
    }
    // Lush Worms grassy turf overhang along the top!
    round_rect(x - 1.2, y - 0.6, wd + 2.4, 5.2, 2.2, "#194a24");
    grad_rect(x - 0.3, y + 0.2, wd + 0.6, 3.6, "#6ee655", "#2ba83c");
    // Scalloped hanging grass tufts & bright sunlit top rim.
    let tufts = max(2.0, floor(wd / 5.5)) as i64;
    for k in tufts {
        let tx = x + 2.6 + k * (wd - 5.2) / max(1.0, tufts - 1.0);
        ell(tx, y + 4.0, 2.6, 1.9, "#2ba83c");
        ell(tx, y + 1.1, 2.2, 0.9, "#a8ff78");
    }
}

fn draw_stone_column(x: f64, y: f64, wd: f64, ht: f64) {
    // Hanging Worms stone cavern pillar with faceted rock blocks & moss tufts.
    round_rect(x - 0.8, y - 1.0, wd + 1.6, ht + 1.8, 2.2, "#24273b");
    grad_rect(x + 0.4, y, wd - 0.8, ht - 0.4, "#7983a3", "#4e5673");
    // Left highlight rim & right shadow side.
    rect(x + 0.6, y, 2.2, ht - 1.5, "#9ba6c7");
    rect(x + wd - 2.6, y, 2.0, ht - 1.5, "#3b425c");
    // Cracked cartoon stone brick seams.
    let rows = max(1.0, floor(ht / 9.0)) as i64;
    for r in rows {
        let sy = y + 6.0 + r * 9.0;
        if sy < y + ht - 3.0 {
            line_w(x + 1.0, sy, x + wd - 1.0, sy, "#333952", 0.8);
            let mx = x + wd * (if r % 2 == 0 { 0.42 } else { 0.65 });
            line_w(mx, sy, mx, min(y + ht - 2.0, sy + 8.5), "#333952", 0.7);
        }
    }
    // Hanging bright green moss pads & vines along corners.
    ell(x + 2.5, y + ht - 1.2, 3.2, 1.8, "#2e9c3e");
    ell(x + wd - 2.8, y + ht - 1.5, 2.8, 1.6, "#45c44e");
    ell(x + wd * 0.5, y + ht - 0.8, 4.0, 1.7, "#36ad43");
    line_w(x + 2.0, y + ht, x + 1.6, y + ht + 4.0, "#3db848", 0.8);
}

fn draw_world_scenery(t: f64) {
    // Sunny Worms cartoon sky & ocean backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#1c94f0", "#7cd6ff");
    draw_image("bg/worms-sky.webp", 0.0, 0.0, 160.0, 100.0);

    // Stone cavern roof (TERRAIN[0]: y = -10..6).
    grad_rect(0.0, 0.0, 160.0, 6.2, "#464d69", "#697394");
    line_w(0.0, 6.2, 160.0, 6.2, "#24273b", 1.2);
    for k in 14 {
        let rx = k * 12.0 + 4.0;
        ell(rx, 5.4, 4.5, 1.6, if k % 3 == 0 { "#3db848" } else { "#576080" });
    }

    // Hanging cartoon rock columns (TERRAIN[5] and TERRAIN[6]).
    draw_stone_column(48.0, 0.0, 22.0, 36.0);
    draw_stone_column(100.0, 0.0, 16.0, 52.0);

    // Grassy cartoon island ledges (TERRAIN[4] and TERRAIN[7]).
    draw_grass_island(0.0, 62.0, 34.0, 30.0);
    draw_grass_island(124.0, 70.0, 36.0, 22.0);

    // Animated sparkling Worms ocean waves along floor (y = 90..100).
    grad_rect(0.0, 90.0, 160.0, 10.0, "#1d7de0", "#0e4d9e");
    for k in 12 {
        let wx = ((k * 16.0 + t * 8.0) % 176.0) - 8.0;
        arc_stroke(wx, 92.2, 7.0, 3.6, 5.8, "#b8eeff", 1.1);
    }
    opacity(0.6);
    line_w(0.0, 90.2, 160.0, 90.2, "#d8f6ff", 1.0);
    opacity(1.0);
}

fn draw_motion_trail() {
    if w.trail_n < 3 { return; }
    for i in 1..w.trail_n {
        let i0 = (w.trail_i - w.trail_n + i - 1 + 18) % 18;
        let i1 = (w.trail_i - w.trail_n + i + 18) % 18;
        let d = hypot(w.trail_x[i1] - w.trail_x[i0], w.trail_y[i1] - w.trail_y[i0]);
        if d > 0.2 && d < 18.0 {
            let u = i / (w.trail_n * 1.0);
            opacity(0.38 * u * u);
            line_w(w.trail_x[i0], w.trail_y[i0], w.trail_x[i1], w.trail_y[i1], "#ffffff", 0.5 + 1.8 * u);
        }
    }
    opacity(1.0);
}

fn draw_braided_segment(x0: f64, y0: f64, x1: f64, y1: f64) {
    // Crisp dark rope outline, warm braided hemp core, and bright twist highlight.
    line_w(x0, y0, x1, y1, "#332215", 2.0);
    line_w(x0, y0, x1, y1, "#e6c17a", 1.1);
    line_w(x0, y0, x1, y1, "#fff2c6", 0.65, 1.3, 1.4);
}

fn draw_anchor_claw(hx: f64, hy: f64, nx: f64, ny: f64) {
    let ang = atan2(hy - ny, hx - nx);
    save();
    translate(hx, hy);
    rotate(ang);
    // Metallic 3-prong grappling anchor claw embedded in the rock.
    line_w(-1.5, 0.0, 2.6, 0.0, "#232a38", 2.2);
    line_w(-1.5, 0.0, 2.2, 0.0, "#c8d6eb", 1.1);
    tri(0.8, 0.0, -2.0, -3.4, 2.4, -2.0, "#8fa0bd");
    tri(0.8, 0.0, -2.0, 3.4, 2.4, 2.0, "#8fa0bd");
    ell(-1.6, 0.0, 1.4, 1.4, "#232a38");
    ell(-1.6, 0.0, 0.8, 0.8, "#eef5ff");
    restore();
}

fn draw_rope(pivots: bool) {
    let last = w.n - 1;
    for i in 0..last {
        draw_braided_segment(w.pivot_x[i], w.pivot_y[i], w.pivot_x[i + 1], w.pivot_y[i + 1]);
    }
    draw_braided_segment(w.pivot_x[last], w.pivot_y[last], w.x, w.y - 0.5);

    // Metallic anchor claw at the hook point.
    let nx = if w.n > 1 { w.pivot_x[1] } else { w.x };
    let ny = if w.n > 1 { w.pivot_y[1] } else { w.y };
    draw_anchor_claw(w.pivot_x[0], w.pivot_y[0], nx, ny);

    // Crisp glowing corner wrap pivots when enabled.
    if pivots {
        for i in 1..w.n {
            let px = w.pivot_x[i];
            let py = w.pivot_y[i];
            ell(px, py, 3.4, 3.4, "rgba(12,16,32,0.72)");
            ring_w(px, py, 2.9, "#ffd94a", 1.1);
            ell(px, py, 1.3, 1.3, "#fff6b8");
        }
    }
}

fn draw_worm_hero() {
    // Draw custom Worms hero SVG, flipping with facing direction & tilting dynamically into swings!
    let flip = w.face < 0;
    let swing_tilt = if w.n > 0 { clamp(-w.vx * 0.0042, -0.5, 0.5) } else { clamp(w.vx * 0.002, -0.25, 0.25) };
    let sh = 11.0;
    let sw = sh * 1.1532;
    if w.ground {
        opacity(0.35);
        ell(w.x, w.y + 3.0, 4.2, 1.2, "#102418");
        opacity(1.0);
    }
    draw_frame("sprites/worm.webp", 0.0, 0.0, 1.0, 1.0, w.x - sw * 0.5, w.y - sh * 0.58, sw, sh, flip, swing_tilt);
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

    draw_world_scenery(sim_time());
    draw_motion_trail();

    if w.n > 0 {
        draw_rope(pivots);
    } else {
        // Aim guide line showing where the next grappling shot fires.
        let n = hypot(w.face * 0.5, -1.0);
        let ex = w.x + w.face * 0.5 / n * 16.0;
        let ey = w.y - 1.0 / n * 16.0;
        line_w(w.x, w.y, ex, ey, "rgba(14,20,38,0.6)", 1.6, 1.6, 1.6);
        line_w(w.x, w.y, ex, ey, "#fff4b8", 0.9, 1.6, 1.6);
        ring_w(ex, ey, 1.6, "#ff4d5a", 0.8);
    }
    draw_worm_hero();

    // Clean top-right pill readout for wrap mode & corner count.
    opacity(0.78);
    round_rect(116.5, 8.0, 40.5, 9.0, 1.8, "#0d1629");
    opacity(1.0);
    box(116.5, 8.0, 40.5, 9.0, if wrap { "#6ee655" } else { "#ff8866" });
    if wrap {
        label("WRAPS", 120.0, 10.4, "#b8d6ff", 3.6);
        label_number(max(0, w.n - 1) as f64, 0, 153.5, 10.4, "#ffe25c", 3.8, 2);
    } else {
        label("NO WRAP", 136.8, 10.4, "#ff9980", 3.6, 1);
    }
}
