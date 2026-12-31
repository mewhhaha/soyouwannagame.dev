namespace after_touch_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The ball leaves the foot straight. For a moment after that the stick still pushes it sideways,
// so the player steers a ball that is already gone.

let LOOP = 24.0;
let ROUND_TIME = 5.6;
let GOAL_Y = 17.0;
let GOAL_W = 21.0;       // half the goal

struct World {
    x: f64 = 80, y: f64 = 80, vx: f64 = 0, vy: f64 = 0, z: f64 = 0, vz: f64 = 0, kicked: f64 = -9, begun: f64 = 0, set: i64 = 0,
    keeper: f64 = 80, guess: f64 = 80, goals: i64 = 0, shots: i64 = 0, end: i64 = 0, ended: f64 = -9, straight: f64 = 80, many: i64 = 0, tx: f64[40] = [0; 40], ty: f64[40] = [0; 40], tz: f64[40] = [0; 40], aim: f64 = 0,
}
var w = World {};
let SPOTS = [80.0, 104.0, 58.0, 84.0];

fn place(set: i64) {
    let g = w.goals; let s = w.shots;
    let x = SPOTS[set % 4];
    w = World { x: x, begun: sim_time(), set: set, goals: g, shots: s, .. };
}
fn wall_x() -> f64 { return SPOTS[w.set % 4] + (80 - SPOTS[w.set % 4]) * 0.46; }

fn step(ctrl: Pad, window: f64, bend: f64) {
    let now = sim_time();
    let since = now - w.kicked;
    if w.kicked < 0 {
        w.aim += (ctrl.x * 0.62 - w.aim) * 9 * STEP;
        w.keeper += (80 - w.keeper) * 4 * STEP;
        if (ctrl.action_pressed || ctrl.jump_pressed) && now - w.begun > 0.4 {
            w.kicked = now; w.shots += 1;
            let to = atan2(80 - w.x, w.y - GOAL_Y) + w.aim;
            w.vx = 62 * sin(to); w.vy = -62 * cos(to); w.vz = 11;
            // The keeper believes the first straight line.
            w.straight = w.x + tan(to) * (w.y - GOAL_Y);
            w.guess = clamp(w.straight, 80 - GOAL_W + 4, 80 + GOAL_W - 4);
        }
        return;
    }
    if w.end == 0 {
        // After-touch: strong right after the kick, gone when the window closes.
        if since < window { w.vx += ctrl.x * bend * (1 - since / window) * STEP; }
        let old = w.y;
        w.x += w.vx * STEP; w.y += w.vy * STEP;
        w.z = max(0.0, w.z + w.vz * STEP); w.vz -= 17 * STEP;
        if w.many < 40 && since > w.many * 0.03 { w.tx[w.many] = w.x; w.ty[w.many] = w.y; w.tz[w.many] = w.z; w.many += 1; }
        w.keeper += clamp(w.guess - w.keeper, -22 * STEP, 22 * STEP);
        if old > 52 && w.y <= 52 && abs(w.x - wall_x()) < 10.6 { w.end = 1; w.vx = -w.vx * 0.3; w.vy = 18; }
        if w.y <= GOAL_Y + 3 && abs(w.x - w.keeper) < 6 { w.end = 2; w.vx = (w.x - w.keeper) * 4; w.vy = 24; }
        else if w.y <= GOAL_Y {
            if abs(w.x - 80) < GOAL_W { w.end = 3; w.goals += 1; w.vx *= 0.1; w.vy = -10; } else { w.end = 4; }
        }
        if w.end > 0 { w.ended = now; }
    } else {
        w.x += w.vx * STEP; w.y += w.vy * STEP; w.vx *= 0.97; w.vy *= 0.96; w.z = max(0.0, w.z - 20 * STEP);
        if w.end == 3 { w.y = max(w.y, GOAL_Y - 6); }
        if now - w.ended > 1.7 { let n = w.set + 1; place(n); }
    }
}

// Kick wide of the wall, then pull the ball back. The third kick is left alone.
let WAY = [1.0, 1.0, -1.0, -1.0];
fn pilot(t: f64) -> Input {
    let d = WAY[w.set % 4];
    if w.kicked < 0 { let u = t - w.begun; return Input { x: if u > 0.5 { d } else { 0.0 }, action: u > 1.6, .. }; }
    return Input { x: if w.set % 4 == 2 || t - w.kicked < 0.2 { 0.0 } else { -d }, .. };
}

fn player(x: f64, y: f64, yaw: f64, coat: const u8[:], hop: f64, run: f64, arms: f64, t: f64) {
    var p = Pose {};
    p.phase = run; p.stride = if run > 0 { 1.0 } else { 0.0 };
    if arms > 0 { p.left = 1; p.right = 1; p.lx = 1; p.ly = -3.4 - arms; p.lz = 7 + arms * 3; p.rx = 1; p.ry = 3.4 + arms; p.rz = 7 + arms * 3; }
    push3(x, y, 0.4 + hop, yaw, 0, 0, 1.05);
    traveller3(p, coat, "#ffffff", ["#5a3428", "#2b2230", "#c98a3c"][(x as i64) % 3]);
    pop3();
}

export "after-touch" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.9);
    let bend = number_control("bend", 190);
    let line = toggle("line");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; place(0); }
    for i in steps { step(tick(pilot(sim_time())), window, bend); }
    let t = sim_time();
    let since = t - w.kicked;
    scene3(t, 0, 0.84, 1.0, "#7fcdf2", "#dff5e0", 80, 50, 2, 330);
    for i in 14 { shape3(BLOCK, 80, -30 + i * 11.0, -3, 420, 11, 6, if i % 2 == 0 { "#5fb84f" } else { "#6cc65a" }, GRAIN); }
    // Lines of the penalty box and the goal.
    for s in 2 { let x = 80 + (s * 2 - 1) * 42.0; shape3(CUBE, x, 38, 0.1, 0.9, 42, 0.2, "#ffffff"); let u = 80 + (s * 2 - 1) * 27.0; shape3(CUBE, u, 24, 0.1, 0.9, 14, 0.2, "#ffffff"); }
    shape3(CUBE, 80, 59, 0.1, 85, 0.9, 0.2, "#ffffff"); shape3(CUBE, 80, 31, 0.1, 55, 0.9, 0.2, "#ffffff"); shape3(CUBE, 80, GOAL_Y, 0.1, 240, 0.9, 0.2, "#ffffff");
    for s in 2 { let x = 80 + (s * 2 - 1) * (GOAL_W + 1); rod3(x, GOAL_Y, 0, x, GOAL_Y, 15, 1.6, "#ffffff"); rod3(x, GOAL_Y - 9, 0, x, GOAL_Y, 15, 0.6, "#dfe6f2"); }
    rod3(80 - GOAL_W - 1, GOAL_Y, 15, 80 + GOAL_W + 1, GOAL_Y, 15, 1.6, "#ffffff");
    let bulge = if w.end == 3 { 2 * exp(-3 * (t - w.ended)) } else { 0.0 };
    for i in 15 { let x = 80 + (i - 7) * 3.0; let b = bulge * exp(-0.03 * (x - w.x) * (x - w.x)); rod3(x, GOAL_Y - 9 - b, 0, x, GOAL_Y - b, 14.4, 0.3, "#ffffff"); }
    for i in 6 { let u = i / 6.0; rod3(80 - GOAL_W, GOAL_Y - 9 + 9 * u, 14.4 * u, 80 + GOAL_W, GOAL_Y - 9 + 9 * u, 14.4 * u, 0.3, "#ffffff"); }
    // Boards and a crowd that jumps for a goal.
    for i in 8 { shape3(BLOCK, -4 + i * 24.0, 3, 2.6, 23.4, 1.6, 6, ["#ff4b5c", "#3f8bff", "#ffc93c", "#ffffff"][i % 4]); }
    for r in 3 { for i in 26 { let x = -14 + i * 7.6 + (r % 2) * 3.8; let joy = if w.end == 3 { 3 * abs(sin(t * 7 + i * 1.3 + r)) } else { 0.3 * abs(sin(t * 2 + i)) }; let c = ["#ff4b5c", "#ffffff", "#3f8bff", "#ffc93c", "#43c77a"][(i * 7 + r * 3) % 5]; shape3(BALL, x, -5 - r * 6, 6 + r * 4 + joy, 5.4, 4, 6, c); shape3(BALL, x, -5 - r * 6, 10.6 + r * 4 + joy, 3.6, 3.6, 3.8, if (i + r) % 3 == 0 { "#a8704a" } else { "#ffd9b8" }); } }
    // The wall jumps, the keeper dives where the ball seemed to go.
    let hop = if since > 0.15 && since < 0.75 { 5 * sin((since - 0.15) / 0.6 * PI) } else { 0.0 };
    for k in 3 { player(wall_x() + (k - 1.0) * 6.2, 52, PI / 2, "#3f6fd0", hop * (if k % 2 == 0 { 1.0 } else { 0.8 }), 0, 0, t); }
    push3(w.keeper, GOAL_Y + 2, 0, 0, 0, if w.kicked > 0 { clamp((w.guess - w.keeper) * 0.12, -0.9, 0.9) } else { 0.0 });
    player(0, 0, PI / 2, "#ffc93c", if w.kicked > 0 && abs(w.guess - w.keeper) > 2 { 2.0 } else { 0.0 }, 0, 1.6, t);
    pop3();
    // The kicker runs up from behind.
    let sx = SPOTS[w.set % 4];
    let run = clamp((t - w.begun - 0.9) / 0.7, 0, 1);
    let lean = if w.kicked > 0 { clamp(clock.prev.x, -1, 1) } else { 0.0 };
    push3(sx - 1 - 3 * (1 - run), 86 + 8 * (1 - run) - (if w.kicked > 0 { 2.0 } else { 0.0 }), 0, 0, 0, lean * 0.35);
    player(0, 0, -PI / 2, "#ff3b4e", 0, if run > 0 && w.kicked < 0 { t * 3 } else { 0.0 }, if w.end == 3 { 2.0 } else if w.kicked > 0 { 0.6 } else { 0.0 }, t);
    pop3();
    if line && w.kicked > 0 {
        // Dashes for the straight kick, beads for what the stick made of it.
        for k in 14 { let u = k / 13.0; let y = 80 - (80 - GOAL_Y) * u; shape3(CUBE, SPOTS[w.set % 4] + (w.straight - SPOTS[w.set % 4]) * u, y, 0.4, 1, 2.6, 0.4, "#ffffff", NEON, 0.0 - atan2(w.straight - SPOTS[w.set % 4], y - 0 + 63)); }
        for k in w.many { let hot = k * 0.03 < window; shape3(BALL, w.tx[k], w.ty[k], w.tz[k] + 1.5, 1.7, 1.7, 1.7, if hot { "#ff7a2a" } else { "#ffe27a" }, NEON); }
    }
    if w.kicked < 0 { let to = atan2(80 - w.x, w.y - GOAL_Y) + w.aim; arrow3(w.x + 4 * sin(to), w.y - 4 * cos(to), w.x + 20 * sin(to), w.y - 20 * cos(to), 0.6, 2.4, "#fff6c4"); }
    push3(w.x, w.y, w.z + 1.9, 0, t * 9, 0, 1); shape3(BALL, 0, 0, 0, 3.8, 3.8, 3.8, "#ffffff"); for k in 5 { shape3(BALL, 1.3 * cos(k * 1.26), 1.3 * sin(k * 1.26), 0.7, 1.3, 1.3, 1.3, "#22264a"); } pop3();
    finish3();
    counter("GOALS", w.goals, 4, 3, 32, "#7df7a8");
    counter("SHOTS", w.shots, 40, 3, 32);
    gauge("STEER", if w.kicked > 0 && window > 0 { clamp(1 - since / window, 0, 1) } else { 0.0 }, 116, 3, 40, "#ff9a4d");
    if w.end > 0 { plate(["", "WALL", "SAVED", "GOAL", "WIDE"][w.end], 76, 3, 36, if w.end == 3 { "#7df7a8" } else { "#ff8d98" }); }
}
