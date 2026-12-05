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
}

struct World {
    px: f64 = 14, py: f64 = 88,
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
    let nx, ny = push_out(w.px + ctrl.x / len * 38 * STEP, w.py + ctrl.y / len * 38 * STEP);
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
    if p == ALERT { return "#ff5d6c"; }
    if p == EVASION { return "#ff9a3d"; }
    if p == CAUTION { return "#6fa8ff"; }
    return "#3ed598";
}

fn name_of(p: i64) -> const u8[:] {
    if p == SUSPICIOUS { return "suspicious"; }
    if p == ALERT { return "alert"; }
    if p == EVASION { return "evasion"; }
    if p == CAUTION { return "caution"; }
    return "patrol";
}

fn person(x: f64, y: f64, fill: const u8[:]) {
    ell(x, y + 0.6, BODY, BODY, fill);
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

    // The room.
    rect(0, 0, W, H, "#141728");
    for i in 32 {
        for j in 20 {
            if (i + j) % 2 == 0 { rect(i * CELL, j * CELL, CELL, CELL, "#171b2f"); }
        }
    }
    for b in WALLS {
        rect(b.x, b.y, b.w, b.h, "#2b3252");
        rect(b.x, b.y, b.w, 1.5, "#49527e");
    }
    box(0.5, 0.5, 159, 99, "#49527e");

    // Each guard's view, cut by the walls, in the colour of the state.
    let reach = if w.phase == CAUTION { 62.0 } else { 48.0 };
    for g in 2 {
        let gd = w.guards[g];
        save();
        clip_sector(gd.x, gd.y, gd.face, HALF_VIEW * 2, reach);
        for b in WALLS { shade_wall(gd.x, gd.y, reach, b); }
        opacity(0.16);
        rect(0, 0, W, H, tone(w.phase));
        opacity(1);
        restore();
    }

    if w.shout > 0 {
        ring(w.shout_x, w.shout_y, (1.2 - w.shout) * 60, "#ff5d6c");
    }

    // Where the guards think you are, while they are chasing or searching.
    if w.phase == ALERT || w.phase == EVASION {
        cross(w.lkp_x, w.lkp_y, tone(w.phase), 2.5);
    }
    if w.shot_t > 0 {
        let g = w.guards[w.shot_from];
        line(g.x, g.y, w.shot_x, w.shot_y, "#ffe07a");
    }

    person(w.px, w.py, "#79d6c0");
    ell(w.px, w.py - 1.4, 1.0, 1.0, "#d8fff4");
    for g in 2 {
        let gd = w.guards[g];
        person(gd.x, gd.y, "#d8556a");
        line(gd.x, gd.y, gd.x + cos(gd.face) * 6.5, gd.y + sin(gd.face) * 6.5, "#ffd0d8");
        // A thin bar over the head fills as the guard notices you.
        rect(gd.x - 6, gd.y - 8, 12, 1.8, "#10131f");
        rect(gd.x - 6, gd.y - 8, 12 * gd.aware, 1.8, if gd.aware > 0.99 { "#ff5d6c" } else { "#ffd447" });
        if w.phase == ALERT { label("!", gd.x, gd.y - 17, "#ff5d6c", 8, 1); }
        else if w.phase == EVASION { label("?", gd.x, gd.y - 17, "#ff9a3d", 7, 1); }
        else if w.phase == PATROL && gd.aware > 0.12 { label("?", gd.x, gd.y - 17, "#ffd447", 7, 1); }
    }

    // The meter: the five states in a row, the current one lit, and its timer underneath.
    rect(0, 0, W, 17, "rgba(8,10,22,0.86)");
    var shown = w.phase;
    if w.phase == PATROL && most_aware() > 0.12 { shown = SUSPICIOUS; }
    for k in 5 {
        let x = 4 + k * 31;
        let skip = instant && (k == SUSPICIOUS || k == EVASION || k == CAUTION);
        opacity(if skip { 0.2 } else { 1.0 });
        rect(x, 2, 29, 8, if k == shown { tone(k) } else { "#1d2240" });
        label(name_of(k), x + 14.5, 3.6, if k == shown { "#0b0d1a" } else { "#8d93b8" }, 4, 1);
        opacity(1);
    }
    rect(4, 12.5, 152, 2.5, "#1d2240");
    var fill = 0.0;
    if shown == SUSPICIOUS { fill = most_aware(); } else if w.phase != PATROL { fill = w.timer / w.total; }
    rect(4, 12.5, 152 * clamp(fill, 0.0, 1.0), 2.5, tone(shown));
}
