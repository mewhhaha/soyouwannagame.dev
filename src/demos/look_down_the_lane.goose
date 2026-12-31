namespace look_down_the_lane_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Five lanes turn one big battle into five small ones. Each lane is a short queue, and a plant only
// has to ask one question: is anybody in my lane, ahead of me?

let LOOP = 28.0;
let COLS = 9;
let ROWS = 5;
let SX = 14.6;
let SY = 15.6;
let EVERY = 1.3;

struct Slime { x: f64 = -99, lane: i64 = 0, life: i64 = 0, big: bool = false, hurt: f64 = -9, bite: f64 = 0 }
struct Pea { x: f64 = -99, lane: i64 = 0 }
struct World {
    plant: f64[45] = [-1.0; 45], life: f64[45] = [0.0; 45], slimes: Slime[24] = [Slime {}; 24], peas: Pea[60] = [Pea {}; 60],
    sent: i64 = 0, next: i64 = 0, cx: i64 = 2, cy: i64 = 2, shots: i64 = 0, wasted: i64 = 0, popped: i64 = 0, home: f64 = -9, hx: f64 = 0, hy: f64 = 0, gone: i64 = 0,
}
var w = World {};

fn lane_y(r: f64) -> f64 { return 54 + (r - 2) * SY; }
fn col_x(c: f64) -> f64 { return 22 + c * SX; }

// The first slime in a lane: the one furthest to the left, but still ahead of x.
fn front_of(lane: i64, x: f64) -> i64 {
    var best = -1;
    for s, i in w.slimes { if s.life > 0 && s.lane == lane && s.x > x && s.x < 156 && (best < 0 || s.x < w.slimes[best].x) { best = i; } }
    return best;
}

fn start() {
    w = World {};
    for r in ROWS { w.plant[r * COLS] = 0.2 * r; w.life[r * COLS] = 3; }
}

fn step(ctrl: Pad, was: Input, waits: bool) {
    let now = sim_time();
    if ctrl.x != 0 && was.x != ctrl.x { w.cx = clamp(w.cx + ctrl.x as i64, 0, COLS - 1); }
    if ctrl.y != 0 && was.y != ctrl.y { w.cy = clamp(w.cy + ctrl.y as i64, 0, ROWS - 1); }
    let at = w.cy * COLS + w.cx;
    if (ctrl.action_pressed || ctrl.jump_pressed) && w.plant[at] < 0 { w.plant[at] = 0.4; w.life[at] = 3; }
    // Who comes when, and in which lane.
    let lanes = [2, 0, 3, 2, 4, 1, 2, 3, 0, 4, 2, 1, 3, 2, 0, 4, 1, 2, 3, 0, 2, 4, 1, 3];
    if w.sent < 24 && now > 1.5 + w.sent * 1.25 {
        let big = w.sent % 5 == 4;
        w.slimes[w.sent] = Slime { x: 166, lane: lanes[w.sent], life: if big { 9 } else { 4 }, big: big, .. };
        w.sent += 1;
    }
    for i in 45 {
        if w.plant[i] < 0 { continue; }
        w.plant[i] -= STEP;
        if w.plant[i] > 0 { continue; }
        w.plant[i] = 0;
        let x = col_x(i % COLS);
        // Fire only when the lane has somebody in it. Otherwise look again soon.
        let any = front_of(i / COLS, x) >= 0;
        if waits && !any { continue; }
        w.plant[i] = EVERY;
        w.peas[w.next] = Pea { x + 5, i / COLS };
        w.next = (w.next + 1) % 60;
        w.shots += 1;
        if !any { w.wasted += 1; }
    }
    for &p in w.peas {
        if p.x < -9 { continue; }
        p.x += 62 * STEP;
        if p.x > 164 { p.x = -99; continue; }
        let f = front_of(p.lane, p.x - 5);
        if f >= 0 && w.slimes[f].x - p.x < 4 {
            w.slimes[f].life -= 1; w.slimes[f].hurt = now; p.x = -99;
            if w.slimes[f].life == 0 { w.popped += 1; }
        }
    }
    for &s in w.slimes {
        if s.life <= 0 { continue; }
        // Stop and chew when a plant is right ahead.
        let c = floor((s.x - 6 - col_x(-0.5)) / SX) as i64;
        let here = s.lane * COLS + c;
        if c >= 0 && c < COLS && w.plant[here] >= 0 && s.x - col_x(c) < 9 {
            s.bite += STEP;
            w.life[here] -= STEP;
            if w.life[here] <= 0 { w.plant[here] = -1; }
            continue;
        }
        s.x -= (if s.big { 5.0 } else { 7.0 }) * STEP;
        if s.x < 6 { s.life = 0; w.home = now; w.gone += 1; }
    }
}

// The replay plants where the lanes are fullest.
let PLANT = [[2.6, 1, 2], [4.4, 1, 3], [6.4, 1, 0], [8.4, 2, 2], [11.0, 1, 4], [13.0, 1, 1], [15.0, 2, 3], [18.0, 2, 0], [20.5, 3, 2], [23.0, 2, 4]];
fn pilot(t: f64) -> Input {
    for p in PLANT {
        if t > p[0] - 1.6 && t < p[0] {
            // One tile per tap, so press on every other tick.
            let tap = floor(t * 9) as i64 % 2 == 0;
            if !tap { return Input {}; }
            if w.cx != p[1] as i64 { return Input { x: clamp(p[1] - w.cx, -1.0, 1.0) }; }
            if w.cy != p[2] as i64 { return Input { y: clamp(p[2] - w.cy, -1.0, 1.0) }; }
            return Input {};
        }
        if t >= p[0] && t < p[0] + 0.1 { return Input { action: true }; }
    }
    return Input {};
}

fn flower(x: f64, y: f64, t: f64, seed: f64, load: f64, life: f64) {
    let sway = 0.5 * sin(t * 2.4 + seed);
    let kick = clamp((load - EVERY + 0.16) / 0.16, 0.0, 1.0);
    push3(x, y, 0.4, 0, 0, 0, 0.72 + 0.09 * life);
    for k in 4 { shape3(BALL, 3.4 * cos(k * 1.57 + 0.6), 3.4 * sin(k * 1.57 + 0.6), 1, 5.6, 2.8, 1.2, "#3f9a45", 0, k * 1.57 + 0.6); }
    rod3(0, 0, 0, sway - 0.4, 0, 8, 0.8, "#57b04a");
    push3(sway - 1.5 * kick, 0, 11, 0, 0, 0.1 * sway);
    for k in 8 { let a = k * PI / 4; shape3(BALL, -1.6, 4.6 * cos(a), 4.6 * sin(a), 1.8, 4, 4, if k % 2 == 0 { "#ff8fc0" } else { "#ffb3d6" }); }
    shape3(BALL, 0, 0, 0, 8, 8, 8, "#ffd447");
    shape3(DRUM, 4.4 - kick, 0, -0.4, 4.4, 4.4, 4 + kick, "#ffbf2e", 0, 0, 0, PI / 2);
    shape3(DRUM, 6.6 - kick * 1.4, 0, -0.4, 3, 3, 0.4, "#7a4a1f", 0, 0, 0, PI / 2);
    for s in 2 { shape3(BALL, 2.4, s * 4 - 2.0, 2.2, 1.6, 1.2, 1.9, "#1d2340"); }
    pop3();
    pop3();
}

export "look-down-the-lane" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let waits = toggle("waits");
    let shown = toggle("fronts");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, waits); }
    let t = sim_time();
    scene3(t, 0, 0.95, 1.0, "#8fd6f0", "#dff3d0", 80, 54, 0, 420);
    meadow3(t, 71);
    woods3(6, 2);
    for i in 45 {
        let c = i % COLS;
        let r = i / COLS;
        let busy = shown && front_of(r, 0) >= 0;
        shape3(BLOCK, col_x(c), lane_y(r), 0, SX, SY - 1.2, 0.9, if busy { if c % 2 == 0 { "#a8e06a" } else { "#9bd65f" } } else if c % 2 == 0 { "#74bb52" } else { "#6bb14b" }, GRAIN);
    }
    // The house they want to reach.
    lodge3(2, 34, 0, 1.3, "#e2574c");
    for r in ROWS { shape3(BLOCK, 11, lane_y(r), 3, 1.2, 1.6, 6, "#fff3e0"); shape3(BLOCK, 11, lane_y(r) - SY / 2, 3.6, 0.8, SY, 1.4, "#fff3e0"); }
    for i in 45 { if w.plant[i] >= 0 { flower(col_x(i % COLS), lane_y(i / COLS), t, i, w.plant[i], w.life[i]); } }
    for p in w.peas { if p.x > 0 { shape3(BALL, p.x, lane_y(p.lane), 7.6, 3.2, 3.2, 3.2, "#fff08a", NEON); } }
    for r in ROWS {
        // A thread from the plant at the back to the first slime in the lane.
        let f = front_of(r, 0);
        if f < 0 || !shown { continue; }
        let s = w.slimes[f];
        ring3(s.x, lane_y(r), 0.9, 8, 1, "#ffffff");
    }
    for s, i in w.slimes {
        let since = t - s.hurt;
        if s.life <= 0 { if s.hurt > 0 { burst3(s.x, lane_y(s.lane), 5, since / 0.4, 14, if s.big { "#b48cff" } else { "#7be0c0" }, 12); } continue; }
        let hop = abs(sin(s.x * 0.45));
        let hurt = since < 0.1;
        slime3(s.x + (if hurt { 0.8 } else { 0.0 }), lane_y(s.lane), 0.5 + 2.6 * hop, PI, if s.big { 1.55 } else { 1.12 }, 0.28 * (1 - hop), if hurt { "#ffffff" } else if s.big { "#8f63f0" } else { "#37c79c" });
    }
    {
        // The square under the cursor.
        for e in 4 { let a = e * PI / 2; shape3(CUBE, col_x(w.cx) + SX * 0.46 * cos(a), lane_y(w.cy) + SY * 0.44 * sin(a), 1.1, 0.8, if e % 2 == 0 { SY * 0.88 } else { SX * 0.92 }, 0.8, "#fff6c4", NEON, a); }
    }
    if t - w.home < 0.5 { burst3(6, 50, 8, (t - w.home) / 0.5, 24, "#ff5d6c", 16); }
    finish3();
    counter("SEEDS SHOT", w.shots, 4, 3, 48);
    counter("WASTED", w.wasted, 56, 3, 38, if w.wasted > 0 { "#ff8d98" } else { "#7df7a8" });
    counter("GOT IN", w.gone, 98, 3, 32, if w.gone > 0 { "#ff8d98" } else { "#7df7a8" });
}
