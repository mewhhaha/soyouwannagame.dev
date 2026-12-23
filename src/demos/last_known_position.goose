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
    px: f64 = 150, py: f64 = 30, pface: f64 = PI, pstride: f64 = 0,
    gx: f64 = 20, gy: f64 = 30, face: f64 = 0, gstride: f64 = 0, state: i64 = 0,
    leg: i64 = 0,                 // which patrol post the guard is walking to
    lkp_x: f64 = 0, lkp_y: f64 = 0, lkp_face: f64 = PI,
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

// Nobody playing: get seen in the open, break line of sight behind a block, wait out the search,
// then creep up to the jewel behind the guard's back.
fn route(t: f64) -> f64, f64 {
    let wx = [150.0, 126.0, 126.0, 92.0, 92.0, 78.0, 78.0, 104.0, 144.0, 150.0, 150.0, 150.0];
    let wy = [30.0, 30.0, 78.0, 79.0, 79.0, 54.0, 53.0, 82.0, 82.0, 66.0, 40.0, 30.0];
    let wt = [0.0, 1.5, 3.4, 5.0, 13.4, 14.8, 16.4, 18.0, 19.6, 20.4, 22.0, 24.0];
    for i in 11 {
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
    let ox = w.px;
    let oy = w.py;
    let nx, ny = push_out(w.px + ctrl.x / len * 34 * STEP, w.py + ctrl.y / len * 34 * STEP);
    let pmoved = hypot(nx - ox, ny - oy);
    if pmoved > 0.005 {
        w.pface = turn_to(w.pface, atan2(ny - oy, nx - ox), 15.0 * STEP);
        w.pstride += pmoved;
    }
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
        w.lkp_face = w.pface;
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
        w.gstride += hypot(gx - w.gx, gy - w.gy);
        w.gx = gx;
        w.gy = gy;
        if w.state != CHASE { aim = a; }
    }
    w.face = turn_to(w.face, aim, 7.0 * STEP);
}

// ---- drawing ----

// A museum after closing time. The display plinths are the walls.
fn museum(time: f64) {
    shape3(BLOCK, 80, 50, -3.2, 176, 116, 4, "#2a3350");
    for i in 160 {
        let x = i % 16;
        let y = i / 16;
        shape3(BLOCK, x * 10 + 5.0, y * 10 + 5.0, -1, 9.85, 9.85, 2, if (x + y) % 2 == 0 { "#b9c3dc" } else { "#7886ab" }, GRAIN);
    }
    // A long carpet down the patrol route, with a gold edge.
    shape3(BLOCK, 80, 30, 0.1, 136, 7.4, 0.3, "#c9a04e");
    shape3(BLOCK, 80, 30, 0.2, 135, 6.2, 0.4, "#9c2f45", GRAIN);
    // Outer walls, with framed paintings along the back.
    shape3(BLOCK, 80, -3, 8, 176, 6, 16, "#59648c", GRAIN);
    shape3(BLOCK, 80, 0.3, 1.2, 172, 1, 2.6, "#d9b365");
    for s in 2 { shape3(BLOCK, s * 168 - 4.0, 50, 4, 8, 112, 8, "#4a5479", GRAIN); }
    shape3(BLOCK, 80, 104, 1.5, 176, 7, 3, "#4a5479", GRAIN);
    let art = ["#e2715a", "#58a6c4", "#e7b64f", "#7f6bc4", "#64b089", "#d8577d"];
    for i in 6 {
        let x = 14 + i * 26.4;
        shape3(BLOCK, x, 0.4, 9.6, 13, 1.2, 9, "#c99a45", METAL);
        shape3(BLOCK, x, 0.9, 9.6, 11, 1.2, 7, art[i], GRAIN);
        shape3(ROCK, x + 2, 1.5, 8.4, 6, 0.8, 4, art[(i + 2) % 6]);
        shape3(BALL, x - 2.6, 1.5, 11.2, 2.4, 0.6, 2.4, "#ffe9bd");
    }
    for i in 5 {
        let b = WALLS[i];
        let x = b.x + b.w / 2;
        let y = b.y + b.h / 2;
        shape3(BLOCK, x, y, 0.9, b.w + 1.4, b.h + 1.4, 1.8, "#8f9abd");
        shape3(BLOCK, x, y, 5, b.w, b.h, 9, "#6b779f", GRAIN);
        shape3(BLOCK, x, y, 9.8, b.w + 0.8, b.h + 0.8, 1.2, "#c6cfe6");
        wall3(b.x, b.y, b.w, b.h, 11);
        exhibit(i, x, y, time);
    }
}

fn exhibit(i: i64, x: f64, y: f64, time: f64) {
    if i == 0 {
        // A row of vases.
        for k in 3 {
            let u = x - 6 + k * 6.0;
            let c = if k == 1 { "#3f8fb4" } else { "#d8734f" };
            shape3(BALL, u, y, 13, 4.4, 4.4, 5, c);
            shape3(DRUM, u, y, 16, 1.8, 1.8, 3, c);
            shape3(DRUM, u, y, 17.4, 3, 3, 0.6, "#ffe2a4");
        }
    } else if i == 1 {
        // A ship.
        for k in 7 { shape3(BLOCK, x - 6 + k * 2.0, y, 12 + 0.1 * (k - 3.0) * (k - 3.0), 2.1, 4.6 - 0.3 * abs(k - 3.0), 2.4, "#9b6238", GRAIN); }
        for k in 2 {
            rod3(x - 3 + k * 6.0, y, 12, x - 3 + k * 6.0, y, 20, 0.3, "#6d452c");
            shape3(BLOCK, x - 3 + k * 6.0, y + 0.8, 16.6, 4.6, 0.7, 5, "#fff0cf", 0, 0, 0.15);
        }
    } else if i == 2 {
        // The prize: a gem that turns under its own light.
        shape3(DRUM, x, y, 11, 8, 8, 1.4, "#d9b365", METAL);
        shape3(GEM, x, y, 16 + 0.5 * sin(time * 1.4), 6.4, 6.4, 8, "#ff5f9e", METAL, time * 0.8);
        shape3(GEM, x, y, 16 + 0.5 * sin(time * 1.4), 2.4, 2.4, 3.4, "#ffc9e2", NEON, time * 0.8);
        for s in 2 {
            shape3(DRUM, x - 10 + s * 20.0, y, 12, 3, 3, 3, "#d9b365", METAL);
            shape3(BALL, x - 10 + s * 20.0, y, 14.6, 4, 4, 4, "#d8dff3");
        }
    } else if i == 3 {
        // A little dinosaur.
        for k in 9 {
            let u = (k - 4) as f64;
            shape3(ROUND, x + u * 1.7, y, 13.5 + 1.1 * cos(u * 0.6) + (if k == 8 { 1.8 } else { 0.0 }), 1.5, 3.4 - 0.28 * abs(u), 2.6 - 0.2 * abs(u), "#fbf3dc");
            if k == 3 || k == 5 { for s in 2 { rod3(x + u * 1.7, y - 1.4 + s * 2.8, 13, x + u * 1.7, y - 2 + s * 4.0, 10.4, 0.5, "#fbf3dc"); } }
        }
        shape3(ROUND, x + 8.4, y, 17, 3.4, 2.4, 2, "#fbf3dc");
    } else {
        // A globe on a stand.
        shape3(DRUM, x, y, 11, 6, 6, 1.4, "#8b5b3a");
        shape3(BALL, x, y, 15.4, 7, 7, 7, "#3c86b4", GRAIN);
        shape3(ROCK, x + 1.2, y + 1.4, 16.2, 5, 4.6, 4.6, "#7fb46a", GRAIN, time * 0.2);
        hoop3(x, y, 15.4, 4.3, 0.24, "#ffd98a", METAL);
    }
}

fn thief() {
    push3(w.px, w.py, 0, w.pface, 0, 0, 0.9);
    scout3(w.pstride * 0.55, "#27314f", "#384668", false);
    for k in 3 { shape3(BALL, 4.9, k * 2.0 - 2, 11, 1, 1.4, 1.4, "#7dffb0", NEON); }
    shape3(ROUND, -3.4, 0, 6.6, 3, 5, 5, "#b7854c", GRAIN);
    pop3();
}

fn guard_figure() {
    push3(w.gx, w.gy, 0, w.face, 0, 0, 0.95);
    scout3(w.gstride * 0.55, "#3c5b9c", "#4d70b8", true);
    shape3(DRUM, 1, 0, 14.6, 9.6, 9.6, 0.8, "#22356a");
    rod3(3, 2.8, 6.6, 7.6, 2.8, 6.6, 0.8, "#1c2438", METAL);
    shape3(BALL, 8, 2.8, 6.6, 2, 2.4, 2.4, if w.state == CHASE { "#ff8a80" } else { "#fff3c4" }, NEON);
    pop3();
}

// The remembered spot, drawn as a pale copy of the player in the pose last seen.
fn memory(time: f64) {
    push3(w.lkp_x, w.lkp_y, 0, w.lkp_face, 0, 0, 0.98);
    let c = "#b9e4ff";
    for s in 2 {
        let side = s * 2.0 - 1;
        rod3(0, side * 1.35, 5, side * 1.8, side * 1.6, 1, 1.1, c, GHOST);
        shape3(BALL, 0, side * 3.1, 7, 3.4, 2.8, 3.4, c, GHOST);
        rod3(0, side * 3.1, 7, -side * 1.8, side * 3, 4.3, 1.1, c, GHOST);
    }
    shape3(ROUND, 0, 0, 5.6, 5.4, 6.6, 6, c, GHOST);
    shape3(ROUND, 0.3, 0, 10.8, 7.8, 8, 7.2, c, GHOST);
    for k in 3 { shape3(BALL, 4.7, k * 2.0 - 2, 11, 1, 1.4, 1.4, "#ffffff", NEON); }
    pop3();
    for k in 2 {
        let u = (time * 0.7 + k * 0.5) % 1.0;
        hoop3(w.lkp_x, w.lkp_y, 0.6, 5 + u * 12, 0.5 * (1 - u), "#a8dcff", NEON);
    }
}

export "last-known-position" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { build_grid(); }
    let show = toggle("ghost");
    let cheat = toggle("cheat");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), cheat); }

    // The guard's torch is its view. The plinths stop the light and its eyes alike.
    scene3(time, 0, 1.12, 0.98, "#0a0f20", "#0a0f20", 80, 47, 0, 420);
    night3(0.34);
    museum(time);
    let sees = w.state == CHASE;
    torch3(w.gx, w.gy, 10, w.face, HALF_VIEW, RANGE, if sees { "#ff6a62" } else { "#ffe2a0" }, 1.1);
    torch3(75, 42, 20, 0, 2 * PI, 26, "#ff7fb4", 0.9);
    guard_figure();
    thief();
    if w.state == SEARCH && !cheat && show {
        memory(time);
        torch3(w.lkp_x, w.lkp_y, 16, 0, PI, 17, "#7cc6ff", 0.6);
        let n = 9;
        for i in 1..n {
            let u = ((i as f64) - 1 + (time * 1.6) % 1.0) / n;
            shape3(GEM, w.gx + (w.lkp_x - w.gx) * u, w.gy + (w.lkp_y - w.gy) * u, 1.4, 1.1, 1.1, 1.1, "#bfe6ff", NEON);
        }
    }
    if w.shot_t > 0 {
        let mx = w.gx + cos(w.face) * 9;
        let my = w.gy + sin(w.face) * 9;
        rod3(mx, my, 6.4, w.shot_x, w.shot_y, 6, 0.36, "#fff0b0", NEON);
        shape3(GEM, mx, my, 6.4, 5, 5, 5, "#ffd76a", NEON, time * 9);
        shape3(GEM, w.shot_x, w.shot_y, 6, 4, 4, 4, "#fff3c8", NEON, time * 7);
    }
    finish3();

    var status = "ON PATROL";
    var c = "#ffd98a";
    if sees { status = "IT SEES YOU"; c = "#ff6a62"; }
    if w.state == SEARCH { status = if cheat { "IT KNOWS ANYWAY" } else { "SEARCHING THE GHOST" }; c = if cheat { "#ff6a62" } else { "#a8dcff" }; }
    let wide = if w.state == PATROL { 37.0 } else if sees { 42.0 } else { 64.0 };
    round_rect(3, 88.5, wide, 8.5, 2, "rgba(6,10,24,0.88)");
    ell(8, 92.7, 1.6, 1.6, c);
    label(status, 12, 90.5, "#eef4ff", 4.4);
}
