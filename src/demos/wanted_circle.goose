namespace wanted_circle_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The police don't search the whole city. They search a circle. Get out of it without being seen
// and the hunt is off. Every time a car sees you, the circle jumps to where you are now.

let LOOP = 30.0;
let BLOCK_X = 32.0;
let BLOCK_Y = 27.0;

struct Cop { x: f64 = 0, y: f64 = 0, yaw: f64 = 0, tx: f64 = 0, ty: f64 = 0, sees: bool = false }
struct World { x: f64 = 80, y: f64 = 54, yaw: f64 = 0, dx: f64 = 1, dy: f64 = 0, wx: f64 = 0, wy: f64 = 0, cops: Cop[5] = [Cop {}; 5], cx: f64 = 80, cy: f64 = 54, seen: f64 = -9, out: f64 = 0, free: bool = false, freed: f64 = -9, seed: i64 = 17, spotted: i64 = 0, escapes: i64 = 0, any: bool = false }
var w = World {};

// Streets run on a grid; everything drives from crossing to crossing.
fn cross_x(c: i64) -> f64 { return 80 + (c - 2) * BLOCK_X; }
fn cross_y(r: i64) -> f64 { return 54 + (r - 1.5) * BLOCK_Y; }
fn on_x(x: f64) -> i64 { return clamp(floor((x - 80) / BLOCK_X + 2.5) as i64, 0, 4); }
fn on_y(y: f64) -> i64 { return clamp(floor((y - 54) / BLOCK_Y + 2.0) as i64, 0, 3); }

fn start() {
    let e = w.escapes; let s = w.seed;
    w = World { x: cross_x(2), y: cross_y(1), .. };
    w.seed = s; w.cx = w.x; w.cy = w.y; w.seen = sim_time();
    for i in 5 { let c = [0, 4, 0, 4, 2][i]; let r = [0, 0, 3, 3, 3][i]; w.cops[i] = Cop { x: cross_x(c), y: cross_y(r), tx: cross_x(c), ty: cross_y(r), .. }; }
    w.escapes = e;
}

fn step(ctrl: Pad, radius: f64, hold: f64, jumps: bool, many: i64) {
    let now = sim_time();
    // Turning is remembered until the next crossing, so cornering is easy.
    if ctrl.x != 0 { w.wx = ctrl.x; w.wy = 0; } else if ctrl.y != 0 { w.wx = 0; w.wy = ctrl.y; }
    let c = on_x(w.x); let r = on_y(w.y);
    if hypot(w.x - cross_x(c), w.y - cross_y(r)) < 1.1 {
        if w.wx == w.dx && w.wy == w.dy { w.wx = 0; w.wy = 0; }
        if (w.wx != 0 || w.wy != 0) && !(c + w.wx as i64 < 0 || c + w.wx as i64 > 4 || r + w.wy as i64 < 0 || r + w.wy as i64 > 3) { w.dx = w.wx; w.dy = w.wy; w.x = cross_x(c); w.y = cross_y(r); w.wx = 0; w.wy = 0; }
        if c + w.dx as i64 < 0 || c + w.dx as i64 > 4 { w.dx = 0; w.dy = if r > 1 { -1.0 } else { 1.0 }; w.x = cross_x(c); }
        if r + w.dy as i64 < 0 || r + w.dy as i64 > 3 { w.dy = 0; w.dx = if c > 1 { -1.0 } else { 1.0 }; w.y = cross_y(r); }
    } else if (w.wx != 0 && w.wx == -w.dx) || (w.wy != 0 && w.wy == -w.dy) { w.dx = w.wx; w.dy = w.wy; w.wx = 0; w.wy = 0; }
    w.x += w.dx * 25 * STEP; w.y += w.dy * 25 * STEP;
    w.yaw += angle_delta(w.yaw, atan2(w.dy, w.dx)) * 12 * STEP;
    w.any = false;
    for i in many {
        var a .= w.cops[i];
        if hypot(a.x - a.tx, a.y - a.ty) < 0.8 {
            a.x = a.tx; a.y = a.ty;
            // Next crossing: straight at you while anyone sees you, else a random one in the circle.
            let ac = on_x(a.x); let ar = on_y(a.y);
            let hot = a.sees && !w.free;
            var best = 999.0;
            for d in 4 {
                let nc = ac + [1, 0, -1, 0][d]; let nr = ar + [0, 1, 0, -1][d];
                if nc < 0 || nc > 4 || nr < 0 || nr > 3 { continue; }
                let back = abs(angle_delta(a.yaw, atan2((nr - ar) * 1.0, (nc - ac) * 1.0))) > 2;
                let goal_x = if hot { w.x } else { w.cx }; let goal_y = if hot { w.y } else { w.cy };
                let far = hypot(cross_x(nc) - goal_x, cross_y(nr) - goal_y);
                let v = (if hot { far } else { max(far, radius * 0.8) + 40 * roll_dice(w.seed) }) + (if back { 26.0 } else { 0.0 });
                if v < best { best = v; a.tx = cross_x(nc); a.ty = cross_y(nr); }
            }
        }
        let d = hypot(a.tx - a.x, a.ty - a.y);
        if d > 0 { let v = if w.free { 10.0 } else { 16.0 }; a.x += (a.tx - a.x) / d * min(d, v * STEP); a.y += (a.ty - a.y) / d * min(d, v * STEP); a.yaw += angle_delta(a.yaw, atan2(a.ty - a.y, a.tx - a.x)) * 9 * STEP; }
        // Seen: same street, ahead or close by, nothing in between.
        let fx = w.x - a.x; let fy = w.y - a.y; let far = hypot(fx, fy);
        let street = abs(fx) < 4.5 || abs(fy) < 4.5;
        let was = a.sees;
        a.sees = !w.free && far < 32 && street && abs(angle_delta(a.yaw, atan2(fy, fx))) < 0.7;
        if a.sees { w.any = true; if !was { w.spotted += 1; } }
    }
    if w.free { if now - w.freed > 3 { start(); } return; }
    if w.any { w.seen = now; if jumps { w.cx = w.x; w.cy = w.y; } }
    let outside = hypot(w.x - w.cx, w.y - w.cy) > radius;
    w.out = if outside && !w.any { w.out + STEP } else { max(0.0, w.out - 2 * STEP) };
    if w.out > hold { w.free = true; w.freed = now; w.escapes += 1; }
}

fn risk(x: f64, y: f64) -> f64 {
    // How close does a car come to this spot, with a price for being in its street?
    var v = 0.0;
    for a in w.cops { if a.tx == 0 { continue; } let d = hypot(x - (a.x + a.tx) / 2, y - (a.y + a.ty) / 2); v += max(0.0, 36 - d); if (abs(x - a.x) < 5 || abs(y - a.y) < 5) && d < 34 { v += 24; } }
    return v;
}
fn pilot(t: f64) -> Input {
    // Looks two crossings ahead: away from the middle of the circle, away from the cars.
    let c = on_x(w.x); let r = on_y(w.y);
    if hypot(w.x - cross_x(c), w.y - cross_y(r)) > 1.2 { return Input {}; }
    var best = -999.0; var way = 0;
    for d in 4 {
        let nc = c + [1, 0, -1, 0][d]; let nr = r + [0, 1, 0, -1][d];
        if nc < 0 || nc > 4 || nr < 0 || nr > 3 { continue; }
        for e in 4 {
            let mc = nc + [1, 0, -1, 0][e]; let mr = nr + [0, 1, 0, -1][e];
            if mc < 0 || mc > 4 || mr < 0 || mr > 3 { continue; }
            let v = 1.5 * hypot(cross_x(mc) - w.cx, cross_y(mr) - w.cy) + 0.8 * hypot(cross_x(nc) - w.cx, cross_y(nr) - w.cy) - risk(cross_x(nc), cross_y(nr)) - 0.5 * risk(cross_x(mc), cross_y(mr));
            if v > best { best = v; way = d; }
        }
    }
    return Input { x: [1.0, 0.0, -1.0, 0.0][way], y: [0.0, 1.0, 0.0, -1.0][way], .. };
}

let WALL = ["#e8c8a0", "#c98a7a", "#9ab8c8", "#d8d0c0", "#b8a0c8", "#a8c8a0"];

export "wanted-circle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let radius = number_control("radius", 42);
    let hold = number_control("hold", 3);
    let jumps = toggle("jumps");
    let many = number_control("cars", 3) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; start(); }
    for i in steps { step(tick(pilot(sim_time())), radius, hold, jumps, many); }
    let t = sim_time();
    scene3(t, 0, 1.0, 1.0, "#2b2a50", "#ff9a6a", 80, 54, 0, 420);
    night3(0.35);
    shape3(BLOCK, 80, 54, -5, 700, 600, 8, "#474c62", GRAIN);
    // Dashed lines on the streets.
    for r in 4 { for k in 26 { shape3(CUBE, -6 + k * 7.0, cross_y(r), -0.9, 3.4, 0.7, 0.3, "#e8e0c0"); } }
    for c in 5 { for k in 17 { shape3(CUBE, cross_x(c), -2 + k * 7.0, -0.9, 0.7, 3.4, 0.3, "#e8e0c0"); } }
    for by in 5 {
        for bx in 6 {
            let x = 80 + (bx - 2.5) * BLOCK_X; let y = 54 + (by - 2.0) * BLOCK_Y; let i = by * 6 + bx;
            let u = scenic_seed(i * 3.0);
            shape3(BLOCK, x, y, -0.4, BLOCK_X - 9.6, BLOCK_Y - 9.6, 1.6, if i % 7 == 3 { "#7fbf5a" } else { "#a8a4b4" }, GRAIN);
            if i % 7 == 3 { for k in 4 { leafy3(x - 6 + (k % 2) * 12, y - 4 + (k / 2) * 8, 0.4, 0.62, k % 3); } shape3(DRUM, x, y, 0.8, 8, 6, 0.8, "#5fc0ea", WAVES); continue; }
            for k in 2 {
                let hx = x - 5.6 + k * 11.2; let tall = 6 + 9 * scenic_seed(i * 5.0 + k) * (if by == 4 { 0.4 } else { 1.0 });
                shape3(BLOCK, hx, y, 0.4 + tall / 2, 9.6, 14.4, tall, WALL[(i + k * 2) % 6], GRAIN); shape3(BLOCK, hx, y, tall + 0.8, 10.4, 15.2, 1, "#5a5670"); shape3(BLOCK, hx + 1.6, y - 3, tall + 2.2, 3.4, 3.4, 2, "#8a88a0");
                for n in 3 { shape3(CUBE, hx - 3 + n * 3, y + 7.3, tall * 0.55, 1.5, 0.3, 2, if scenic_seed(i * 9.0 + n + k * 3) > 0.35 { "#ffe08a" } else { "#3a3f60" }, if scenic_seed(i * 9.0 + n + k * 3) > 0.35 { NEON } else { 0.0 }); }
            }
        }
    }
    // The search circle, red and blue by turns.
    if !w.free {
        let blink = sin(t * 9) > 0;
        for k in 60 { let a = k * PI / 30 + t * 0.15; let x = w.cx + radius * cos(a); let y = w.cy + radius * sin(a); shape3(CUBE, x, y, 17, 1.5, radius * PI / 30 * 0.62, 1.2, if (k % 2 == 0) == blink { "#ff4b5c" } else { "#4f8fff" }, NEON, a); }
        shape3(DRUM, w.cx, w.cy, -0.6, 4, 4, 0.5, "#ffffff", NEON);
        if t - w.seen < 0.5 && w.any { ring3(w.cx, w.cy, 17, radius * (0.4 + 1.2 * (t % 0.5)), 1, "#ffffff"); }
    }
    for i in many {
        let a = w.cops[i];
        car3(a.x, a.y, -0.8, a.yaw, "#f4f6ff", 0.8);
        let on = sin(t * 14 + i) > 0;
        push3(a.x, a.y, -0.8, a.yaw); for s in 2 { shape3(BLOCK, -0.6, s * 2.2 - 1.1, 6.4, 1.4, 2, 1.2, if s == 0 { "#ff3b4e" } else { "#3f7bff" }, if !w.free && on == (s == 0) { NEON } else { 0.0 }); } shape3(BLOCK, 0, 0, 1.8, 10, 5.4, 0.7, "#22264a"); pop3();
        // What this car can see down its street.
        if !w.free { for k in 6 { let d = 8 + k * 5.0; shape3(CUBE, a.x + d * cos(a.yaw), a.y + d * sin(a.yaw), -0.7, 4.4, 3 + 0.25 * d, 0.3, if a.sees { "#ff5d6c" } else { "#fff0b0" }, if a.sees { NEON } else { 0.0 }, a.yaw); } }
        if !w.free { torch3(a.x, a.y, 9, 0, 2 * PI, 26, if on { "#ff6a7a" } else { "#6a9aff" }, 0.8); }
    }
    car3(w.x, w.y, -0.8, w.yaw, "#ff9a1f", 0.86);
    shape3(CONE, w.x, w.y, 14 + sin(t * 5), 4, 4, 5, "#ffb020", NEON, 0, 0, PI);
    for k in 3 { torch3([30.0, 80.0, 130.0][k], 60, 60, 0, 2 * PI, 130, "#ffd0a8", 0.7); }
    finish3();
    plate(if w.free { "THEY LOST YOU" } else if w.any { "SEEN" } else if w.out > 0 { "KEEP HIDDEN" } else { "GET OUT" }, 4, 3, 48, if w.free { "#7df7a8" } else if w.any { "#ff8d98" } else { "#ffe27a" });
    gauge("LOSING THEM", if w.free { 1.0 } else { min(1.0, w.out / hold) }, 56, 3, 56, "#7df7a8");
    counter("ESCAPES", w.escapes, 118, 3, 38, "#7df7a8");
}
