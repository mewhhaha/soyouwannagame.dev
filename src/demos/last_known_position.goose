namespace last_known_position_lesson;
import stage;
import kit;
import std;
import math;

// The guard does not know where you are. It knows where it last saw you. While it can see
// you, that spot follows you. The moment sight breaks, the spot freezes: that is the ghost.
// The guard walks to the ghost and shoots at it, while the real player is somewhere else.

let LOOP = 24.0;
let CELL = 5.0;          // the room is a grid of 32 by 20 cells, for path finding
let COLS = 32;
let ROWS = 20;
let RANGE = 78.0;        // how far the guard sees
let HALF_VIEW = 1.2;     // half the field of view, in radians
let BODY = 2.8;

let PATROL = 0;
let CHASE = 1;
let SEARCH = 2;

struct Box { x: f64, y: f64, w: f64, h: f64 }
let WALLS = [Box { 25, 15, 20, 10 }, Box { 95, 15, 20, 10 }, Box { 60, 37, 30, 10 }, Box { 25, 60, 20, 10 }, Box { 95, 60, 20, 10 }];

struct World {
    px: f64 = 150, py: f64 = 30,
    gx: f64 = 20, gy: f64 = 30, face: f64 = 0, state: i64 = 0,
    leg: i64 = 0,                 // which patrol post the guard is walking to
    lkp_x: f64 = 0, lkp_y: f64 = 0,
    seen_ever: bool = false,
    look: f64 = 0,                // seconds spent looking around at the ghost
    fire: f64 = 0,                // seconds until the next shot
    shot_x: f64 = 0, shot_y: f64 = 0, shot_t: f64 = 0,
    goal: i64 = -1,               // the cell the distance field was built for
}
var w = World {};
var open: bool[640] = [true;640];
var dist: i64[640] = [0;640];
var queue: i64[640] = [0;640];
var ready = false;

// ---- the room ----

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

// Is there a clear line between two points? `margin` fattens the walls, for a body that has width.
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

fn build_grid() {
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

// Distance in steps from every cell to the goal cell: a flood fill outward from the goal.
fn flood(goal: i64) {
    for i in 640 { dist[i] = 9999; }
    var head = 0;
    var tail = 0;
    dist[goal] = 0;
    queue[0] = goal;
    tail = 1;
    while head < tail {
        let c = queue[head];
        head += 1;
        let cx = c % COLS;
        let cy = c / COLS;
        for n in 4 {
            var nx = cx;
            var ny = cy;
            if n == 0 { nx = cx + 1; } else if n == 1 { nx = cx - 1; } else if n == 2 { ny = cy + 1; } else { ny = cy - 1; }
            if nx >= 0 && nx < COLS && ny >= 0 && ny < ROWS {
                let k = ny * COLS + nx;
                if open[k] && dist[k] == 9999 {
                    dist[k] = dist[c] + 1;
                    queue[tail] = k;
                    tail += 1;
                }
            }
        }
    }
}

// Where to walk next to reach (tx, ty): straight there when nothing is in the way, otherwise
// downhill along the flood fill.
fn way_to(tx: f64, ty: f64) -> f64, f64 {
    if clear(w.gx, w.gy, tx, ty, BODY + 0.5) { return tx, ty; }
    let goal = cell_of(tx, ty);
    if goal != w.goal {
        flood(goal);
        w.goal = goal;
    }
    let here = cell_of(w.gx, w.gy);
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
            if open[k] && dist[k] < dist[best] { best = k; }
        }
    }
    return (best % COLS) * CELL + CELL / 2, (best / COLS) * CELL + CELL / 2;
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

// ---- the story ----

// Nobody playing: get seen in the open, break line of sight behind a block, and walk the long way
// round to the guard's back while it searches the ghost.
fn route(t: f64) -> f64, f64 {
    let wx = [150.0, 126.0, 126.0, 80.0, 30.0, 12.0, 12.0, 60.0, 150.0, 150.0, 150.0, 150.0, 150.0];
    let wy = [30.0, 30.0, 78.0, 80.0, 80.0, 64.0, 88.0, 88.0, 88.0, 88.0, 70.0, 50.0, 30.0];
    let wt = [0.0, 1.5, 3.5, 5.5, 8.0, 9.2, 10.5, 13.0, 17.0, 18.0, 20.0, 22.0, 24.0];
    for i in 12 {
        if t >= wt[i] && t < wt[i + 1] {
            let u = (t - wt[i]) / (wt[i + 1] - wt[i]);
            return wx[i] + (wx[i + 1] - wx[i]) * u, wy[i] + (wy[i + 1] - wy[i]) * u;
        }
    }
    return 150.0, 30.0;
}

fn replay() -> Input {
    let tx, ty = route(sim_time());
    let dx = tx - w.px;
    let dy = ty - w.py;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 2.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn sees_player(cheat: bool) -> bool {
    if cheat { return true; }
    let dx = w.px - w.gx;
    let dy = w.py - w.gy;
    if hypot(dx, dy) > RANGE { return false; }
    var off = atan2(dy, dx) - w.face;
    while off > PI { off -= 2 * PI; }
    while off < -PI { off += 2 * PI; }
    if abs(off) > HALF_VIEW { return false; }
    return clear(w.gx, w.gy, w.px, w.py, 0.0);
}

fn shoot_at(x: f64, y: f64) {
    if w.fire <= 0 {
        w.shot_x = x;
        w.shot_y = y;
        w.shot_t = 0.12;
        w.fire = 0.5;
    }
}

fn step(ctrl: Pad, cheat: bool) {
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    let nx, ny = push_out(w.px + ctrl.x / len * 34 * STEP, w.py + ctrl.y / len * 34 * STEP);
    w.px = nx;
    w.py = ny;

    w.fire -= STEP;
    w.shot_t -= STEP;
    var speed = 0.0;
    var aim = w.face;
    let sees = sees_player(cheat);
    if sees {
        // While the guard sees you, the remembered spot is simply where you are.
        w.state = CHASE;
        w.lkp_x = w.px;
        w.lkp_y = w.py;
        w.seen_ever = true;
        w.look = 0;
    } else if w.state == CHASE {
        w.state = SEARCH;
    }

    if w.state == CHASE {
        aim = atan2(w.py - w.gy, w.px - w.gx);
        if hypot(w.px - w.gx, w.py - w.gy) > 26 { speed = 26; }
        shoot_at(w.px, w.py);
    } else if w.state == SEARCH {
        let d = hypot(w.lkp_x - w.gx, w.lkp_y - w.gy);
        if d > 3.0 {
            speed = 24;
            aim = atan2(w.lkp_y - w.gy, w.lkp_x - w.gx);
            // Fire at the ghost while it is in sight and out of reach.
            if d < 62 && d > 14 && clear(w.gx, w.gy, w.lkp_x, w.lkp_y, 0.0) { shoot_at(w.lkp_x, w.lkp_y); }
        } else {
            // Arrived: look around for a while, then give up.
            w.look += STEP;
            aim = w.face + 1.6 * STEP;
            if w.look > 3.0 { w.state = PATROL; w.look = 0; }
        }
    } else {
        let tx = if w.leg == 0 { 20.0 } else { 140.0 };
        if hypot(tx - w.gx, 30.0 - w.gy) < 3.0 { w.leg = 1 - w.leg; }
        aim = atan2(30.0 - w.gy, tx - w.gx);
        speed = 15;
    }

    if speed > 0 {
        var tx = w.lkp_x;
        var ty = w.lkp_y;
        if w.state == CHASE { tx = w.px; ty = w.py; }
        if w.state == PATROL { tx = if w.leg == 0 { 20.0 } else { 140.0 }; ty = 30.0; }
        let mx, my = way_to(tx, ty);
        let a = atan2(my - w.gy, mx - w.gx);
        let gx, gy = push_out(w.gx + cos(a) * speed * STEP, w.gy + sin(a) * speed * STEP);
        w.gx = gx;
        w.gy = gy;
        if w.state != CHASE { aim = a; }
    }
    w.face = turn_to(w.face, aim, 7.0 * STEP);
}

// ---- drawing ----

// Cut the part of the view that lies behind a wall: extend the wall's near edge away from the guard.
fn shade_edge(ax: f64, ay: f64, bx: f64, by: f64, distance: f64) {
    let k = 1 + RANGE / distance;
    clip_out_quad(ax, ay, bx, by,
        w.gx + (bx - w.gx) * k, w.gy + (by - w.gy) * k,
        w.gx + (ax - w.gx) * k, w.gy + (ay - w.gy) * k);
}

fn shade_wall(b: Box) {
    let right = b.x + b.w;
    let bottom = b.y + b.h;
    if w.gx < b.x { shade_edge(b.x, b.y, b.x, bottom, b.x - w.gx); }
    if w.gx > right { shade_edge(right, b.y, right, bottom, w.gx - right); }
    if w.gy < b.y { shade_edge(b.x, b.y, right, b.y, b.y - w.gy); }
    if w.gy > bottom { shade_edge(b.x, bottom, right, bottom, w.gy - bottom); }
}

fn person(x: f64, y: f64, fill: const u8[:]) {
    ell(x, y + 0.6, BODY, BODY, fill);
}

fn room() {
    rect(0, 0, W, H, "#171a2e");
    for i in 32 {
        for j in 20 {
            if (i + j) % 2 == 0 { rect(i * CELL, j * CELL, CELL, CELL, "#1a1e34"); }
        }
    }
    for b in WALLS {
        rect(b.x, b.y, b.w, b.h, "#2b3252");
        rect(b.x, b.y, b.w, 1.5, "#49527e");
    }
    box(0.5, 0.5, 159, 99, "#49527e");
}

export "last-known-position" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { build_grid(); }
    let show = toggle("ghost");
    let cheat = toggle("cheat");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), cheat); }

    room();

    // The guard's view, cut by the blocks. Red while it can see the player.
    save();
    clip_sector(w.gx, w.gy, w.face, HALF_VIEW * 2, RANGE);
    for b in WALLS { shade_wall(b); }
    rect(0, 0, W, H, if w.state == CHASE { "rgba(255,93,108,0.22)" } else { "rgba(255,200,90,0.17)" });
    restore();

    // The ghost: only while sight is broken. The guard is heading for this spot, not for you.
    if w.state == SEARCH && !cheat {
        if show {
            line(w.gx, w.gy, w.lkp_x, w.lkp_y, "rgba(243,244,255,0.35)", 2, 2);
            opacity(0.8);
            person(w.lkp_x, w.lkp_y, "#e8ecff");
            opacity(1);
            ring(w.lkp_x, w.lkp_y, BODY + 2.5, "#f3f4ff", 1.5, 1.5);
            label("last seen", w.lkp_x, w.lkp_y + 6, "#f3f4ff", 4, 1);
        }
    }

    // The player is drawn over everything else.
    person(w.px, w.py, "#79d6c0");
    ell(w.px, w.py - 1.4, 1.0, 1.0, "#d8fff4");

    // Shots: a short tracer from the guard to where it aimed.
    if w.shot_t > 0 {
        line(w.gx, w.gy, w.shot_x, w.shot_y, "#ffe07a");
        ring(w.shot_x, w.shot_y, 2.5, "#ffe07a");
    }
    person(w.gx, w.gy, "#d8556a");
    line(w.gx, w.gy, w.gx + cos(w.face) * 6.5, w.gy + sin(w.face) * 6.5, "#ffd0d8");

    var status = "patrolling";
    if w.state == CHASE { status = "sees you"; } else if w.state == SEARCH { status = "searching the last known position"; }
    label(status, 4, 3, "#8d93b8", 4.5, 0);
}
