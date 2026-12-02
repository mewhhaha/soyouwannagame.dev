namespace time_moves_when_you_move_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 55.0;        // player speed in pixels per real second
let SHOT = 60.0;       // bullet speed in pixels per second of game time
let SLOWEST = 0.08;    // the world never quite stops
let REACH = 9.0;       // touch a gunman from this close to shatter him

struct Box { x: f64, y: f64, w: f64, h: f64 }
let COVER = [Box { 48, 30, 14, 24 }, Box { 92, 60, 26, 10 }, Box { 104, 22, 10, 12 }];
struct Gunman { x: f64, y: f64, phase: f64, every: f64 }
let GUNMEN = [Gunman { 146, 18, 1.41, 1.5 }, Gunman { 34, 7, 0.37, 1.0 }, Gunman { 152, 84, 0.54, 1.2 }];

struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, live: bool = false }
struct Shard { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, turn: f64 = 0 }
struct World {
    x: f64 = 20, y: f64 = 80, travel: f64 = -0.6,
    clock: f64 = 0, scale: f64 = SLOWEST,
    bullets: Bullet[24] = [Bullet {}; 24], shots: i64 = 0,
    fired: i64[3] = [0; 3], flared: f64[3] = [-9; 3], alive: bool[3] = [true; 3],
    shards: Shard[10] = [Shard {}; 10], broke: f64 = -1,
    hits: i64 = 0, flash: f64 = 9, cleared: f64 = 0,
}
var w = World {};
var body = CourierTurn {};

// The trick: every object in the world advances by this fraction of the real time step.
// Standing still leaves a sliver of time, so bullets crawl instead of freezing.
fn time_scale(speed: f64, on: bool) -> f64 {
    return if on { max(SLOWEST, speed / RUN) } else { 1.0 };
}

fn blocked(x: f64, y: f64, margin: f64) -> bool {
    for c in COVER {
        if x > c.x - margin && x < c.x + c.w + margin && y > c.y - margin && y < c.y + c.h + margin { return true; }
    }
    return x < 4 || x > 156 || y < 4 || y > 96;
}

// The replay is a fixed list of keypresses: stand still to read the room, then a short dash
// toward the next point. It presses exactly the same keys with the effect on or off.
struct Dash { from: f64, to: f64, x: f64, y: f64 }
let ROUTE = [Dash { 0.84, 1.32, 81, 60 }, Dash { 1.93, 2.47, 81, 60 }, Dash { 3.01, 3.25, 81, 60 },
             Dash { 3.69, 4.25, 112, 50 }, Dash { 4.61, 4.7, 112, 50 }, Dash { 5.06, 5.62, 146, 18 },
             Dash { 6.08, 6.43, 146, 18 }];

fn pilot() -> Input {
    let t = sim_time();
    for d in ROUTE {
        let gap = hypot(d.x - w.x, d.y - w.y);
        if t >= d.from && t < d.to && gap > 1 && w.alive[0] { return Input { x: (d.x - w.x) / gap, y: (d.y - w.y) / gap }; }
    }
    return Input {};
}

fn step(ctrl: Pad, on: bool) {
    let push = min(1.0, hypot(ctrl.x, ctrl.y));
    // The player always moves in real time.
    if push > 0.05 {
        w.travel = atan2(ctrl.y, ctrl.x);
        let nx = w.x + cos(w.travel) * push * RUN * STEP;
        let ny = w.y + sin(w.travel) * push * RUN * STEP;
        if !blocked(nx, w.y, 3) { w.x = nx; }
        if !blocked(w.x, ny, 3) { w.y = ny; }
    }
    w.scale = time_scale(push * RUN, on);
    let dt = STEP * w.scale;
    w.clock += dt;
    w.flash += STEP;
    for g, k in GUNMEN {
        let due = floor((w.clock + g.phase) / g.every) as i64;
        if w.alive[k] && due > w.fired[k] {
            w.fired[k] = due;
            w.flared[k] = w.clock;
            let a = atan2(w.y - g.y, w.x - g.x);
            w.bullets[w.shots % 24] = Bullet { g.x + cos(a) * 6, g.y + sin(a) * 6, cos(a) * SHOT, sin(a) * SHOT, 0, true };
            w.shots += 1;
        }
        if w.alive[k] && hypot(w.x - g.x, w.y - g.y) < REACH {
            w.alive[k] = false;
            w.broke = w.clock;
            for &s, i in w.shards {
                let a = i * 2.4 + w.travel;
                s = Shard { g.x, g.y, cos(a) * (18 + i * 3), sin(a) * (18 + i * 3), i * 1.7 };
            }
        }
    }
    for &b in w.bullets {
        if !b.live { continue; }
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.age += dt;
        if blocked(b.x, b.y, 0) { b.live = false; }
        if hypot(b.x - w.x, b.y - w.y) < 4 {
            b.live = false;
            w.hits += 1;
            w.flash = 0;
        }
    }
    for &s in w.shards {
        s.x += s.vx * dt;
        s.y += s.vy * dt;
        s.vx *= 1 - 2.5 * dt;
        s.vy *= 1 - 2.5 * dt;
    }
    // Someone playing who clears the room gets a fresh one after a moment.
    if !w.alive[0] && !w.alive[1] && !w.alive[2] { w.cleared += STEP; }
    if w.cleared > 2 { w = World {}; }
}

// A red glass gunman seen from above, arms out, pistol on the player.
fn gunman(g: Gunman, k: i64) {
    save();
    translate(g.x, g.y);
    ell(1.5, 1.5, 3.6, 5, "#d3d6de");
    rotate(atan2(w.y - g.y, w.x - g.x));
    if w.clock - w.flared[k] < 0.06 { ell(11, 0, 2.5, 1.6, "#ffd447"); }
    quad(0, -4, 6, -0.6, 6, 0.6, 0, 4, "#b51a26");
    rect(5, -0.6, 4.5, 1.2, "#202026");
    ell(0, 0, 2.6, 4.8, "#e3323b");
    quad(-2.4, -1, 0, -4.8, 2.4, -1, 0, 0, "#ff6d5e");
    ell(0.4, 0, 2.2, 2.2, "#c8202c");
    ell(-0.2, -0.6, 1.1, 1.1, "#ff7a6b");
    restore();
}

export "time-moves-when-you-move" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("on");
    let steps, reset = advance(time, dt, 8.0);
    if reset { w = World {}; }
    for i in steps {
        let replay = if playing() { Input {} } else { pilot() };
        step(tick(replay), on);
    }

    // A white room: pale floor, white blocks of cover with soft grey shadows.
    rect(0, 0, W, H, "#eceef2");
    for i in 16 { rect(i * 10, 0, 0.5, H, "#e0e3e9"); }
    for i in 10 { rect(0, i * 10, W, 0.5, "#e0e3e9"); }
    for c in COVER { rect(c.x + 3, c.y + 3, c.w, c.h, "#cdd1da"); }
    for c in COVER { rect(c.x, c.y, c.w, c.h, "#ffffff"); dash_box(c.x, c.y, c.w, c.h, "#d6d9e0", 99); }

    // Pale trails cover the last second of game time, so a crawling bullet leaves a short one.
    for b in w.bullets {
        if !b.live { continue; }
        let back = min(b.age, 1.0);
        let side = 1.1 / SHOT;
        opacity(0.3);
        quad(b.x - b.vx * back, b.y - b.vy * back, b.x - b.vy * side, b.y + b.vx * side,
             b.x + b.vy * side, b.y - b.vx * side, b.x - b.vx * back, b.y - b.vy * back, "#ff5c5c");
        opacity(1);
    }
    for g, k in GUNMEN { if w.alive[k] { gunman(g, k); } }
    for s in w.shards {
        if w.broke < 0 { break; }
        save();
        translate(s.x, s.y);
        rotate(s.turn + (w.clock - w.broke) * 3);
        quad(-2, -1, 1.5, -1.5, 2, 1, -1, 1.5, "#e8333a");
        restore();
    }
    steer_courier(body, sim_time(), w.x, w.y, w.travel, w.travel, w.travel);
    draw_steering_courier(body);
    for b in w.bullets {
        if b.live { ell(b.x, b.y, 1.3, 1.3, "#d8142a"); }
    }

    // How fast the world runs right now: a cold rim while time is nearly still, and a bar.
    for k in 6 {
        opacity(0.1 * (1 - w.scale));
        rect(k, k, W - 2 * k, 1, "#7f9cff");
        rect(k, H - k - 1, W - 2 * k, 1, "#7f9cff");
        rect(k, k + 1, 1, H - 2 * k - 2, "#7f9cff");
        rect(W - k - 1, k + 1, 1, H - 2 * k - 2, "#7f9cff");
    }
    opacity(1);
    rect(4, 94, 30, 2, "#d6d9e0");
    rect(4, 94, 30 * w.scale, 2, "#e8333a");
    for i in min(w.hits, 10) { rect(156 - i * 4, 4, 3, 3, "#d8142a"); }
    if w.flash < 0.3 {
        opacity(0.4 * (1 - w.flash / 0.3));
        rect(0, 0, W, H, "#ff2a2a");
        opacity(1);
        ring(w.x, w.y, 4 + w.flash * 40, "#d8142a");
    }
}
