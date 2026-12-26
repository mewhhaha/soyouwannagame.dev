namespace alert_states_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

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

let BASE = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;      // seconds, how far the guards see, half of their view, a shot is being fired
        vec4 u_you;       // x, z, heading, stride
        vec4 u_guard[2];  // the same for the guards
        vec4 u_ink[2];    // the colour of what each guard is doing
        vec4 u_box[5];    // the containers: x, z of the middle, and half the size
        vec4 u_shot;      // from x, z to x, z
    };
    const vec3 EYE = vec3(0.0, 13.0, -6.0);
    const vec3 MOON = vec3(-0.55, 0.66, 0.42);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    float drift(vec2 p) {     // how deep the snow lies
        vec2 e = abs(p) - vec2(7.2, 4.1);
        float d = 0.30 * smoothstep(-1.2, 1.0, max(e.x, e.y) + 0.9 * (vnoise(p * 0.9) - 0.5));
        for (int i = 0; i < 5; i++) {
            vec2 b = abs(p - u_box[i].xy) - u_box[i].zw;
            float away = length(max(b, 0.0));
            d = max(d, 0.20 * exp(-away * 3.4) * (0.5 + vnoise(p * 2.0)));
        }
        return d + 0.05 * smoothstep(0.50, 0.68, fbm(p * 0.8 + 3.0));
    }
    // 1 ground, 2 container, 3 snow on top, 4 frame, 5 post, 6 lamp, 7 crate. 20 you, 30 and 40 the guards.
    vec2 scene(vec3 p) {
        vec2 hit = vec2((p.y - drift(p.xz) - 0.012 * vnoise(p.xz * 9.0)) * 0.7, 1.0);
        for (int i = 0; i < 5; i++) {
            vec3 q = p - vec3(u_box[i].x, 0.0, u_box[i].y), h = vec3(u_box[i].z, 0.52, u_box[i].w);
            float d = box(q - vec3(0.0, 0.55, 0.0), h + vec3(0.05, 0.16, 0.05), 0.0);
            if (d > 0.3) { near(hit, d, 2.0); continue; }
            q.y -= 0.52;
            if (i == 4) {
                // A generator with a pipe.
                near(hit, box(q, h, 0.05), 7.0);
                near(hit, can(q - vec3(0.35, 0.55, 0.25), 0.13, 0.28, 0.02), 5.0);
                near(hit, can(q - vec3(-0.22, 0.50, -0.10), 0.36, 0.10, 0.03), 5.0);
                continue;
            }
            float along = h.x > h.z ? q.x : q.z, rib = 0.022 * smoothstep(-0.3, 0.3, sin(along * 30.0));
            near(hit, box(q, h - 0.03 + vec3(h.x > h.z ? 0.0 : rib, 0.0, h.x > h.z ? rib : 0.0), 0.01), 2.0);
            vec3 f = abs(q) - h + 0.03;
            near(hit, max(min(min(max(abs(f.x), abs(f.y)), max(abs(f.y), abs(f.z))), max(abs(f.x), abs(f.z))) - 0.035, box(q, h + 0.01, 0.0)), 4.0);
            near(hit, box(q - vec3(0.0, 0.53, 0.0), vec3(h.x - 0.03, 0.05 + 0.06 * vnoise(p.xz * 3.0), h.z - 0.03), 0.06) * 0.8, 3.0);
        }
        // A fence at the back and lamp posts.
        near(hit, max(limb(vec3(mod(p.x + 0.9, 1.8) - 0.9, p.y, p.z - 4.9), vec3(0.0), vec3(0.0, 1.0, 0.0), 0.05, 0.04), -1.0), 5.0);
        for (int i = 0; i < 3; i++) near(hit, length(vec2(p.y - 0.32 - 0.30 * float(i), p.z - 4.9)) - 0.014, 5.0);
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(i == 0 ? -7.5 : 7.5, 0.0, i == 0 ? -1.6 : -4.4);
            near(hit, limb(q, vec3(0.0), vec3(0.0, 2.0, 0.0), 0.06, 0.04), 5.0);
            near(hit, length(q - vec3(0.0, 2.05, 0.0)) - 0.12, 6.0);
        }
        vec3 q = p - vec3(u_you.x, 0.03, u_you.y);
        q.xz = turn(u_you.z) * q.xz;
        float d = length(q - vec3(0.0, 0.8, 0.0)) - 1.05;
        if (d > 0.3) near(hit, d, 20.0);
        else {
            // The sneaker keeps low.
            q /= 0.80;
            q.x -= 0.16 * smoothstep(0.6, 1.8, q.y);
            armed = false;
            person(hit, q, u_you.w, 0.85, false, 20.0);
            near(hit, max(hoop((q - vec3(0.045, 1.68, 0.0)) * vec3(1.0, 1.0, 1.1), 0.118, 0.022), -1.0), 27.0);
            vec3 r = q - vec3(-0.10, 1.68, 0.0);
            r.z += 0.03 * sin(r.x * 16.0 + u_time.x * 9.0);
            near(hit, limb(r, vec3(0.0), vec3(-0.36, -0.08, 0.05), 0.025, 0.014), 27.0);
            near(hit, box(q - vec3(-0.19, 1.18, 0.0), vec3(0.07, 0.15, 0.13), 0.04), 22.0);
        }
        for (int i = 0; i < 2; i++) {
            q = p - vec3(u_guard[i].x, 0.03, u_guard[i].y);
            q.xz = turn(u_guard[i].z) * q.xz;
            d = length(q - vec3(0.0, 0.9, 0.0)) - 1.15;
            float kind = i == 0 ? 30.0 : 40.0;
            if (d > 0.3) { near(hit, d, kind); continue; }
            q /= 0.86;
            armed = true;
            person(hit, q, u_guard[i].w, 0.6, false, kind);
            // Helmet, goggles that glow in the colour of the state, and a pack.
            near(hit, egg(q - vec3(0.03, 1.69, 0.0), vec3(0.155, 0.135, 0.145)), kind + 4.0);
            near(hit, box(q - vec3(0.155, 1.655, 0.0), vec3(0.03, 0.032, 0.085), 0.02), kind + 7.0);
            near(hit, box(q - vec3(-0.21, 1.20, 0.0), vec3(0.07, 0.18, 0.15), 0.04), kind + 2.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    // Is the straight line on the floor from a to b free of containers? The guards ask the same thing.
    float in_view(vec2 a, vec2 b) {
        vec2 way = b - a, inv = 1.0 / (way + vec2(1e-5));
        for (int i = 0; i < 5; i++) {
            vec2 u = (u_box[i].xy - u_box[i].zw - a) * inv, v = (u_box[i].xy + u_box[i].zw - a) * inv;
            vec2 lo = min(u, v), hi = max(u, v);
            if (max(max(lo.x, lo.y), 0.0) < min(min(hi.x, hi.y), 1.0)) return 0.0;
        }
        return 1.0;
    }
    // How much of guard i's torch reaches a place.
    float torch(int i, vec2 p) {
        vec2 way = p - u_guard[i].xy, ahead = vec2(cos(u_guard[i].z), sin(u_guard[i].z));
        float r = length(way), turned = acos(clamp(dot(way, ahead) / max(r, 0.001), -1.0, 1.0));
        float k = smoothstep(u_time.z, u_time.z - 0.05, turned) * smoothstep(u_time.y, u_time.y - 0.15, r);
        return k > 0.0 ? k * in_view(u_guard[i].xy, p) * (1.0 - 0.55 * r / u_time.y) : 0.0;
    }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.006), paint = vec3(0.3), glow = vec3(0.0), moon = normalize(MOON);
        float kind = hit.y, rough = 0.6, t = u_time.x;
        if (kind < 1.5) {
            float snow = smoothstep(0.012, 0.060, drift(p.xz) + 0.016 * vnoise(p.xz * 12.0));
            vec2 g = p.xz / 1.6, f = abs(fract(g + 0.25) - 0.5);
            paint = mix(vec3(0.10, 0.12, 0.15), vec3(0.19, 0.21, 0.24), fbm(p.xz * 1.6)) * (1.0 - 0.6 * smoothstep(0.485, 0.495, max(f.x, f.y)));
            // The landing mark.
            vec2 c = p.xz + vec2(0.0, 0.2);
            float r = length(c), worn = smoothstep(0.35, 0.5, fbm(p.xz * 2.6));
            if (abs(r - 2.75) < 0.09 || (abs(abs(c.x) - 0.75) < 0.12 && abs(c.y) < 1.0) || (abs(c.y) < 0.11 && abs(c.x) < 0.75)) paint = mix(paint, vec3(0.72, 0.52, 0.10), worn);
            rough = mix(0.22, 0.7, snow);
            paint = mix(paint, vec3(0.27, 0.33, 0.44) * (0.9 + 0.1 * vnoise(p.xz * 20.0)), snow);
        }
        else if (kind < 2.5) {
            int i = 0;
            for (int j = 1; j < 5; j++) { vec2 a = abs(p.xz - u_box[j].xy) - u_box[j].zw, b = abs(p.xz - u_box[i].xy) - u_box[i].zw; if (max(a.x, a.y) < max(b.x, b.y)) i = j; }
            paint = i == 0 ? vec3(0.42, 0.10, 0.07) : i == 1 ? vec3(0.05, 0.22, 0.33) : i == 2 ? vec3(0.42, 0.10, 0.07) : vec3(0.09, 0.26, 0.17);
            paint *= 0.7 + 0.5 * fbm(p.xz * 3.0 + p.y * 4.0);
        }
        else if (kind < 3.5) paint = vec3(0.27, 0.33, 0.44);
        else if (kind < 5.5) { paint = vec3(0.12, 0.14, 0.18); rough = 0.35; }
        else if (kind < 6.5) glow = vec3(3.4, 2.2, 1.0);
        else if (kind < 7.5) { paint = vec3(0.34, 0.24, 0.07); if (p.y > 0.95) paint = mix(paint, vec3(0.27, 0.33, 0.44), smoothstep(0.45, 0.6, vnoise(p.xz * 3.0))); if (n.z < -0.5 && fract(p.y * 9.0) > 0.5 && abs(p.y - 0.55) < 0.25) paint *= 0.3; }
        else if (kind < 29.5) {
            float part = kind - 20.0;
            paint = part < 0.5 ? vec3(0.07, 0.17, 0.26) : part < 1.5 ? vec3(0.66, 0.44, 0.32) : part < 2.5 ? vec3(0.05, 0.05, 0.06) : part < 3.5 ? vec3(0.06, 0.12, 0.19) : part < 5.5 ? vec3(0.13, 0.08, 0.05) : vec3(0.15, 0.62, 0.85);
            if (part > 6.5) glow = vec3(0.05, 0.35, 0.55);
        } else {
            int i = kind < 39.5 ? 0 : 1;
            float part = kind - 30.0 - 10.0 * float(i);
            paint = part < 0.5 ? vec3(0.62, 0.66, 0.72) : part < 1.5 ? vec3(0.55, 0.38, 0.30) : part < 2.5 ? vec3(0.16, 0.16, 0.17) : part < 3.5 ? vec3(0.48, 0.52, 0.58) : part < 4.5 ? vec3(0.70, 0.74, 0.80) : vec3(0.06, 0.06, 0.07);
            if (part > 6.5) glow = u_ink[i].rgb * 2.6;
        }
        float ao = corners(p, n, 0.09), open = (dot(n, moon) > 0.0 ? shadow(p + n * 0.015, moon, 5.0, 9.0) : 0.0);
        vec3 lit = vec3(0.34, 0.46, 0.82) * max(dot(n, moon), 0.0) * open * 0.9 + mix(vec3(0.05, 0.06, 0.11), vec3(0.08, 0.12, 0.24), n.y * 0.5 + 0.5) * ao;
        // The torches: exactly the area where a guard can see you.
        for (int i = 0; i < 2; i++) {
            vec3 to = vec3(u_guard[i].x, 1.2, u_guard[i].y) - p;
            lit += u_ink[i].rgb * torch(i, p.xz - (kind > 1.5 && kind < 7.5 ? -0.06 * n.xz : vec2(0.0))) * (0.45 + 0.75 * max(dot(n, normalize(to)), 0.0)) * 1.5 * (0.5 + 0.5 * ao);
        }
        for (int i = 0; i < 2; i++) { vec3 to = vec3(i == 0 ? -7.4 : 7.4, 1.95, i == 0 ? -1.6 : -4.4) - p; lit += vec3(1.7, 0.95, 0.42) * (0.3 + 0.7 * max(dot(n, normalize(to)), 0.0)) * 1.1 / (0.7 + dot(to, to)); }
        // A little light round you, so that you never lose yourself in the dark.
        vec3 to = vec3(u_you.x, 1.5, u_you.y) - p;
        lit += vec3(0.20, 0.55, 0.75) * 0.55 / (0.7 + dot(to, to));
        if (u_time.w > 0.5) {
            vec2 gun = u_shot.xy;
            vec3 g = vec3(gun.x, 1.0, gun.y) - p;
            lit += vec3(3.0, 1.7, 0.6) / (0.4 + dot(g, g));
        }
        vec3 col = paint * lit + glow + vec3(0.7, 0.85, 1.2) * shine(n, -d, moon, rough) * open * 0.4;
        // Snow in the air catches the torchlight.
        for (int i = 0; i < 2; i++) {
            float sum = 0.0;
            for (int k = 0; k < 4; k++) { vec3 q = o + d * ((0.35 + 0.35 * float(k) - o.y) / d.y); if (q.y > p.y) sum += torch(i, q.xz) * (0.6 + 0.8 * vnoise(q.xz * 2.0 + t * 0.6)); }
            col += u_ink[i].rgb * sum * 0.022;
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_you: float4, u_guard: float4[2], u_ink: float4[2], u_box: float4[5], u_shot: float4 }
var effect = gfx::Pipeline { 0 };

fn sx(x: f64) -> f32 { return ((x - 80) * 0.1) as f32; }
fn sz(y: f64) -> f32 { return ((50 - y) * 0.1) as f32; }

fn ink(p: i64) -> float4 {
    if p == SUSPICIOUS { return float4 { 1.0, 0.62, 0.08, 1.0 }; }
    if p == ALERT { return float4 { 1.0, 0.05, 0.07, 1.0 }; }
    if p == EVASION { return float4 { 1.0, 0.28, 0.03, 1.0 }; }
    if p == CAUTION { return float4 { 0.10, 0.50, 1.0, 1.0 }; }
    return float4 { 0.05, 0.85, 0.40, 1.0 };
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
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(BASE); }
    let reach = if w.phase == CAUTION { 62.0 } else { 48.0 };
    let a = w.guards[0];
    let b = w.guards[1];
    let shooter = w.guards[w.shot_from];
    let mx = shooter.x + cos(shooter.face) * 7;
    let my = shooter.y + sin(shooter.face) * 7;
    var boxes = [float4 { 0.0, 0.0, 0.0, 0.0 }; 5];
    for wall, i in WALLS { boxes[i] = float4 { sx(wall.x + wall.w / 2), sz(wall.y + wall.h / 2), (wall.w * 0.05) as f32, (wall.h * 0.05) as f32 }; }
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, (reach * 0.1) as f32, HALF_VIEW as f32, if w.shot_t > 0 { 1.0 } else { 0.0 } },
        float4 { sx(w.px), sz(w.py), (-w.pface) as f32, (w.pstride * 0.42) as f32 },
        [float4 { sx(a.x), sz(a.y), (-a.face) as f32, (a.stride * 0.42) as f32 }, float4 { sx(b.x), sz(b.y), (-b.face) as f32, (b.stride * 0.42) as f32 }],
        [ink(phase_of(0)), ink(phase_of(1))],
        boxes,
        float4 { sx(mx), sz(my), sx(w.shot_x), sz(w.shot_y) },
    });

    // The last place anyone saw the player, shared by both guards.
    if w.phase == ALERT || w.phase == EVASION {
        let c = tone(w.phase);
        let r = 5 + 1.2 * sin(time * 7);
        ring_w(w.lkp_x, w.lkp_y, r, c, 0.7);
        for k in 4 {
            let a = k * PI / 2 + time;
            line_w(w.lkp_x + cos(a) * r, w.lkp_y + sin(a) * r, w.lkp_x + cos(a) * (r + 3), w.lkp_y + sin(a) * (r + 3), c, 0.7);
        }
    }
    if w.shout > 0 {
        let u = (1.2 - w.shout) / 1.2;
        opacity(1 - u);
        ring_w(w.shout_x, w.shout_y, 4 + u * 70, "#ff6a5e", 1.4);
        opacity(1);
    }
    if w.shot_t > 0 {
        let from = sculpt::lifted(13, -6, mx, my, 1.1);
        let to = sculpt::lifted(13, -6, w.shot_x, w.shot_y, 0.8);
        additive(true);
        line_w(from.x, from.y, to.x, to.y, "#ffd890", 0.8);
        radial_glow(from.x, from.y, 7, "#ffe2a0", "#ff8a2000");
        additive(false);
    }
    for g in 2 {
        let gd = w.guards[g];
        let p = phase_of(g);
        var head = sculpt::lifted(13, -6, gd.x, gd.y, 1.75);
        // Keep the marks clear of the panel at the top.
        if head.y < 33 { head = sculpt::Spot { gd.x + 9, 33 }; }
        // The noticing bar floats over the head and fills from the left.
        if gd.aware > 0.02 && w.phase != ALERT {
            round_rect(head.x - 6.4, head.y - 3.4, 12.8, 2.6, 1.2, "rgba(6,12,22,0.9)");
            if gd.aware > 0.1 { round_rect(head.x - 5.8, head.y - 2.8, 11.6 * gd.aware, 1.4, 0.7, tone(p)); }
        }
        let mark = if w.phase == ALERT { "!" } else if p == SUSPICIOUS || w.phase == EVASION { "?" } else { "" };
        if mark.len == 0 { continue; }
        // The famous exclamation mark, popping as the shout goes out.
        let size = 10 * (if w.phase == ALERT { 1.15 + 0.5 * clamp((w.shout - 0.8) / 0.4, 0.0, 1.0) } else { 1.0 });
        label(mark, head.x + 0.5, head.y - 3.6 - size, "#060c16", size, 1);
        label(mark, head.x, head.y - 4 - size, tone(p), size, 1);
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
