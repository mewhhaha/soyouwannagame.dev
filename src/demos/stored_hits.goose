namespace stored_hits_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Freeze a boulder and hit it. Its speed stays zero, but every blow is added to a stored push.
// When time starts again, the whole sum arrives in one step.

let LOOP = 28.0;
let HOME = 46.0;

struct World { phase: i64 = 0, began: f64 = 0, x: f64 = 46, z: f64 = 8, vx: f64 = 0, vz: f64 = 0, sx: f64 = 0, sz: f64 = 0, hits: i64 = 0, hit: f64 = -9, tries: i64 = 0, best: f64 = 0, far: f64 = 0, roll: f64 = 0, cam: f64 = 0, trail: f64[2][24] = [[0.0; 2]; 24], many: i64 = 0, landed: f64 = -9 }
var w = World {};

fn again() { let b = w.best; let n = w.tries + 1; w = World { began: sim_time(), tries: n, best: b, .. }; }

fn step(ctrl: Pad, freeze: f64, blow: f64, adds: bool) {
    let now = sim_time();
    let press = ctrl.action_pressed || ctrl.jump_pressed;
    let u = now - w.began;
    if w.phase == 0 {
        if press && u > 0.3 { w.phase = 1; w.began = now; }
        return;
    }
    if w.phase == 1 {
        if press && now - w.hit > 0.18 {
            w.hits += 1; w.hit = now;
            // Up or down on the stick tips the push.
            let a = 0.62 + ctrl.y * -0.3;
            if adds { w.sx += blow * cos(a); w.sz += blow * sin(a); } else { w.sx = blow * cos(a); w.sz = blow * sin(a); }
        }
        if u > freeze { w.phase = 2; w.began = now; w.vx = w.sx; w.vz = w.sz; }
        return;
    }
    w.vz -= 62 * STEP;
    w.x += w.vx * STEP; w.z += w.vz * STEP; w.roll += w.vx * STEP / 8;
    if w.z < 8 { w.z = 8; if w.landed < 0 && w.hits > 0 { w.landed = now; } w.vz = if w.vz < -14 { -w.vz * 0.34 } else { 0.0 }; w.vx *= if w.vz > 0 { 0.8 } else { 0.965 }; }
    if (now * 25) as i64 != ((now - STEP) * 25) as i64 && w.many < 24 { w.trail[w.many] = [w.x, w.z]; w.many += 1; }
    w.far = (w.x - HOME) / 4;
    w.best = max(w.best, w.far);
    w.cam += (clamp(w.x - 84, 0, 400) - w.cam) * 6 * STEP;
    if u > 4.2 || (abs(w.vx) < 0.6 && u > 1.6) { again(); }
}

// One hit, then three, then as many as fit.
fn pilot(t: f64) -> Input {
    let u = t - w.began;
    if w.phase == 0 { return Input { action: u > 0.9 }; }
    if w.phase == 1 { let want = [1, 4, 9][w.tries % 3]; return Input { action: w.hits < want && u > 0.5 && (u % 0.32) < 0.15 }; }
    return Input {};
}

export "stored-hits" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let freeze = number_control("freeze", 4);
    let blow = number_control("blow", 17);
    let adds = toggle("adds");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), freeze, blow, adds); }
    let t = sim_time();
    let u = t - w.began;
    let c = w.cam;
    let cold = w.phase == 1;
    front3(t, 0, 0.3, 1.0, if cold { "#c9a94a" } else { "#5fb8f0" }, if cold { "#fff0b8" } else { "#fff0d8" }, 80, 42, 30, 340);
    // A meadow with a mark every ten metres, ruins and far cliffs.
    let first = floor(c / 20) - 2;
    for i in 13 { let k = first + i; shape3(BLOCK, k * 20 - c + 10, 34, -5, 20, 90, 10, if k as i64 % 2 == 0 { "#86cf58" } else { "#7dc650" }, GRAIN); shape3(BLOCK, k * 20 - c + 10, 79.4, -9, 20, 2, 16, "#b98a56", GRAIN); }
    for i in 6 { let k = floor((c - 40) / 40) + i; if k < 0 { continue; } let x = HOME + 40 * (k + 1) - c; if x < -10 || x > 180 { continue; } rod3(x, 24, 0, x, 24, 15, 0.9, "#ffffff"); shape3(CUBE, x + 3.4, 24, 12.6, 6, 0.6, 4.4, ["#ff4b5c", "#ffc93c", "#3f8bff"][k as i64 % 3]); shape3(CUBE, x, 52, 0.15, 1, 48, 0.3, "#ffffff"); number3((k + 1) * 10, 0, x, 70, 0.8, 8, "#ffffff"); }
    for i in 8 { let k = floor(c * 0.3 / 40) + i - 1; let x = k * 40 - c * 0.3; let s = scenic_seed(k * 3.0 + 77); shape3(BLOCK, x, -52, 6 + 12 * s, 38, 20, 40 + 24 * s, if k as i64 % 2 == 0 { "#c9a27a" } else { "#d2ad86" }, GRAIN); shape3(BLOCK, x, -52, 26 + 24 * s, 39, 21, 3, "#7fc850", GRAIN); }
    for i in 8 { let k = floor(c * 0.8 / 30) + i - 1; let x = k * 30 - c * 0.8; let s = scenic_seed(k * 5.0 + 31); if s < 0.3 { shape3(DRUM, x, 6, 6 + 10 * s, 8, 8, 12 + 20 * s, "#d8cdb8", GRAIN); shape3(BLOCK, x, 6, 13 + 20 * s, 11, 11, 3, "#e6dcc8", GRAIN); } else { leafy3(x, 2 - 10 * s, 0, 1.3 + 0.5 * s, (s * 10) as i64 % 3); } }
    clouds3(t, -80, 80, 5, 260);
    for k in 14 { let x = HOME - 8 + scenic_seed(k * 2.0) * 90 - c; shape3(BALL, x, 62 + 12 * scenic_seed(k + 9.0), 1, 2, 2, 1.8, ["#ffffff", "#ff8ab0", "#ffd24a"][k % 3]); }
    for k in w.many { shape3(BALL, w.trail[k][0] - c, 46, w.trail[k][1], 2, 2, 2, "#ffe27a", NEON); }
    // The boulder: gold and chained while time stands still.
    let hit = t - w.hit;
    let shake = if cold && hit < 0.15 { 0.7 * sin(t * 90) } else { 0.0 };
    push3(w.x - c + shake, 46, w.z, 0, 0, w.roll);
    let blink = cold && freeze - u < 1.2 && sin(t * 30) > 0;
    shape3(ROCK, 0, 0, 0, 17, 16, 17, if cold { if blink { "#fff6c4" } else { "#ffc93c" } } else { "#a59aa0" }, if cold { METAL } else { GRAIN }, 0.4);
    if !cold { shape3(ROCK, 3, 7, 3, 5, 3, 4, "#8a8088", GRAIN, 1); shape3(ROCK, -4, 7, -2, 6, 3, 5, "#b8aeb4", GRAIN, 2); }
    pop3();
    if cold {
        for k in 3 { let a = t * 1.5 + k * 2.1; push3(w.x - c, 46, w.z, a, 0.7 + k * 0.5); ring3(0, 0, 0, 11.4, 0.9, "#ffe27a"); pop3(); }
        // The arrow is the stored sum. It grows with every blow.
        let s = hypot(w.sx, w.sz);
        if s > 0 {
            let l = 10 + s * 0.42; let dx = w.sx / s; let dz = w.sz / s;
            let ax = w.x - c; let col = if w.hits < 4 { "#ffb020" } else if w.hits < 8 { "#ff6a2a" } else { "#ff2f4a" };
            rod3(ax + 8 * dx, 57, w.z + 8 * dz, ax + l * dx, 57, w.z + l * dz, 3 + 0.12 * w.hits, col, NEON);
            shape3(CONE, ax + (l + 4) * dx, 57, w.z + (l + 4) * dz, 9, 9, 9, col, NEON, 0, 0, atan2(dx, dz));
        }
    }
    if hit < 0.3 { burst3(w.x - 9 - c, 52, w.z, hit / 0.3, 13, "#fff6c4", 10); }
    if t - w.landed < 0.5 { burst3(w.x - c, 48, 2, (t - w.landed) / 0.5, 20, "#e8d8b0", 14); }
    // The hero with a big hammer.
    let swing = if hit < 0.25 { 1 - hit / 0.25 } else { 0.0 };
    var p = Pose {};
    p.right = 1; p.left = 1; p.rx = 1 + 4 * swing; p.ry = 1.6; p.rz = 9 - 3 * swing; p.lx = 1.4 + 4 * swing; p.ly = -0.6; p.lz = 8.4 - 3 * swing; p.lean = 0.3 * swing;
    if w.phase == 2 && u > 0.5 { p.right = 0; p.lx = 1.4; p.lz = 11; p.nod = -0.2; }
    push3(HOME - 17 - c, 50, 0, 0.3, 0, 0, 1.35);
    traveller3(p, "#3f9fd8", "#fff0d6", "#c98a3c");
    if w.phase != 2 || u < 0.5 { let a = -0.7 + 2.2 * swing; let hx = p.rx + 0.4; rod3(hx, 0.8, p.rz, hx + 8 * sin(a), 0.8, p.rz + 8 * cos(a), 0.9, "#9a5a2c"); push3(hx + 8 * sin(a), 0.8, p.rz + 8 * cos(a), 0, 0, a); shape3(BLOCK, 0, 0, 0, 7, 4, 4, "#8f98b0", METAL); shape3(BLOCK, 0, 0, 0, 1.6, 4.4, 4.4, "#ffd24a", METAL); pop3(); }
    pop3();
    finish_front3();
    counter("HITS", w.hits, 4, 3, 28);
    counter("STORED", hypot(w.sx, w.sz), 36, 3, 38, "#ffb980");
    if w.phase == 1 { gauge("FROZEN", 1 - u / freeze, 78, 3, 42, "#ffe27a"); } else if w.phase == 2 { counter("METRES", max(0.0, w.far), 78, 3, 40, "#7df7a8"); }
    counter("BEST", w.best, 126, 3, 30, "#7df7a8");
}
