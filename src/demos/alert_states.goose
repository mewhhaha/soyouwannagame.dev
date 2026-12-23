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

fn tone(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "#ffd447"; }
    if p == ALERT { return "#ff3b52"; }
    if p == EVASION { return "#ff8c2e"; }
    if p == CAUTION { return "#4ec2ff"; }
    return "#38f0a4";
}

fn name_of(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "SUSPICIOUS"; }
    if p == ALERT { return "ALERT"; }
    if p == EVASION { return "EVASION"; }
    if p == CAUTION { return "CAUTION"; }
    return "PATROL";
}

// Patrol and suspicion belong to each guard. The other states are shared by everyone.
fn phase_of(g: i64) -> i64 {
    return if w.phase == PATROL && w.guards[g].aware > 0.12 { SUSPICIOUS } else { w.phase };
}

fn container(b: Box, colour: const u8[:]) {
    let x = b.x + b.w / 2;
    let y = b.y + b.h / 2;
    shape3(BLOCK, x, y, 5, b.w, b.h, 10, colour, GRAIN);
    shape3(BLOCK, x, y, 10.2, b.w - 0.9, b.h - 0.9, 0.9, "#dbe8f5", GRAIN);
    // Ribs along the long sides, and steel posts at the corners.
    let across = b.w > b.h;
    let ribs = (max(b.w, b.h) / 3.2) as i64;
    for i in 1..ribs {
        let u = (i as f64) / ribs;
        if across {
            shape3(BLOCK, b.x + b.w * u, y, 4.6, 0.9, b.h + 0.7, 8.4, colour);
        } else {
            shape3(BLOCK, x, b.y + b.h * u, 4.6, b.w + 0.7, 0.9, 8.4, colour);
        }
    }
    for i in 4 {
        shape3(BLOCK, b.x + b.w * (i % 2), b.y + b.h * (i / 2), 5, 1.3, 1.3, 10.4, "#5d6b7f", METAL);
    }
}

// A snowed-in helipad behind a fence, with containers for cover.
fn helipad(time: f64) {
    shape3(BLOCK, 80, 52, -5, 420, 330, 5, "#b9cadd", GRAIN);
    for i in 40 {
        let x = (i % 8) * 20 + 10.0;
        let y = (i / 8) * 20 + 10.0;
        shape3(BLOCK, x, y, -1.5, 19.6, 19.6, 3, if scenic_seed(i) < 0.5 { "#7f90a6" } else { "#8898ad" }, GRAIN);
    }
    // The landing mark.
    hoop3(80, 52, 0.05, 25, 0.75, "#f4d35e");
    for s in 2 { shape3(BLOCK, 72 + s * 16.0, 45, 0.05, 2.6, 13, 0.5, "#f4d35e"); }
    for i in 60 {
        // Drifts pile up round the edges and thin out toward the middle.
        let a = i * 2.4;
        let r = 0.98 + 0.16 * scenic_seed(i);
        let size = 9 + 14 * scenic_seed(i + 50);
        shape3(DRUM, 80 + 80 * cos(a) * r, 52 + 52 * sin(a) * r, 0, size * 1.6, size, 0.5 + scenic_seed(i + 9), "#f4faff", GRAIN, a);
    }
    for i in 11 {
        let x = i * 17 - 5.0;
        rod3(x, -3, 0, x, -3, 10, 0.55, "#5b6a7e", METAL);
    }
    for k in 3 { rod3(-6, -3, 3 + k * 3, 166, -3, 3 + k * 3, 0.25, "#8c9db3", METAL); }
    for s in 2 {
        let x = s * 176 - 8.0;
        shape3(BLOCK, x, 8, 8, 7, 7, 16, "#5c6d84", GRAIN);
        shape3(BLOCK, x, 8, 17, 9, 9, 2, "#e7f1fb", GRAIN);
        shape3(BALL, x, 12, 14, 2, 2, 2, "#ff5a4a", NEON);
    }
    let colours = ["#a4483c", "#2f6f8f", "#a4483c", "#38705c", "#c48a34"];
    for i in 5 {
        container(WALLS[i], colours[i]);
        wall3(WALLS[i].x, WALLS[i].y, WALLS[i].w, WALLS[i].h, 11);
    }
}

fn sneaker() {
    push3(w.px, w.py, 0, w.pface, 0, 0, 0.86);
    scout3(w.pstride * 0.55, "#2c4a68", "#3b6286", false);
    // Headband tails flick with each step.
    for s in 2 {
        let wag = sin(sim_time() * 7 + s * 2);
        rod3(-3.8, s * 1.6 - 0.8, 11.4, -8.4, s * 3 - 1.5 + wag, 10.2 + 0.6 * wag, 0.42, "#7de3ff");
    }
    pop3();
}

fn guard_figure(gd: Guard, p: i64) {
    push3(gd.x, gd.y, 0, gd.face, 0, 0, 0.9);
    scout3(gd.stride * 0.55, "#e4ebf3", "#cbd6e2", true);
    carbine3();
    shape3(BLOCK, -1.4, 0, 15, 2.4, 4.6, 1, tone(p), NEON);
    pop3();
    // The noticing bar floats over the head and fills from the left.
    if gd.aware > 0.02 && w.phase != ALERT {
        shape3(BLOCK, gd.x, gd.y, 17.5, 12, 1, 1.8, "#0c1524");
        let full = 11.2 * gd.aware;
        shape3(BLOCK, gd.x - 5.6 + full / 2, gd.y + 0.6, 17.5, full, 1, 1.2, tone(p), NEON);
    }
    if w.phase == ALERT {
        // The famous exclamation mark, popping as the shout goes out.
        let pop = 1 + 0.5 * clamp((w.shout - 0.8) / 0.4, 0.0, 1.0);
        push3(gd.x, gd.y, 18, 0, 0.8, 0, pop);
        shape3(ROUND, 0, 0, 6.6, 3, 1.4, 7, "#ff4a50", NEON);
        shape3(ROUND, 0, 0, 0.6, 3, 1.4, 2.6, "#ff4a50", NEON);
        pop3();
    }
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

    // Night. Each guard's view is a torch in the colour of its state, and the containers stop it.
    scene3(time, 0, 1.04, 0.93, "#0b1626", "#16263c", 80, 43, 0, 420);
    night3(0.40);
    helipad(time);
    let reach = if w.phase == CAUTION { 62.0 } else { 48.0 };
    for g in 2 {
        let gd = w.guards[g];
        torch3(gd.x, gd.y, 10, gd.face, HALF_VIEW, reach, tone(phase_of(g)), 0.9);
        guard_figure(gd, phase_of(g));
    }
    sneaker();
    torch3(w.px, w.py, 14, 0, PI, 9, "#9fe8ff", 0.5);

    // The last place anyone saw the player, shared by both guards.
    if w.phase == ALERT || w.phase == EVASION {
        let c = tone(w.phase);
        let r = 5 + 1.2 * sin(time * 7);
        hoop3(w.lkp_x, w.lkp_y, 0.6, r, 0.4, c, NEON);
        for k in 4 {
            let a = k * PI / 2 + time;
            rod3(w.lkp_x + cos(a) * r, w.lkp_y + sin(a) * r, 0.6, w.lkp_x + cos(a) * (r + 3), w.lkp_y + sin(a) * (r + 3), 0.6, 0.4, c, NEON);
        }
    }
    if w.shout > 0 {
        let u = (1.2 - w.shout) / 1.2;
        hoop3(w.shout_x, w.shout_y, 1, 4 + u * 70, 0.9 * (1 - u), "#ff6a5e", NEON);
    }
    if w.shot_t > 0 {
        let gd = w.guards[w.shot_from];
        let mx = gd.x + cos(gd.face) * 11;
        let my = gd.y + sin(gd.face) * 11;
        rod3(mx, my, 6.4, w.shot_x, w.shot_y, 6, 0.35, "#fff0b0", NEON);
        shape3(GEM, mx, my, 6.4, 5, 5, 5, "#ffd76a", NEON, time * 9);
    }
    finish3();

    for g in 2 {
        let gd = w.guards[g];
        if phase_of(g) == SUSPICIOUS || w.phase == EVASION {
            let c = tone(phase_of(g));
            let x = screen3(0, gd.x, gd.y, 24);
            let y = screen3(1, gd.x, gd.y, 24);
            label("?", x + 0.4, y - 5.6, "#0a1220", 11, 1);
            label("?", x, y - 6, c, 11, 1);
        }
    }
    opacity(0.7);
    for s in 34 {
        let near = 0.35 + 0.5 * scenic_seed(s);
        let x = (scenic_seed(s + 40) * 170 + time * 16 * near + 2 * sin(time + s)) % 170.0 - 5;
        let y = (scenic_seed(s + 80) * 110 + time * 22 * near) % 110.0 - 5;
        ell(x, y, near * 0.7, near * 0.7, "#eaf6ff");
    }
    opacity(1);

    // The state machine itself: one plate per state, with the timer under it.
    var shown = w.phase;
    if w.phase == PATROL && most_aware() > 0.12 { shown = SUSPICIOUS; }
    let c = tone(shown);
    grad_rect(0, 0, W, 18, "rgba(5,10,20,0.95)", "rgba(5,10,20,0.70)", false);
    for k in 5 {
        let x = 3 + k * 31.0;
        let skip = instant && (k == SUSPICIOUS || k == EVASION || k == CAUTION);
        opacity(if skip { 0.22 } else { 1.0 });
        round_rect(x, 2, 30, 8.4, 1.6, if k == shown { tone(k) } else { "#17253a" });
        label(name_of(k), x + 15, if k == SUSPICIOUS { 4.4 } else { 4.1 }, if k == shown { "#07101c" } else { "#8ea6c2" }, if k == SUSPICIOUS { 3.5 } else { 4.0 }, 1);
        opacity(1);
    }
    let timed = w.phase != PATROL;
    let track = if timed { 138.0 } else { 154.0 };
    round_rect(3, 12.4, track, 3, 1.5, "#17253a");
    var fill = 0.0;
    if shown == SUSPICIOUS { fill = most_aware(); } else if timed { fill = w.timer / w.total; }
    let full = track * clamp(fill, 0.0, 1.0);
    if full > 3 { round_rect(3, 12.4, full, 3, 1.5, c); }
    if timed { label_number(max(0.0, w.timer), 1, 157, 11.6, c, 4.6, 2); }
}
