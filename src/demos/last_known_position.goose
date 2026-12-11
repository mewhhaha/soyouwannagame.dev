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

// Crisp dark architectural concrete walls with drop shadows & steel top coping.
fn draw_wall(b: Box) {
    // Deep nocturnal drop shadow.
    round_rect(b.x + 1.8, b.y + 2.4, b.w, b.h, 1.0, "rgba(1,4,12,0.65)");
    // Architectural masonry mass.
    round_rect(b.x, b.y, b.w, b.h, 0.8, "#1b263b");
    grad_rect(b.x + 0.5, b.y + 0.5, b.w - 1.0, b.h - 1.0, "#31415e", "#1d273c", false);
    // Crisp top coping trim & recessed vertical seam grooves.
    rect(b.x + 0.6, b.y + 0.5, b.w - 1.2, 1.2, "#6a80a8");
    rect(b.x + 0.5, b.y + b.h - 1.1, b.w - 1.0, 0.9, "#0d1322");
    let panels = max(2.0, floor(b.w / 10.0)) as i64;
    for p in 1..panels {
        let sx = b.x + b.w * p / (panels as f64);
        line_w(sx, b.y + 1.7, sx, b.y + b.h - 1.2, "rgba(10,16,30,0.65)", 0.6);
        line_w(sx + 0.5, b.y + 1.7, sx + 0.5, b.y + b.h - 1.2, "rgba(130,158,200,0.22)", 0.4);
    }
    box(b.x, b.y, b.w, b.h, "rgba(138,170,220,0.32)");
}

// Iconic Splinter Cell: Conviction luminous white translucent Ghost Silhouette + pulsing sonar ring!
fn draw_ghost_lkp(x: f64, y: f64, face: f64, time: f64) {
    // Pulsing white sonar ripple rings expanding smoothly from the frozen memory spot.
    let p1 = (time * 0.9) % 1.0;
    let p2 = (time * 0.9 + 0.5) % 1.0;
    additive(true);
    radial_glow(x, y, 12.0, "rgba(225,242,255,0.42)", "rgba(140,196,255,0.0)");
    opacity((1.0 - p1) * 0.72);
    ring_w(x, y, 4.5 + p1 * 13.0, "#eaf5ff", 0.75);
    opacity((1.0 - p2) * 0.55);
    ring_w(x, y, 4.5 + p2 * 13.0, "#a8d8ff", 0.55);
    opacity(1);
    additive(false);

    // Crisp tactical perimeter lock ring.
    ring_w(x, y, 5.2, "rgba(240,248,255,0.85)", 0.65, 1.8, 1.4);

    // Translucent luminous white agent silhouette frozen in the pose last seen.
    let shimmer = 0.76 + 0.14 * sin(time * 9.0);
    save();
    translate(x, y);
    rotate(face);
    opacity(shimmer);
    // Frosted outer ghost silhouette.
    ell(-0.4, 0, 2.7, 3.8, "rgba(210,235,255,0.45)");
    ell(-0.1, 0, 2.1, 3.1, "rgba(245,250,255,0.82)");
    // Frozen forward arms/weapon profile.
    line_w(1.2, 1.4, 4.6, 1.1, "rgba(240,248,255,0.85)", 0.95);
    // Crisp luminous head & iconic triple goggle gleam.
    ell(0.5, 0, 1.85, 1.85, "#ffffff");
    ell(1.5, -0.7, 0.4, 0.4, "#8cf5ff");
    ell(1.75, 0.0, 0.45, 0.45, "#8cf5ff");
    ell(1.5, 0.7, 0.4, 0.4, "#8cf5ff");
    opacity(1);
    restore();

    // Clean high-contrast pill tag beneath the ghost.
    let ly = if y > 82.0 { y - 12.2 } else { y + 6.4 };
    round_rect(x - 14.5, ly, 29.0, 5.4, 1.4, "rgba(6,12,26,0.86)");
    box(x - 14.3, ly + 0.15, 28.6, 5.1, "rgba(220,240,255,0.45)");
    label("LAST SEEN", x, ly + 1.0, "#eef7ff", 3.4, 1);
}

// Agile sneaking Splinter Cell agent (Sam Fisher) with iconic tri-focal emerald NVG glow.
fn draw_agent(x: f64, y: f64, face: f64, stride: f64) {
    let sway = sin(stride * 0.55) * 0.35;
    ell(x + 0.7, y + 1.1, 3.3, 2.7, "rgba(0,0,0,0.62)");
    // Subtle dark-emerald stealth ring so the player reads effortlessly in midnight shadow.
    radial_glow(x, y, 6.2, "rgba(56,238,148,0.22)", "rgba(56,238,148,0.0)");
    ring_w(x, y, 4.0, "rgba(72,240,152,0.52)", 0.55);

    save();
    translate(x, y);
    rotate(face);
    // Agile crouched black ops shoulders & tac-suit seams.
    ell(-0.5, 0, 2.5, 3.5, "#0b111c");
    ell(-0.2, 0, 1.9, 2.8, "#1e2c3e");
    line_w(-1.1, -1.7, 1.0, -1.3, "#364f6a", 0.5);
    line_w(-1.1, 1.7, 1.0, 1.3, "#364f6a", 0.5);
    // Suppressed Five-seveN pistol forward.
    line_w(1.5, 1.4 + sway, 4.8, 1.1 + sway, "#2d3b4d", 0.85);
    line_w(3.2, 1.25 + sway, 5.2, 1.05 + sway, "#111722", 0.65);
    // Head + iconic Splinter Cell tri-focal emerald NVG goggles!
    ell(0.4, 0, 1.8, 1.8, "#141d28");
    additive(true);
    radial_glow(2.0, 0, 3.6, "rgba(62,255,140,0.55)", "rgba(62,255,140,0.0)");
    ell(1.55, -0.82, 0.5, 0.5, "#42ff96");
    ell(1.95, 0.0, 0.55, 0.55, "#8affbe");
    ell(1.55, 0.82, 0.5, 0.5, "#42ff96");
    additive(false);
    restore();
}

// Patrolling mercenary guard with weapon-mounted flashlight.
fn draw_guard(x: f64, y: f64, face: f64, stride: f64, state: i64) {
    let sway = sin(stride * 0.5) * 0.3;
    ell(x + 0.8, y + 1.2, 3.6, 3.0, "rgba(0,0,0,0.62)");
    save();
    translate(x, y);
    rotate(face);
    // Tactical dark vest & olive-crimson shoulder pads.
    ell(-0.4, 0, 2.7, 3.8, "#1c1a28");
    ell(-0.2, 0, 2.1, 3.2, "#4a323e");
    ell(-0.4, 0, 1.5, 2.2, "#2a202d");
    // Weapon + glowing flashlight barrel mount.
    line_w(1.0, 1.5 + sway, 6.4, 1.1 + sway, "#161b26", 1.1);
    line_w(2.2, 1.4 + sway, 4.6, 1.2 + sway, "#687389", 0.45);
    additive(true);
    radial_glow(6.4, 1.1 + sway, 3.4,
        if state == CHASE { "rgba(255,90,104,0.85)" } else { "rgba(255,236,170,0.85)" },
        "rgba(255,180,90,0.0)");
    additive(false);
    // Tactical helmet.
    ell(0.4, 0, 2.0, 2.0, "#352a38");
    ell(0.5, 0, 1.4, 1.4, "#c84f64");
    ell(1.4, 0, 0.75, 1.0, "#15101a");
    restore();
}

fn room() {
    // 3D Shadow Moses tactical deck transformed into moody midnight-blue Conviction compound.
    draw_image("blender/shadow-moses.webp", 0, 0, W, H);
    grad_rect(0, 0, W, H, "rgba(5,10,28,0.68)", "rgba(3,7,22,0.78)", false);
    // Subtle dark tactical floor seams.
    opacity(0.08);
    for i in 1..16 { line_w(i * 10.0, 0, i * 10.0, H, "#7ca6e8", 0.35); }
    for j in 1..10 { line_w(0, j * 10.0, W, j * 10.0, "#7ca6e8", 0.35); }
    opacity(1);
    box(0.5, 0.5, 159, 99, "rgba(96,126,184,0.35)");
}

export "last-known-position" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { build_grid(); }
    let show = toggle("ghost");
    let cheat = toggle("cheat");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), cheat); }

    room();

    // Warm volumetric flashlight beam (or crimson alert beam when engaged), occluded by walls.
    save();
    clip_sector(w.gx, w.gy, w.face, HALF_VIEW * 2, RANGE);
    for b in WALLS { shade_wall(b); }
    additive(true);
    if w.state == CHASE {
        radial_glow(w.gx, w.gy, RANGE, "rgba(255,68,86,0.44)", "rgba(255,40,60,0.02)");
        radial_glow(w.gx, w.gy, RANGE * 0.45, "rgba(255,150,120,0.22)", "rgba(255,60,80,0.0)");
    } else {
        radial_glow(w.gx, w.gy, RANGE, "rgba(255,214,126,0.38)", "rgba(255,176,72,0.01)");
        radial_glow(w.gx, w.gy, RANGE * 0.42, "rgba(255,245,205,0.24)", "rgba(255,210,120,0.0)");
    }
    additive(false);
    // Crisp flashlight edge falloff lines.
    let edge_col = if w.state == CHASE { "rgba(255,95,110,0.42)" } else { "rgba(255,222,145,0.28)" };
    line_w(w.gx, w.gy, w.gx + cos(w.face - HALF_VIEW) * RANGE, w.gy + sin(w.face - HALF_VIEW) * RANGE, edge_col, 0.55);
    line_w(w.gx, w.gy, w.gx + cos(w.face + HALF_VIEW) * RANGE, w.gy + sin(w.face + HALF_VIEW) * RANGE, edge_col, 0.55);
    restore();

    // Draw crisp architectural walls above the flashlight beam.
    for b in WALLS { draw_wall(b); }

    // The Ghost Silhouette at the Last Known Position while sight is broken.
    if w.state == SEARCH && !cheat {
        if show {
            line_w(w.gx, w.gy, w.lkp_x, w.lkp_y, "rgba(218,238,255,0.34)", 0.65, 2.2, 2.2);
            draw_ghost_lkp(w.lkp_x, w.lkp_y, w.lkp_face, time);
        }
    }

    // Agile sneaking agent drawn crisp over the floor.
    draw_agent(w.px, w.py, w.pface, w.pstride);

    // Shots: blazing muzzle flash, hot tracer streak, and ricochet impact burst.
    if w.shot_t > 0 {
        let mx = w.gx + cos(w.face) * 6.0;
        let my = w.gy + sin(w.face) * 6.0;
        additive(true);
        radial_glow(mx, my, 6.0, "rgba(255,232,140,0.95)", "rgba(255,140,40,0.0)");
        line_w(mx, my, w.shot_x, w.shot_y, "rgba(255,192,68,0.85)", 1.7);
        line_w(mx, my, w.shot_x, w.shot_y, "#ffffff", 0.65);
        radial_glow(w.shot_x, w.shot_y, 5.2, "rgba(255,225,130,0.9)", "rgba(255,120,40,0.0)");
        ring_w(w.shot_x, w.shot_y, 2.8 + (0.12 - w.shot_t) * 28.0, "#ffe89a", 0.65);
        additive(false);
    }

    draw_guard(w.gx, w.gy, w.face, w.gstride, w.state);

    // Sleek nocturnal tactical HUD pill at top-left.
    var status = "PATROLLING";
    var dot_col = "#f5c85c";
    var pill_w = 40.0;
    if w.state == CHASE {
        status = "SEES YOU";
        dot_col = "#ff4d5f";
        pill_w = 34.0;
    } else if w.state == SEARCH {
        status = "SEARCHING LAST KNOWN POSITION";
        dot_col = "#dceeff";
        pill_w = 88.0;
    }
    round_rect(3.0, 2.5, pill_w, 8.2, 2.0, "rgba(5,10,22,0.86)");
    box(3.2, 2.7, pill_w - 0.4, 7.8, "rgba(130,164,218,0.28)");
    ell(7.2, 6.6, 1.5, 1.5, dot_col);
    label(status, 10.6, 4.7, "#e8f1ff", 3.8, 0);

    if cheat {
        round_rect(108.0, 2.5, 49.0, 8.2, 2.0, "rgba(42,10,18,0.88)");
        box(108.2, 2.7, 48.6, 7.8, "rgba(255,82,102,0.5)");
        label("OMNISCIENT AI", 132.5, 4.7, "#ff8b98", 3.6, 1);
    }
}
