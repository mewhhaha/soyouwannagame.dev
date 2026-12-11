namespace alert_states_lesson;
import stage;
import kit;
import std;
import math;

// Guards are not "unaware" or "chasing". They are in one of a few states, each with its own
// behaviour and its own timer, and sight only moves them from one state to the next:
//   patrol -> suspicious -> alert -> evasion -> caution -> patrol
// The timers are the meter at the top.

let LOOP = 44.0;
let CELL = 5.0;
let COLS = 32;
let ROWS = 20;
let BODY = 2.8;
let HALF_VIEW = 0.95;     // half of the field of view, in radians

let PATROL = 0;
let SUSPICIOUS = 1;
let ALERT = 2;
let EVASION = 3;
let CAUTION = 4;

// How long each timed state lasts, in seconds.
let ALERT_TIME = 6.0;
let EVASION_TIME = 8.0;
let CAUTION_TIME = 6.0;

struct Box { x: f64, y: f64, w: f64, h: f64 }
let WALLS = [Box { 30, 32, 40, 6 }, Box { 100, 22, 6, 56 }, Box { 52, 62, 6, 22 }, Box { 112, 68, 30, 6 }, Box { 72, 52, 14, 14 }];

struct Guard {
    x: f64 = 0, y: f64 = 0, face: f64 = 0, leg: i64 = 0,
    ax: f64 = 0, ay: f64 = 0, bx: f64 = 0, by: f64 = 0,    // the two ends of its patrol
    aware: f64 = 0,                                         // how much it has noticed, 0 to 1
    spot_x: f64 = 0, spot_y: f64 = 0, spot: bool = false,   // the place it noticed something
    seen: bool = false, goal: i64 = -1, wait: f64 = 0, sweep: i64 = 0,
    stride: f64 = 0,
}

struct World {
    px: f64 = 14, py: f64 = 88, pface: f64 = -1.57, pstride: f64 = 0,
    guards: Guard[2] = [Guard {}; 2],
    phase: i64 = 0, timer: f64 = 0, total: f64 = 1,
    lkp_x: f64 = 0, lkp_y: f64 = 0,
    shout: f64 = 0, shout_x: f64 = 0, shout_y: f64 = 0,
    fire: f64 = 0, shot_t: f64 = 0, shot_x: f64 = 0, shot_y: f64 = 0, shot_from: i64 = 0,
    stage: i64 = 0, hold: i64 = 0,
}
var w = World {};
var open: bool[640] = [true;640];
var nav: i64[1280] = [9999;1280];
var queue: i64[640] = [0;640];
var ready = false;

// ---- the level ----

fn hits(b: Box, ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    var t0 = 0.0;
    var t1 = 1.0;
    for k in 2 {
        var o = ax;
        var d = bx - ax;
        var lo = b.x;
        var hi = b.x + b.w;
        if k == 1 {
            o = ay;
            d = by - ay;
            lo = b.y;
            hi = b.y + b.h;
        }
        if abs(d) < 0.00001 {
            if o < lo || o > hi { return false; }
        } else {
            let u = (lo - o) / d;
            let v = (hi - o) / d;
            t0 = max(t0, min(u, v));
            t1 = min(t1, max(u, v));
        }
    }
    return t0 < t1;
}

fn clear(ax: f64, ay: f64, bx: f64, by: f64, margin: f64) -> bool {
    for b in WALLS {
        if hits(Box { b.x - margin, b.y - margin, b.w + 2 * margin, b.h + 2 * margin }, ax, ay, bx, by) { return false; }
    }
    return true;
}

fn cell_of(x: f64, y: f64) -> i64 {
    let cx = clamp(floor(x / CELL), 0.0, COLS - 1.0) as i64;
    let cy = clamp(floor(y / CELL), 0.0, ROWS - 1.0) as i64;
    return cy * COLS + cx;
}

fn setup() {
    for i in 640 {
        let x = (i % COLS) * CELL + CELL / 2;
        let y = (i / COLS) * CELL + CELL / 2;
        var free = true;
        for b in WALLS {
            if x > b.x - 3.5 && x < b.x + b.w + 3.5 && y > b.y - 3.5 && y < b.y + b.h + 3.5 { free = false; }
        }
        open[i] = free;
    }
    ready = true;
}

fn fill_nav(g: i64, goal: i64) {
    let base = g * 640;
    for i in 640 { nav[base + i] = 9999; }
    nav[base + goal] = 0;
    queue[0] = goal;
    var head = 0;
    var tail = 1;
    while head < tail {
        let c = queue[head];
        head += 1;
        for n in 4 {
            var nx = c % COLS;
            var ny = c / COLS;
            if n == 0 { nx += 1; } else if n == 1 { nx -= 1; } else if n == 2 { ny += 1; } else { ny -= 1; }
            if nx >= 0 && nx < COLS && ny >= 0 && ny < ROWS {
                let k = ny * COLS + nx;
                if open[k] && nav[base + k] == 9999 {
                    nav[base + k] = nav[base + c] + 1;
                    queue[tail] = k;
                    tail += 1;
                }
            }
        }
    }
    w.guards[g].goal = goal;
}

// Move guard g one step toward a point: straight when clear, downhill on the flood fill if not.
fn go_to(g: i64, tx: f64, ty: f64, speed: f64) -> bool {
    let gd = w.guards[g];
    if hypot(tx - gd.x, ty - gd.y) < 2.0 { return true; }
    var mx = tx;
    var my = ty;
    if !clear(gd.x, gd.y, tx, ty, BODY + 0.5) {
        let goal = cell_of(tx, ty);
        if gd.goal != goal { fill_nav(g, goal); }
        let here = cell_of(gd.x, gd.y);
        var best = here;
        for n in 8 {
            var dx = 0;
            var dy = 0;
            if n == 0 { dx = 1; } else if n == 1 { dx = -1; } else if n == 2 { dy = 1; } else if n == 3 { dy = -1; }
            else if n == 4 { dx = 1; dy = 1; } else if n == 5 { dx = -1; dy = 1; } else if n == 6 { dx = 1; dy = -1; } else { dx = -1; dy = -1; }
            let nx = here % COLS + dx;
            let ny = here / COLS + dy;
            if nx >= 0 && nx < COLS && ny >= 0 && ny < ROWS {
                let k = ny * COLS + nx;
                if open[k] && nav[g * 640 + k] < nav[g * 640 + best] { best = k; }
            }
        }
        mx = (best % COLS) * CELL + CELL / 2;
        my = (best / COLS) * CELL + CELL / 2;
    }
    let a = atan2(my - gd.y, mx - gd.x);
    let nx, ny = push_out(gd.x + cos(a) * speed * STEP, gd.y + sin(a) * speed * STEP);
    w.guards[g].stride += hypot(nx - gd.x, ny - gd.y);
    w.guards[g].x = nx;
    w.guards[g].y = ny;
    w.guards[g].face = turn_to(gd.face, a, 8.0 * STEP);
    return false;
}

fn push_out(x: f64, y: f64) -> f64, f64 {
    var rx = clamp(x, 4.0, 156.0);
    var ry = clamp(y, 4.0, 96.0);
    for b in WALLS {
        let cx = clamp(rx, b.x, b.x + b.w);
        let cy = clamp(ry, b.y, b.y + b.h);
        let d = hypot(rx - cx, ry - cy);
        if d < BODY {
            if d > 0.0001 {
                rx = cx + (rx - cx) / d * BODY;
                ry = cy + (ry - cy) / d * BODY;
            } else {
                ry = b.y - BODY;
            }
        }
    }
    return rx, ry;
}

fn turn_to(from: f64, to: f64, rate: f64) -> f64 {
    var d = to - from;
    while d > PI { d -= 2 * PI; }
    while d < -PI { d += 2 * PI; }
    return from + clamp(d, -rate, rate);
}

// ---- the player's autopilot ----
// It reacts to the guards, so the story is the same whatever the timings: sneak into view and
// back out (suspicious), then blunder into view (alert), run and hide while the timers run down.

fn go_player(tx: f64, ty: f64) -> Input {
    let dx = tx - w.px;
    let dy = ty - w.py;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 2.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn most_aware() -> f64 { return max(w.guards[0].aware, w.guards[1].aware); }

// Follow a list of points, one after the other, then stay at the last one.
fn walk_path(xs: const f64[:], ys: const f64[:]) -> Input {
    let last = xs.len - 1;
    if w.hold < last && hypot(xs[w.hold] - w.px, ys[w.hold] - w.py) < 3 { w.hold += 1; }
    let i = min(w.hold, last);
    return go_player(xs[i], ys[i]);
}

fn go_stage(n: i64) {
    w.stage = n;
    w.hold = 0;
}

let WALK_IN_X = [14.0, 50.0, 76.0];
let WALK_IN_Y = [46.0, 46.0, 42.0];
let HIDE_X = [50.0];
let HIDE_Y = [46.0];
let BLUNDER_X = [50.0, 76.0, 86.0];
let BLUNDER_Y = [46.0, 42.0, 28.0];
let FLEE_X = [92.0, 92.0, 14.0];
let FLEE_Y = [46.0, 90.0, 90.0];

fn replay() -> Input {
    // Stage 0: walk up to the edge of the first guard's view. Stage 1: back out of sight and wait.
    // Stage 2: walk right into it. Stage 3: run for the far corner and stay there.
    if w.phase == ALERT && w.stage != 3 { go_stage(3); }
    if w.stage == 0 {
        if most_aware() > 0.25 { go_stage(1); }
        return walk_path(WALK_IN_X[..], WALK_IN_Y[..]);
    }
    if w.stage == 1 {
        if w.phase == PATROL && most_aware() < 0.04 { go_stage(2); }
        return walk_path(HIDE_X[..], HIDE_Y[..]);
    }
    if w.stage == 2 { return walk_path(BLUNDER_X[..], BLUNDER_Y[..]); }
    return walk_path(FLEE_X[..], FLEE_Y[..]);
}

// ---- the guards ----

fn can_see(g: i64, reach: f64) -> bool {
    let gd = w.guards[g];
    let dx = w.px - gd.x;
    let dy = w.py - gd.y;
    let d = hypot(dx, dy);
    if d > reach { return false; }
    var off = atan2(dy, dx) - gd.face;
    while off > PI { off -= 2 * PI; }
    while off < -PI { off += 2 * PI; }
    if abs(off) > HALF_VIEW { return false; }
    return clear(gd.x, gd.y, w.px, w.py, 0.0);
}

fn set_phase(p: i64, time: f64) {
    w.phase = p;
    w.timer = time;
    w.total = time;
}

fn shoot_from(g: i64) {
    if w.fire <= 0 {
        w.fire = 0.55;
        w.shot_t = 0.1;
        w.shot_x = w.px;
        w.shot_y = w.py;
        w.shot_from = g;
    }
}

fn guard_step(g: i64, instant: bool) {
    let reach = if w.phase == CAUTION { 62.0 } else { 48.0 };
    let sees = can_see(g, reach);
    w.guards[g].seen = sees;
    let d = hypot(w.px - w.guards[g].x, w.py - w.guards[g].y);
    var a = w.guards[g].aware;
    if sees {
        // Noticing takes time. Closer is quicker, and a wary guard is twice as quick.
        let rate = (1.0 - 0.5 * d / reach) * (if w.phase == CAUTION { 2.0 } else { 1.0 });
        a += (if instant { 9.0 } else { rate }) * STEP;
        w.guards[g].spot_x = w.px;
        w.guards[g].spot_y = w.py;
        w.guards[g].spot = true;
        w.lkp_x = w.px;
        w.lkp_y = w.py;
    } else {
        a -= 0.35 * STEP;
    }
    a = clamp(a, 0.0, 1.0);
    if instant { a = if sees { 1.0 } else { 0.0 }; }
    w.guards[g].aware = a;
    let gd = w.guards[g];

    if w.phase == ALERT && w.shout > 0.4 {
        // The shout takes a moment: guards stand still while they call it out.
        w.guards[g].face = turn_to(gd.face, atan2(w.lkp_y - gd.y, w.lkp_x - gd.x), 8.0 * STEP);
    } else if w.phase == ALERT {
        // Everyone goes for the last known position. Close enough and with a clear shot: stop and fire.
        let d2 = hypot(w.lkp_x - gd.x, w.lkp_y - gd.y);
        if sees && d2 < 26 {
            w.guards[g].face = turn_to(gd.face, atan2(w.py - gd.y, w.px - gd.x), 8.0 * STEP);
            shoot_from(g);
        } else {
            go_to(g, w.lkp_x, w.lkp_y, 24);
        }
    } else if w.phase == EVASION {
        // Look all round the spot, then check the nearby corners.
        let arrived = go_to(g, w.lkp_x + (if g == 0 { -14.0 } else { 14.0 }) * (1 + gd.sweep % 2), w.lkp_y - 8.0 + 16.0 * (gd.sweep % 2), 20);
        if arrived {
            w.guards[g].wait = gd.wait + STEP;
            w.guards[g].face = gd.face + 2.0 * STEP;
            if gd.wait > 1.4 {
                w.guards[g].wait = 0;
                w.guards[g].sweep = gd.sweep + 1;
            }
        }
    } else if !instant && gd.spot && gd.aware > 0.12 {
        // Suspicious: stop patrolling and go and look at the place it noticed something.
        go_to(g, gd.spot_x, gd.spot_y, 17);
    } else {
        // Patrol, between two posts. Cautious guards are faster about it.
        w.guards[g].spot = false;
        let tx = if gd.leg == 0 { gd.bx } else { gd.ax };
        let ty = if gd.leg == 0 { gd.by } else { gd.ay };
        if go_to(g, tx, ty, 14) { w.guards[g].leg = 1 - gd.leg; }
    }
}

fn step(ctrl: Pad, instant: bool) {
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    let ox = w.px;
    let oy = w.py;
    let nx, ny = push_out(w.px + ctrl.x / len * 38 * STEP, w.py + ctrl.y / len * 38 * STEP);
    let moved = hypot(nx - ox, ny - oy);
    if moved > 0.005 {
        w.pface = turn_to(w.pface, atan2(ny - oy, nx - ox), 14.0 * STEP);
        w.pstride += moved;
    }
    w.px = nx;
    w.py = ny;
    w.fire -= STEP;
    w.shot_t -= STEP;
    if w.shout > 0 { w.shout -= STEP; }

    for g in 2 { guard_step(g, instant); }

    let any = w.guards[0].seen || w.guards[1].seen;
    if instant {
        // No in-between: one glimpse is a chase, and losing you is forgetting you.
        if any {
            if w.phase != ALERT { w.shout = 1.2; w.shout_x = w.px; w.shout_y = w.py; }
            set_phase(ALERT, 1.5);
        } else if w.phase == ALERT {
            w.timer -= STEP;
            if w.timer <= 0 { set_phase(PATROL, 0); }
        }
        return;
    }

    if w.phase == PATROL || w.phase == CAUTION {
        // A guard that has noticed enough calls the others.
        for g in 2 {
            if w.guards[g].aware >= 1.0 {
                set_phase(ALERT, ALERT_TIME);
                w.shout = 1.2;
                w.shout_x = w.guards[g].x;
                w.shout_y = w.guards[g].y;
            }
        }
    }
    if w.phase == ALERT {
        if any {
            w.timer = ALERT_TIME;
        } else {
            w.timer -= STEP;
            if w.timer <= 0 { set_phase(EVASION, EVASION_TIME); }
        }
    } else if w.phase == EVASION {
        if any && most_aware() > 0.5 {
            set_phase(ALERT, ALERT_TIME);
        } else {
            w.timer -= STEP;
            if w.timer <= 0 { set_phase(CAUTION, CAUTION_TIME); }
        }
    } else if w.phase == CAUTION {
        w.timer -= STEP;
        if w.timer <= 0 { set_phase(PATROL, 0); }
    }
}

// ---- drawing ----

fn shade_edge(gx: f64, gy: f64, reach: f64, ax: f64, ay: f64, bx: f64, by: f64, distance: f64) {
    let k = 1 + reach / distance;
    clip_out_quad(ax, ay, bx, by,
        gx + (bx - gx) * k, gy + (by - gy) * k,
        gx + (ax - gx) * k, gy + (ay - gy) * k);
}

fn shade_wall(gx: f64, gy: f64, reach: f64, b: Box) {
    let right = b.x + b.w;
    let bottom = b.y + b.h;
    if gx < b.x { shade_edge(gx, gy, reach, b.x, b.y, b.x, bottom, b.x - gx); }
    if gx > right { shade_edge(gx, gy, reach, right, b.y, right, bottom, gx - right); }
    if gy < b.y { shade_edge(gx, gy, reach, b.x, b.y, right, b.y, b.y - gy); }
    if gy > bottom { shade_edge(gx, gy, reach, b.x, bottom, right, bottom, gy - bottom); }
}

fn tone(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "#ffd447"; }
    if p == ALERT { return "#ff3b52"; }
    if p == EVASION { return "#ff8c2e"; }
    if p == CAUTION { return "#4ec2ff"; }
    return "#38f0a4";
}

fn cone_inner(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "rgba(255,212,71,0.46)"; }
    if p == ALERT { return "rgba(255,52,72,0.50)"; }
    if p == EVASION { return "rgba(255,140,46,0.46)"; }
    if p == CAUTION { return "rgba(78,194,255,0.42)"; }
    return "rgba(56,240,164,0.38)";
}

fn cone_outer(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "rgba(255,212,71,0.06)"; }
    if p == ALERT { return "rgba(255,52,72,0.08)"; }
    if p == EVASION { return "rgba(255,140,46,0.06)"; }
    if p == CAUTION { return "rgba(78,194,255,0.05)"; }
    return "rgba(56,240,164,0.05)";
}

fn name_of(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "SUSPICIOUS"; }
    if p == ALERT { return "ALERT"; }
    if p == EVASION { return "EVASION"; }
    if p == CAUTION { return "CAUTION"; }
    return "PATROL";
}

// Beveled Shadow Moses tactical steel barriers and armored military crates.
fn draw_barrier(b: Box) {
    // Directional arctic drop shadow.
    round_rect(b.x + 1.4, b.y + 1.8, b.w, b.h, 1.0, "rgba(4,9,20,0.50)");
    // Base steel casing.
    round_rect(b.x, b.y, b.w, b.h, 0.9, "#263447");
    grad_rect(b.x + 0.5, b.y + 0.5, b.w - 1.0, b.h - 1.0, "#4e627c", "#2d3b4e", false);
    // Crisp top snow-frosted bevel highlight and bottom dark flange.
    rect(b.x + 0.8, b.y + 0.4, b.w - 1.6, 1.1, "#b8d2ea");
    rect(b.x + 0.5, b.y + b.h - 1.1, b.w - 1.0, 0.9, "#16202e");

    if b.w >= 12.0 && b.h >= 12.0 {
        // Armored Shadow Moses supply crate with recessed steel X-brace & tactical striping.
        round_rect(b.x + 1.8, b.y + 2.0, b.w - 3.6, b.h - 3.8, 0.6, "#34465c");
        line_w(b.x + 2.3, b.y + 2.5, b.x + b.w - 2.3, b.y + b.h - 2.3, "#233042", 0.9);
        line_w(b.x + b.w - 2.3, b.y + 2.5, b.x + 2.3, b.y + b.h - 2.3, "#233042", 0.9);
        // Subtle hazard amber bar along bottom edge.
        rect(b.x + 2.2, b.y + b.h - 2.4, b.w - 4.4, 1.1, "#d9a23b");
        for k in 3 {
            rect(b.x + 3.0 + k * 3.4, b.y + b.h - 2.4, 1.3, 1.1, "#1a2230");
        }
    } else if b.w > b.h {
        // Horizontal fortified blast barrier with riveted segments.
        let segs = max(2.0, floor(b.w / 10.0)) as i64;
        for s in 1..segs {
            let sx = b.x + b.w * s / (segs as f64);
            line_w(sx, b.y + 1.2, sx, b.y + b.h - 1.0, "#1c2636", 0.7);
            line_w(sx + 0.6, b.y + 1.2, sx + 0.6, b.y + b.h - 1.0, "#768ea8", 0.4);
        }
        // Corner anchor bolts.
        ell(b.x + 1.8, b.y + b.h * 0.5, 0.55, 0.55, "#94aec7");
        ell(b.x + b.w - 1.8, b.y + b.h * 0.5, 0.55, 0.55, "#94aec7");
    } else {
        // Vertical fortified blast barrier.
        let segs = max(2.0, floor(b.h / 11.0)) as i64;
        for s in 1..segs {
            let sy = b.y + b.h * s / (segs as f64);
            line_w(b.x + 1.0, sy, b.x + b.w - 1.0, sy, "#1c2636", 0.7);
            line_w(b.x + 1.0, sy + 0.6, b.x + b.w - 1.0, sy + 0.6, "#768ea8", 0.4);
        }
        ell(b.x + b.w * 0.5, b.y + 2.0, 0.55, 0.55, "#94aec7");
        ell(b.x + b.w * 0.5, b.y + b.h - 2.0, 0.55, 0.55, "#94aec7");
    }
    box(b.x, b.y, b.w, b.h, "rgba(186,216,242,0.28)");
}

// Top-down Solid Snake sneaking silhouette with tactical rig and fluttering bandana tails.
fn draw_snake(x: f64, y: f64, face: f64, stride: f64, time: f64) {
    let sway = sin(stride * 0.55) * 0.35;
    // Soft Soliton tactical locator halo + contact shadow.
    radial_glow(x, y, 6.2, "rgba(62,238,186,0.24)", "rgba(62,238,186,0.0)");
    ring_w(x, y, 4.1, "rgba(92,245,200,0.45)", 0.55);
    ell(x + 0.7, y + 1.1, 3.4, 2.8, "rgba(4,9,18,0.52)");

    save();
    translate(x, y);
    rotate(face);
    // Flowing dark-navy bandana tails trailing behind his head.
    let wag = sin(time * 7.5 + stride * 0.4) * 0.85;
    line_w(-1.8, -0.5, -5.2, -1.6 + wag, "#20405a", 0.85);
    line_w(-1.8, 0.5, -4.8, 1.4 + wag * 0.8, "#2d5a7a", 0.75);
    // Broad sneaking-suit shoulders and arms.
    ell(-0.3, 0, 2.5, 3.5, "#1b2738");
    ell(0.0, 0, 1.9, 2.8, "#384d66");
    // Chest harness straps.
    line_w(-1.2, -1.8, 1.0, -1.3, "#111824", 0.65);
    line_w(-1.2, 1.8, 1.0, 1.3, "#111824", 0.65);
    // Forward sneaking hands / suppressed SOCOM pistol.
    ell(2.3, 1.5 + sway, 0.9, 0.8, "#c89b7b");
    line_w(2.2, 1.5 + sway, 4.7, 1.2 + sway, "#141a24", 0.8);
    // Head + hair + headband highlight.
    ell(0.4, 0, 1.85, 1.85, "#2b211a");
    arc_stroke(0.4, 0, 1.75, -1.3, 1.3, "#4f7fa3", 0.65);
    ell(1.4, 0, 0.75, 1.05, "#e0b694");
    restore();
}

// Top-down Shadow Moses Genome Soldier silhouette in arctic camo parka & FAMAS rifle.
fn draw_guard(gd: Guard, phase: i64) {
    let sway = sin(gd.stride * 0.5) * 0.3;
    ell(gd.x + 0.8, gd.y + 1.2, 3.6, 3.0, "rgba(4,9,18,0.55)");
    save();
    translate(gd.x, gd.y);
    rotate(gd.face);
    // Arctic winter parka shoulders (cool pale slate-white with dark webbing).
    ell(-0.4, 0, 2.7, 3.8, "#293444");
    ell(-0.2, 0, 2.2, 3.3, "#bfc9d6");
    // Dark tactical vest & shoulder harness.
    ell(-0.3, 0, 1.6, 2.4, "#4b5a6e");
    line_w(-1.2, -2.0, 0.8, -1.8, "#232c38", 0.7);
    line_w(-1.2, 2.0, 0.8, 1.8, "#232c38", 0.7);
    // FAMAS rifle held forward along facing direction.
    line_w(1.0, 1.5 + sway, 6.2, 1.1 + sway, "#141a24", 1.1);
    line_w(2.2, 1.4 + sway, 4.4, 1.25 + sway, "#687a90", 0.45);
    if phase == ALERT || phase == CAUTION {
        // Subtle red weapon sight glint when actively hunting.
        ell(6.3, 1.1 + sway, 0.55, 0.55, "#ff4d5f");
    }
    // Hooded arctic helmet & balaclava visor slit.
    ell(0.4, 0, 2.0, 2.0, "#dce4ef");
    ell(0.2, 0, 1.55, 1.55, "#9aa8ba");
    ell(1.45, 0, 0.85, 1.15, "#1b2230");
    // Crisp phase-colored collar/headset dot.
    ell(-0.8, -1.2, 0.55, 0.55, tone(phase));
    restore();
}

// Iconic giant crisp MGS flashing crimson "!" alert popup or golden/orange "?" popup.
fn draw_alert_icon(x: f64, y: f64, is_alert: bool, col: const u8[:], time: f64, shout: f64) {
    let pop = if shout > 0.7 { 1.0 + 0.28 * sin((1.2 - shout) * 16.0) } else { 1.0 };
    let flash = is_alert && ((time * 12.0) as i64) % 2 == 0;
    let cx = x;
    let cy = if is_alert { max(24.5, y - 11.0) } else { max(23.5, y - 10.5) };

    save();
    translate(cx, cy);
    scale(pop, pop);
    if is_alert {
        // Glowing crimson radial halo behind the iconic MGS "!".
        additive(true);
        radial_glow(0, 0, 8.5, if flash { "rgba(255,220,90,0.55)" } else { "rgba(255,48,66,0.55)" }, "rgba(255,40,60,0.0)");
        additive(false);
        // Thick dark outline backing for ultra-crisp legibility over snow.
        round_rect(-2.5, -6.4, 5.0, 8.2, 1.2, "#12060a");
        ell(0, 4.1, 2.3, 2.3, "#12060a");
        // Giant bold MGS "!" bar & dot.
        let main_col = if flash { "#ffeb6b" } else { "#ff2e44" };
        let hi_col = if flash { "#ffffff" } else { "#ff9470" };
        round_rect(-1.7, -5.6, 3.4, 6.6, 0.8, main_col);
        rect(-0.9, -4.9, 1.0, 5.1, hi_col);
        ell(0, 4.1, 1.5, 1.5, main_col);
        ell(-0.35, 3.7, 0.55, 0.55, hi_col);
    } else {
        // Crisp iconic MGS "?" inside a dark halo badge.
        radial_glow(0, 0, 6.8, "rgba(255,204,70,0.34)", "rgba(255,204,70,0.0)");
        round_rect(-4.1, -5.5, 8.2, 9.8, 2.2, "rgba(10,14,24,0.88)");
        ring_w(0, -0.6, 4.4, col, 0.6);
        label("?", 0, -4.7, col, 8.2, 1);
    }
    restore();
}

export "alert-states" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    let instant = toggle("instant");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.guards[0] = Guard { x: 20, y: 22, face: 0, ax: 20, ay: 22, bx: 92, by: 22 };
        w.guards[1] = Guard { x: 134, y: 34, face: 1.57, ax: 134, ay: 34, bx: 134, by: 84 };
        setup();
    }
    for i in steps { step(tick(replay()), instant); }

    // Shadow Moses snowy military heliport 3D Blender diorama.
    draw_image("blender/shadow-moses.webp", 0, 0, W, H);
    // Subtle tactical cool-arctic contrast wash so Soliton cones & barriers pop sharply.
    grad_rect(0, 0, W, H, "rgba(8,18,32,0.28)", "rgba(5,12,24,0.38)", false);

    // Subtle Soliton Radar tactical grid lines across the heliport deck.
    opacity(0.09);
    for gx in 1..16 {
        line_w(gx * 10.0, 17, gx * 10.0, H, "#7ef7d4", 0.35);
    }
    for gy in 2..10 {
        line_w(0, gy * 10.0, W, gy * 10.0, "#7ef7d4", 0.35);
    }
    opacity(1);

    // Each guard's Soliton vision cone, cleanly occluded by barriers.
    let reach = if w.phase == CAUTION { 62.0 } else { 48.0 };
    for g in 2 {
        let gd = w.guards[g];
        let c_phase = if w.phase == PATROL && gd.aware > 0.12 { SUSPICIOUS } else { w.phase };
        save();
        clip_sector(gd.x, gd.y, gd.face, HALF_VIEW * 2, reach);
        for b in WALLS { shade_wall(gd.x, gd.y, reach, b); }
        radial_glow(gd.x, gd.y, reach, cone_inner(c_phase), cone_outer(c_phase));
        // Crisp Soliton range rings & side borders inside the occluded sector.
        opacity(0.45);
        arc_stroke(gd.x, gd.y, reach - 0.5, gd.face - HALF_VIEW, gd.face + HALF_VIEW, tone(c_phase), 0.75);
        opacity(0.24);
        arc_stroke(gd.x, gd.y, reach * 0.55, gd.face - HALF_VIEW, gd.face + HALF_VIEW, tone(c_phase), 0.45);
        opacity(0.55);
        line_w(gd.x, gd.y, gd.x + cos(gd.face - HALF_VIEW) * reach, gd.y + sin(gd.face - HALF_VIEW) * reach, tone(c_phase), 0.65);
        line_w(gd.x, gd.y, gd.x + cos(gd.face + HALF_VIEW) * reach, gd.y + sin(gd.face + HALF_VIEW) * reach, tone(c_phase), 0.65);
        opacity(1);
        restore();
    }

    // Crisp beveled Shadow Moses steel barriers & crates.
    for b in WALLS { draw_barrier(b); }

    // Radio alert shout shockwave rings.
    if w.shout > 0 {
        let u = (1.2 - w.shout) / 1.2;
        opacity(1.0 - u);
        ring_w(w.shout_x, w.shout_y, 3.0 + u * 62.0, "#ff3b52", 1.2);
        ring_w(w.shout_x, w.shout_y, 1.5 + u * 44.0, "#ffd447", 0.65);
        opacity(1);
    }

    // Last Known Position tactical marker during ALERT or EVASION.
    if w.phase == ALERT || w.phase == EVASION {
        let lcol = tone(w.phase);
        let pulse = 3.8 + 1.2 * sin(time * 7.0);
        ring_w(w.lkp_x, w.lkp_y, pulse, lcol, 0.7, 1.8, 1.4);
        line_w(w.lkp_x - 3.2, w.lkp_y, w.lkp_x + 3.2, w.lkp_y, lcol, 0.7);
        line_w(w.lkp_x, w.lkp_y - 3.2, w.lkp_x, w.lkp_y + 3.2, lcol, 0.7);
        round_rect(w.lkp_x - 6.0, w.lkp_y + 4.4, 12.0, 4.6, 1.2, "rgba(8,12,22,0.82)");
        label("LKP", w.lkp_x, w.lkp_y + 5.1, lcol, 3.2, 1);
    }

    // Gunfire muzzle flash & hot tracer streak.
    if w.shot_t > 0 {
        let g = w.guards[w.shot_from];
        let mx = g.x + cos(g.face) * 5.8;
        let my = g.y + sin(g.face) * 5.8;
        additive(true);
        radial_glow(mx, my, 5.5, "rgba(255,230,130,0.9)", "rgba(255,150,40,0.0)");
        line_w(mx, my, w.shot_x, w.shot_y, "rgba(255,196,64,0.85)", 1.6);
        line_w(mx, my, w.shot_x, w.shot_y, "#ffffff", 0.6);
        radial_glow(w.shot_x, w.shot_y, 3.5, "rgba(255,210,120,0.8)", "rgba(255,100,40,0.0)");
        additive(false);
    }

    // Sneaking Solid Snake & patrolling Genome Soldiers.
    draw_snake(w.px, w.py, w.pface, w.pstride, time);
    for g in 2 {
        let gd = w.guards[g];
        let g_phase = if w.phase == PATROL && gd.aware > 0.12 { SUSPICIOUS } else { w.phase };
        draw_guard(gd, g_phase);

        // Sleek awareness meter above each guard when noticing or alert.
        if gd.aware > 0.02 || w.phase == ALERT {
            let by = max(18.5, gd.y - 7.8);
            round_rect(gd.x - 6.6, by - 0.5, 13.2, 2.8, 1.0, "rgba(6,10,18,0.88)");
            rect(gd.x - 6.0, by, 12.0, 1.8, "#1b2638");
            let fill_col = if gd.aware > 0.99 || w.phase == ALERT { "#ff3b52" } else { "#ffd447" };
            rect(gd.x - 6.0, by, 12.0 * gd.aware, 1.8, fill_col);
        }

        // Iconic MGS "!" / "?" popups.
        if w.phase == ALERT {
            draw_alert_icon(gd.x, gd.y, true, "#ff3b52", time, w.shout);
        } else if w.phase == EVASION {
            draw_alert_icon(gd.x, gd.y, false, "#ff8c2e", time, 0);
        } else if w.phase == PATROL && gd.aware > 0.12 {
            draw_alert_icon(gd.x, gd.y, false, "#ffd447", time, 0);
        }
    }

    // Light drifting Shadow Moses snow flurries.
    opacity(0.45);
    for s in 18 {
        let sx = ((s * 37.3 + time * (11.0 + (s % 4) * 3.5)) % 164.0) - 2.0;
        let sy = 18.0 + ((s * 23.7 + time * (8.0 + (s % 3) * 2.5)) % 84.0);
        ell(sx, sy, 0.55 + (s % 2) * 0.25, 0.55 + (s % 2) * 0.25, "#eaf6ff");
    }
    opacity(1);

    // Sleek MGS Soliton Phase Header.
    var shown = w.phase;
    if w.phase == PATROL && most_aware() > 0.12 { shown = SUSPICIOUS; }
    let active_col = tone(shown);

    grad_rect(0, 0, W, 17.5, "rgba(5,11,18,0.94)", "rgba(8,16,26,0.86)", false);
    rect(0, 17.2, W, 0.65, active_col);

    for k in 5 {
        let x = 3.5 + k * 31.0;
        let skip = instant && (k == SUSPICIOUS || k == EVASION || k == CAUTION);
        let is_cur = k == shown;
        opacity(if skip { 0.22 } else { 1.0 });
        round_rect(x, 2.0, 29.0, 8.2, 1.5, if is_cur { tone(k) } else { "#132030" });
        if !is_cur {
            box(x + 0.2, 2.2, 28.6, 7.8, "rgba(110,160,196,0.22)");
        }
        let sz = if k == SUSPICIOUS { 3.3 } else { 3.7 };
        let ty = if k == SUSPICIOUS { 4.3 } else { 4.0 };
        label(name_of(k), x + 14.5, ty, if is_cur { "#060c14" } else { "#8aa6be" }, sz, 1);
        opacity(1);
    }

    // Countdown timer track + numeric Soliton countdown.
    let timed = w.phase != PATROL;
    let bar_w = if timed { 134.0 } else { 153.0 };
    round_rect(3.5, 12.2, bar_w, 3.0, 1.0, "#122030");
    var fill = 0.0;
    if shown == SUSPICIOUS { fill = most_aware(); } else if timed { fill = w.timer / w.total; }
    let fw = bar_w * clamp(fill, 0.0, 1.0);
    if fw > 0.5 {
        round_rect(3.5, 12.2, fw, 3.0, 1.0, active_col);
    }
    if timed {
        round_rect(140.0, 11.4, 16.5, 4.6, 1.0, "rgba(12,22,34,0.92)");
        label_number(max(0.0, w.timer), 1, 154.8, 12.0, active_col, 3.6, 2);
    }
}
