namespace put_it_back_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Every thing in the garden has a home. The gardener looks at the homes now and then, and an empty
// one gives him a job: find it, take it, bring it back. That is all it takes to be teased.

let LOOP = 34.0;
let MANY = 5;

struct Thing { x: f64, y: f64, hx: f64, hy: f64 }
struct World {
    things: Thing[5] = [Thing { 38, 38, 38, 38 }, Thing { 60, 84, 60, 84 }, Thing { 92, 34, 92, 34 }, Thing { 112, 78, 112, 78 }, Thing { 80, 58, 80, 58 }],
    x: f64 = 142, y: f64 = 84, yaw: f64 = 3, foot: f64 = 0, walk: bool = false, beak: i64 = -1, honk: f64 = -9,
    gx: f64 = 52, gy: f64 = 50, gyaw: f64 = 0, gfoot: f64 = 0, gwalk: bool = false, job: i64 = -1, state: i64 = 0, began: f64 = 0, hands: i64 = -1, round: i64 = 0, fixed_n: i64 = 0, gone: f64[5] = [0; 5], chase: f64 = -9,
}
var w = World {};
let ROUNDS = [[44.0, 44.0], [66.0, 78.0], [92.0, 44.0], [106.0, 72.0], [78.0, 50.0]];

fn goes(tx: f64, ty: f64, v: f64) -> bool {
    let d = hypot(tx - w.gx, ty - w.gy);
    if d < 3 { return true; }
    w.gx += (tx - w.gx) / d * v * STEP; w.gy += (ty - w.gy) / d * v * STEP;
    w.gyaw += angle_delta(w.gyaw, atan2(ty - w.gy, tx - w.gx)) * 8 * STEP; w.gfoot += v * STEP / 10; w.gwalk = true;
    return false;
}
fn away(i: i64) -> bool { let a = w.things[i]; return hypot(a.x - a.hx, a.y - a.hy) > 5; }

fn step(ctrl: Pad, sight: f64, homes: bool) {
    let now = sim_time();
    let n = hypot(ctrl.x, ctrl.y);
    w.walk = n > 0;
    if n > 0 { let v = if w.beak >= 0 { 19.0 } else { 23.0 }; w.x = clamp(w.x + ctrl.x / n * v * STEP, 6, 154); w.y = clamp(w.y + ctrl.y / n * v * STEP, 24, 97); w.yaw += angle_delta(w.yaw, atan2(ctrl.y, ctrl.x)) * 10 * STEP; w.foot += v * STEP / 5; }
    if ctrl.jump_pressed { w.honk = now; }
    if ctrl.action_pressed {
        if w.beak >= 0 { w.beak = -1; }
        else { var best = 9.0; for a, i in w.things { let d = hypot(a.x - w.x, a.y - w.y); if d < best && w.hands != i { best = d; w.beak = i; } } if w.beak < 0 { w.honk = now; } }
    }
    if w.beak >= 0 { w.things[w.beak].x = w.x + 6 * cos(w.yaw); w.things[w.beak].y = w.y + 6 * sin(w.yaw); }
    if w.hands >= 0 { w.things[w.hands].x = w.gx + 4 * cos(w.gyaw); w.things[w.hands].y = w.gy + 4 * sin(w.gyaw); }
    w.gwalk = false;
    let u = now - w.began;
    // 0 his round, 1 "where is it?", 2 goes to get it, 3 brings it home, 4 scratches his head
    if w.state == 0 {
        let p = ROUNDS[w.round];
        if goes(p[0], p[1], 11) { w.state = 4; w.began = now; }
        if homes { for i in MANY { let a = w.things[i]; if away(i) && hypot(a.hx - w.gx, a.hy - w.gy) < sight { w.job = i; w.state = 1; w.began = now; break; } } }
    } else if w.state == 4 { if u > 1.1 { w.round = (w.round + 1) % 5; w.state = 0; } }
    else if w.state == 1 { let a = w.things[w.job]; w.gyaw += angle_delta(w.gyaw, atan2(a.hy - w.gy, a.hx - w.gx)) * 6 * STEP; if u > 1.2 { w.state = 2; w.began = now; } }
    else if w.state == 2 {
        let a = w.things[w.job];
        // He only knows where it is once he can see it. Until then he walks and looks.
        let sees = hypot(a.x - w.gx, a.y - w.gy) < sight * 2.5;
        let q = ROUNDS[(u / 4) as i64 % 5];
        let there = if sees { goes(a.x, a.y, 17) } else { let _ = goes(q[0], q[1], 14); false };
        if sees && w.beak == w.job { w.chase = now; }
        if there || (sees && hypot(a.x - w.gx, a.y - w.gy) < 6) { if w.beak == w.job { w.beak = -1; } w.hands = w.job; w.state = 3; w.began = now; }
        if !away(w.job) { w.state = 0; }
    } else if w.state == 3 { let a = w.things[w.job]; if goes(a.hx, a.hy, 13) { w.things[w.job].x = a.hx; w.things[w.job].y = a.hy; w.hands = -1; w.fixed_n += 1; w.state = 4; w.began = now; } }
}

// Steal the rake, drop it in the pond corner, and while he fetches it, take something else.
let WAY = [[114.0, 82, 1], [140.0, 92, 1], [128.0, 60, 0], [96.0, 40, 1], [146.0, 34, 1], [120.0, 46, 0], [84.0, 62, 1], [130.0, 92, 1]];
var leg = 0;
var free_at = 0.0;
fn pilot(t: f64) -> Input {
    if t < 0.1 { leg = 0; free_at = 0.8; }
    if t < free_at || leg >= 8 { return Input {}; }
    let p = WAY[leg];
    let gx = p[0] - w.x; let gy = p[1] - w.y; let d = hypot(gx, gy);
    if d < 2 { leg += 1; free_at = t + (if leg == 3 || leg == 6 { 2.4 } else { 0.4 }); return Input { action: p[2] == 1 }; }
    return Input { x: gx / d, y: gy / d, .. };
}

fn thing3(i: i64) {
    if i == 0 { shape3(DRUM, 0, 0, 2.6, 5, 5, 5, "#5fa8d8", METAL); rod3(2, 0, 3, 5.4, 0, 5.4, 1, "#5fa8d8", METAL); hoop3(-1, 0, 5, 2.4, 0.7, "#3f7ea8"); }
    else if i == 1 { shape3(BALL, 0, 0, 2.4, 6, 6, 5, "#ff8a2a"); for k in 3 { shape3(BALL, k * 1.6 - 1.6, 0, 2.4, 2.4, 6.1, 5.1, "#ff9a3d"); } rod3(0, 0, 4.6, 0.8, 0, 6.4, 0.9, "#5f8f3c"); }
    else if i == 2 { shape3(DRUM, 0, 0, 1.2, 9, 9, 0.7, "#e8c878", GRAIN); shape3(BALL, 0, 0, 2, 5, 5, 4.4, "#e8c878", GRAIN); shape3(DRUM, 0, 0, 1.9, 5.3, 5.3, 1, "#d8504a"); }
    else if i == 3 { rod3(-7, 0, 1, 6, 0, 1, 0.9, "#b5784a"); shape3(CUBE, 6.4, 0, 1, 0.9, 6.4, 0.9, "#8a94ac", METAL); for k in 5 { shape3(CUBE, 7.4, k * 1.4 - 2.8, 0.7, 2, 0.5, 0.5, "#8a94ac", METAL); } }
    else { shape3(BLOCK, 0, 0, 2.6, 6.4, 4.4, 4.4, "#d8503f"); shape3(BLOCK, 1.2, 2.4, 2.8, 2.6, 0.4, 2, "#fff0c4"); shape3(DRUM, -1.8, 2.4, 2.8, 2, 2, 0.5, "#39405e", 0, 0, PI / 2); rod3(2.6, 0, 4.6, 5, 0, 9, 0.4, "#c9d2e6", METAL); }
}

fn goose3(t: f64) {
    let step = if w.walk { sin(w.foot * 2 * PI) } else { 0.0 };
    let honk = t - w.honk < 0.4;
    push3(w.x, w.y, 0.3, w.yaw, 0.09 * step, 0, 1.25);
    shape3(BALL, -0.6, 0, 5, 9.4, 6.2, 6, "#ffffff"); shape3(BALL, -4.6, 0, 6.2, 4, 3.6, 3, "#ffffff"); shape3(CONE, -6.6, 0, 6.8, 2.6, 2.6, 3, "#ffffff", 0, 0, 0, -1.3);
    for k in 2 { let m = k * 2 - 1.0; let up = if honk { 0.9 } else { 0.0 }; push3(0, m * 2.6, 5.6, 0, m * up); shape3(BALL, -1, m * (0.4 + 2 * up), 0, 7, if honk { 5.0 } else { 1.8 }, if honk { 1.4 } else { 4.0 }, "#eef0f4"); pop3(); let f = m * step; rod3(0, m * 1.5, 3, 0.6 + f, m * 1.5, 0.5, 0.8, "#ff9a2a"); shape3(BLOCK, 1.2 + f, m * 1.5, 0.4, 2.6, 2, 0.5, "#ff9a2a"); }
    let low = if w.beak >= 0 { 2.2 } else { 0.0 };
    rod3(3, 0, 6, 4.4, 0, 11.4 - low, 2.2, "#ffffff"); shape3(BALL, 4.8, 0, 12 - low, 3.6, 3, 3, "#ffffff");
    for k in 2 { shape3(BALL, 5.4, k * 2.4 - 1.2, 12.6 - low, 0.6, 0.6, 0.7, "#22264a"); shape3(CONE, 7.6, 0, 11.8 - low + (k * 2 - 1.0) * (if honk { 0.7 } else { 0.2 }), 1.7, 1.4, 2.8, "#ff9a2a", 0, 0, 0, PI / 2 + (if honk { 0.3 } else { 0.0 }) * (1 - k * 2.0)); }
    pop3();
    if honk { for k in 3 { let a = w.yaw + (k - 1) * 0.5; shape3(BALL, w.x + 16 * cos(a), w.y + 16 * sin(a), 17, 1.8, 1.8, 1.8, "#ffe27a", NEON); } }
}

export "put-it-back" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let sight = number_control("sight", 26);
    let homes = toggle("homes");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), sight, homes); }
    let t = sim_time();
    scene3(t, 0, 0.92, 1.0, "#a4dcf0", "#eef6dc", 80, 56, 0, 420);
    shape3(BLOCK, 80, 50, -5, 700, 600, 8.4, "#9ccf78", GRAIN);
    for i in 20 { shape3(DRUM, 176 * scenic_seed(i * 3.0) - 8, 10 + 96 * scenic_seed(i * 3.0 + 1), -0.75, 16 + 14 * scenic_seed(i + 5.0), 10 + 8 * scenic_seed(i + 7.0), 0.4, "#92c66e"); }
    // A walled garden with beds, a shed, a path and a pond.
    shape3(DRUM, 142, 92, -0.4, 32, 17, 0.8, "#c9b48c", GRAIN); shape3(DRUM, 142, 92, -0.1, 28, 14, 0.8, "#5fbce0", WAVES);
    for k in 9 { shape3(DRUM, 20 + k * 13.0, 56 + 5 * sin(k * 1.1), -0.4, 11, 8, 0.8, "#e0cc9c", GRAIN); }
    brickwall3(-4, 13, 168, 13, "#d89a7a", "#d08f70", "#e0a686");
    shape3(BLOCK, 24, 20, 9, 26, 15, 19, "#8fb0a0", GRAIN); for k in 2 { shape3(BLOCK, 24, 20 + (k * 2 - 1.0) * 5.0, 21.4, 30, 12, 1.6, "#c9604a", GRAIN, 0, (1 - k * 2.0) * 0.55); } shape3(BLOCK, 24, 28, 6, 7, 1, 12, "#5a7a6c"); shape3(BLOCK, 33, 28, 10, 5, 0.8, 5, "#ffe6a0", NEON);
    for b in 3 { let x = 56 + b * 27.0; shape3(BLOCK, x, 24, 0, 21, 9, 1.8, "#8a5a3c", GRAIN); for k in 6 { let px2 = x - 8 + k * 3.2; if b == 0 { shape3(BALL, px2, 24, 2.4, 3, 4, 3, "#7fcf6a"); } else if b == 1 { rod3(px2, 24, 0, px2, 24, 6, 0.4, "#5f9f4c"); shape3(BALL, px2, 24, 6.4, 2.4, 2.4, 2, ["#ff6f9a", "#ffd24a", "#b98cff"][k % 3]); } else { shape3(CONE, px2, 24, 2, 1.8, 1.8, 3, "#ff9a3d", 0, 0, 0, PI); for j in 3 { rod3(px2, 24, 2.4, px2 + j - 1.0, 24, 5.4, 0.5, "#5fae4c"); } } } }
    leafy3(150, 30, 0, 1.3, 1); leafy3(10, 88, 0, 1.2, 0); pine3(8, 46, 0, 1.0); for k in 8 { shape3(BALL, 24 + k * 12.0, 99, 1.6, 10, 6, 6, "#5fa84c", GRAIN); }
    shape3(BLOCK, 80, 58, 1.4, 17, 11, 0.7, "#ff8a8a"); for k in 8 { shape3(CUBE, 74 + (k % 4) * 4.0, 55.6 + (k / 4) * 5.0, 1.85, 2, 2.5, 0.2, "#ffffff"); }
    for a, i in w.things {
        // The home: a pale outline that lights up when it is empty.
        let gone = away(i);
        ring3(a.hx, a.hy, if i == 4 { 2.0 } else { 0.7 }, 5.4, 0.8, if gone { "#ff7a5a" } else { "#fff6d6" });
        if gone && homes { for k in 5 { let u = (k + (t * 1.2) % 1) / 5; if w.state == 3 && w.job == i { shape3(BALL, a.x + (a.hx - a.x) * u, a.y + (a.hy - a.y) * u, 1.2, 1.4, 1.4, 0.8, "#ff9a6a", NEON); } } }
        push3(a.x, a.y, if w.beak == i { 7.0 } else if w.hands == i { 7.4 } else { 0.7 }, i * 0.4, 0, 0, 1.15); thing3(i); pop3();
    }
    goose3(t);
    var p = Pose {};
    p.stride = if w.gwalk { 1.0 } else { 0.0 }; p.phase = w.gfoot;
    if w.hands >= 0 { p.left = 1; p.right = 1; p.lx = 4; p.rx = 4; p.ly = -1.8; p.ry = 1.8; p.lz = 6.4; p.rz = 6.4; }
    if w.state == 1 { p.right = 1; p.rx = 1.4; p.ry = 2.4; p.rz = 13; p.nod = 0.2; }
    if t - w.chase < 0.3 { p.left = 1; p.right = 1; p.lx = 5; p.rx = 5; p.ly = -2; p.ry = 2; p.lz = 9; p.rz = 9; p.lean = 0.3; }
    push3(w.gx, w.gy, 0.4, w.gyaw, 0, 0, 1.35);
    traveller3(p, "#4a7fc0", "#e8d8b0", "#c9b8a0"); shape3(DRUM, 0, 0, 15.4, 9.4, 9.4, 0.9, "#c9a45c", GRAIN); shape3(BALL, 0, 0, 16.4, 6.2, 6.2, 4, "#c9a45c", GRAIN);
    pop3();
    // A thought over his head.
    if w.state == 1 || w.state == 2 {
        let z = 30 + sin(t * 4);
        for k in 3 { shape3(BALL, w.gx + (k - 1) * 5.0, w.gy, z + (if k == 1 { 1.0 } else { 0.0 }), 9, 5, 9, "#ffffff"); }
        push3(w.gx, w.gy + 3.4, z - 2, 0, 0, 0, 0.9); thing3(w.job); pop3();
    }
    finish3();
    var lost = 0;
    for i in MANY { if away(i) { lost += 1; } }
    counter("OUT OF PLACE", lost, 4, 3, 52, "#ffb980");
    counter("PUT BACK", w.fixed_n, 60, 3, 42, "#7df7a8");
    plate(["ON HIS ROUND", "WHERE IS IT", "GOING TO GET IT", "TAKING IT HOME", "HM"][w.state], 106, 3, 50, "#8fe8ff");
}
