namespace kill_the_nest_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Killing ghosts is a tie at best: the nest makes a new one every moment, as long as there are
// fewer than its limit. The thing to hit is the thing that makes them.

let LOOP = 30.0;
let MANY = 30;
let NESTS = [[134.0, 30.0], [136.0, 80.0], [74.0, 26.0]];

struct Ghost { on: bool = false, x: f64 = 0, y: f64 = 0, born: f64 = 0, from: i64 = 0 }
struct Axe { on: bool = false, x: f64 = 0, y: f64 = 0, dx: f64 = 0, dy: f64 = 0, far: f64 = 0 }
struct World { x: f64 = 20, y: f64 = 62, face: f64 = 0, foot: f64 = 0, moving: bool = false, all: Ghost[30] = [Ghost {}; 30], axes: Axe[4] = [Axe {}; 4], life: f64 = 100, nest: i64[3] = [3; 3], next: f64[3] = [0.4, 0.8, 1.2], hit: f64[3] = [-9.0; 3], slain: i64 = 0, made: i64 = 0, wait: f64 = 0, hurt: f64 = -9, px: f64 = 0, py: f64 = 0, poof: f64 = -9, falls: i64 = 0 }
var w = World {};

fn blocked(x: f64, y: f64) -> bool {
    if x < 10 || x > 150 || y < 17 || y > 95 { return true; }
    // Two inner walls with openings.
    if abs(x - 52) < 5 && !(y > 52 && y < 72) { return true; }
    if abs(x - 102) < 5 && !(y > 36 && y < 52) && !(y > 72 && y < 86) { return true; }
    for n, i in NESTS { if w.nest[i] > 0 && abs(x - n[0]) < 7 && abs(y - n[1]) < 6 { return true; } }
    return false;
}

fn step(ctrl: Pad, rate: f64, cap: i64, stops: bool) {
    let now = sim_time();
    let n = hypot(ctrl.x, ctrl.y);
    w.moving = n > 0;
    if n > 0 {
        w.face = atan2(ctrl.y, ctrl.x);
        let vx = ctrl.x / n * 34 * STEP; let vy = ctrl.y / n * 34 * STEP;
        if !blocked(w.x + vx * 6, w.y) { w.x += vx; }
        if !blocked(w.x, w.y + vy * 6) { w.y += vy; }
        w.foot += 34 * STEP / 10;
    }
    w.wait -= STEP;
    if (ctrl.action || ctrl.jump) && w.wait <= 0 { for &a in w.axes { if !a.on { a = Axe { true, w.x, w.y, cos(w.face), sin(w.face), 0 }; w.wait = 0.24; break; } } }
    for &a in w.axes {
        if !a.on { continue; }
        a.x += a.dx * 95 * STEP; a.y += a.dy * 95 * STEP; a.far += 95 * STEP;
        for &g in w.all { if g.on && a.on && hypot(g.x - a.x, g.y - a.y) < 6 { g.on = false; a.on = false; w.slain += 1; w.px = g.x; w.py = g.y; w.poof = now; } }
        for c, i in NESTS { if a.on && w.nest[i] > 0 && hypot(c[0] - a.x, c[1] - a.y) < 10.5 { a.on = false; w.hit[i] = now; w.nest[i] -= 1; } }
        if a.far > 100 || blocked(a.x, a.y) { a.on = false; }
    }
    for c, i in NESTS {
        if w.nest[i] <= 0 && stops { continue; }
        w.next[i] -= STEP;
        var mine = 0;
        for g in w.all { if g.on && g.from == i { mine += 1; } }
        if w.next[i] > 0 || mine >= cap { continue; }
        w.next[i] = 60 / rate;
        for &g in w.all { if !g.on { g = Ghost { true, c[0] - 9, c[1] + 2, now, i }; w.made += 1; break; } }
    }
    if w.life <= 0 { w.life = 100; w.x = 20; w.y = 62; w.falls += 1; for &g in w.all { g.on = false; } }
    for i in MANY {
        var g .= w.all[i];
        if !g.on { continue; }
        let d = hypot(w.x - g.x, w.y - g.y);
        // Ghosts drift straight at you, and keep a little distance from each other.
        var gx = (w.x - g.x) / max(d, 1.0) * 13;
        var gy = (w.y - g.y) / max(d, 1.0) * 13;
        for h in w.all { if h.on { let e = hypot(h.x - g.x, h.y - g.y); if e > 0.01 && e < 8 { gx += (g.x - h.x) / e * 9; gy += (g.y - h.y) / e * 9; } } }
        g.x += gx * STEP; g.y += gy * STEP;
        if d < 6 { g.on = false; w.life -= 6; w.hurt = now; w.px = g.x; w.py = g.y; w.poof = now; }
    }
}

// The replay first stands and fights, then goes for the nests one by one.
let WAY = [[24.0, 62.0], [62.0, 62.0], [74.0, 58.0], [74.0, 43.0], [84.0, 44.0], [118.0, 44.0], [122.0, 30.0], [118.0, 44.0], [118.0, 80.0]];
var leg = 0;
fn pilot(t: f64) -> Input {
    if t < 0.2 || w.x == 20 { leg = 0; }
    // Aim at the closest ghost in front.
    var best = 34.0; var gx = 0.0; var gy = 0.0;
    for g in w.all { if g.on { let d = hypot(g.x - w.x, g.y - w.y); if d < best { best = d; gx = g.x - w.x; gy = g.y - w.y; } } }
    let throw = (t % 0.3) < 0.15;
    if t < 7 || best < 9 {
        if best > 26 { return Input {}; }
        let a = (atan2(gy, gx) / (PI / 4) + 8.5) as i64 % 8;
        return Input { x: if a == 0 || a == 1 || a == 7 { 1.0 } else if a >= 3 && a <= 5 { -1.0 } else { 0.0 }, y: if a >= 1 && a <= 3 { 1.0 } else if a >= 5 { -1.0 } else { 0.0 }, action: throw, .. };
    }
    for c, i in NESTS {
        if w.nest[i] <= 0 { continue; }
        if abs(c[1] - w.y) < 5 && c[0] - w.x > 0 && c[0] - w.x < 36 { return Input { x: 1, action: throw, .. }; }
        if abs(c[0] - w.x) < 5 && w.y > c[1] && w.y - c[1] < 36 { return Input { y: -1, action: throw, .. }; }
    }
    if leg >= WAY.len as i64 { return Input {}; }
    if leg == 4 && w.nest[2] > 0 { return Input { y: -1, action: throw, .. }; }
    let p = WAY[leg];
    if hypot(p[0] - w.x, p[1] - w.y) < 2.4 { leg += 1; return Input {}; }
    return Input { x: if abs(p[0] - w.x) < 1.6 { 0.0 } else if p[0] > w.x { 1.0 } else { -1.0 }, y: if abs(p[1] - w.y) < 1.6 { 0.0 } else if p[1] > w.y { 1.0 } else { -1.0 }, action: throw, .. };
}

fn wall(x: f64, y: f64, wide: f64, deep: f64) {
    let nx = max(1.0, floor(wide / 9 + 0.5)) as i64;
    let ny = max(1.0, floor(deep / 9 + 0.5)) as i64;
    for i in nx { for j in ny { let u = scenic_seed(x + i * 3.0 + j * 7); shape3(BLOCK, x + wide * ((i + 0.5) / nx - 0.5), y + deep * ((j + 0.5) / ny - 0.5), 6, wide / nx, deep / ny, 13 + 1.6 * u, if u < 0.5 { "#7d73a8" } else { "#867cb2" }, GRAIN); } }
}

export "kill-the-nest" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rate = number_control("rate", 45);
    let cap = number_control("cap", 6) as i64;
    let stops = toggle("stops");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), rate, cap, stops); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#161030", "#2a1c4a", 80, 55, 0, 420);
    night3(0.74);
    paving3(-4, 8, 168, 96, 12, "#8f84b8", "#857ab0", "#978cc0");
    shape3(BLOCK, 80, 50, -6, 700, 600, 8, "#2a2148");
    wall(80, 11, 168, 9); wall(80, 101, 168, 7); wall(3, 56, 9, 82); wall(157, 56, 9, 82);
    wall(52, 33, 8, 36); wall(52, 84, 8, 26); wall(102, 25, 8, 20); wall(102, 62, 8, 18); wall(102, 92, 8, 10);
    // Treasure for whoever gets through.
    for k in 5 { shape3(DRUM, 22 + k * 5.0, 25 + (k % 2) * 3, 1 + (k % 2), 4, 4, 1.4 + (k % 3), "#ffd24a", METAL); }
    crate3(20, 86, 0, 8, 0.2); crate3(30, 88, 0, 7, 0.6); barrel3(66, 88, 0); barrel3(74, 89, 0);
    for c, i in NESTS {
        let n = w.nest[i];
        let kick = max(0.0, 1 - (t - w.hit[i]) / 0.2);
        push3(c[0], c[1], 0, 0, 0, 0, 1 + 0.12 * kick);
        if n > 0 || !stops {
            // A bone hut with a glowing door. Losing life knocks off its horns.
            shape3(DRUM, 0, 0, 0.8, 19, 17, 2, "#5a4a80", GRAIN); shape3(BALL, 0, 0, 4, 15, 13, 17, "#e8dcc4", GRAIN); shape3(BALL, -4, 4.4, 4, 7, 5, 9, if kick > 0 { "#ffffff" } else { "#a63cff" }, NEON);
            for k in max(n, 0) { let a = k * PI / 2 + 0.6; rod3(5.5 * cos(a), 5 * sin(a), 8, 9 * cos(a), 8 * sin(a), 16, 1.6, "#fff6e6"); }
        } else { for k in 6 { shape3(ROCK, 6 * cos(k * 1.1), 5 * sin(k * 1.1), 1, 5, 4, 4, "#d8ccb4", GRAIN, k); } }
        pop3();
        if n > 0 || !stops { torch3(c[0] - 6, c[1] + 8, 10, 0, 2 * PI, 50, "#b56cff", 0.9); }
        if t - w.hit[i] < 0.4 { burst3(c[0], c[1], 9, (t - w.hit[i]) / 0.4, 14, if n > 0 { "#fff0c4" } else { "#ffb93f" }, if n > 0 { 8 } else { 22 }); }
    }
    for g, i in w.all {
        if !g.on { continue; }
        let grow = min(1.0, (t - g.born) * 3);
        push3(g.x, g.y, 2 + sin(t * 4 + i), atan2(w.y - g.y, w.x - g.x), 0, 0, 0.9 * grow);
        shape3(BALL, 0, 0, 5, 7, 7, 8.4, "#dff4ff", METAL); shape3(CONE, -1.4, 0, 1.4, 6.6, 6.6, 7, "#b8e0ff", 0, 0, 0, PI);
        for k in 2 { shape3(BALL, 3, k * 3 - 1.5, 6, 1.4, 1.6, 2.2, "#2b1a4a"); rod3(1, k * 6 - 3.0, 4.6, 5, k * 5 - 2.5, 4.6 + sin(t * 5 + i), 1.5, "#dff4ff"); }
        pop3();
    }
    for a in w.axes { if a.on { push3(a.x, a.y, 6, atan2(a.dy, a.dx), t * 22); rod3(-2.6, 0, 0, 2.6, 0, 0, 0.8, "#9a5a2c"); shape3(BLOCK, 2.6, 0, 1, 2, 1, 4, "#e8f0ff", METAL); pop3(); } }
    if t - w.poof < 0.35 { burst3(w.px, w.py, 6, (t - w.poof) / 0.35, 10, "#dff4ff", 8); }
    var p = Pose {};
    p.phase = w.foot; p.stride = if w.moving { 1.0 } else { 0.0 };
    if w.wait > 0 { p.right = 1; p.rx = 4; p.ry = 1.6; p.rz = 5 + 10 * w.wait; }
    push3(w.x, w.y, 0.6, w.face, 0, 0, 1.05);
    traveller3(p, if t - w.hurt < 0.2 { "#ffffff" } else { "#ff4b5c" }, "#ffd24a", "#c98a3c");
    pop3();
    torch3(w.x, w.y, 22, 0, 2 * PI, 72, "#ffc98a", 1.0);
    for k in 3 { torch3([28.0, 78.0, 126.0][k], [20.0, 92.0, 56.0][k], 16, 0, 2 * PI, 56, "#ff9a4d", 0.7); }
    finish3();
    var left = 0;
    for n in w.nest { if n > 0 { left += 1; } }
    counter("GHOSTS SLAIN", w.slain, 4, 3, 50, "#8fe8ff");
    counter("MADE", w.made, 57, 3, 28, "#ff8d98");
    counter("NESTS", left, 88, 3, 26);
    gauge("LIFE", w.life / 100, 117, 3, 39, if w.life > 40 { "#7df7a8" } else { "#ff5d6c" });
}
