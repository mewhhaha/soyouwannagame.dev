namespace submarine_handling_lesson;
import stage;
import kit;
import sideview;
import std;
import math;

var roof_at: f64[50] = [0.0;50];       // the cave as 50 columns: where the roof ends
var ground_at: f64[50] = [0.0;50];     // and where the floor starts
var ready = false;

let LOOP = 11.0;
let THRUST = 105.0;     // acceleration from the propeller, pixels per second squared
let SINK = 70.0;        // what pulls the sub down when buoyancy is not neutral
let VENT_X = 44.0;

// The cave: a ceiling, a floor, a stalactite and a mound that pinch a channel between them.
fn solid_at(x: f64, y: f64) -> bool {
    if x < 3 || x > 156 { return true; }
    let roof = 9 + 7 * sin(x * 0.05 + 1.0) + 3 * sin(x * 0.13 + 0.4);
    var floor_y = 86 - 5 * sin(x * 0.045 + 0.7) - 3 * sin(x * 0.15 + 2.0);
    let m = (x - 83) / 21;
    if abs(m) < 1 { floor_y = min(floor_y, 66 + 18 * m * m); }
    let island = (x - 140) / 16;
    if abs(island) < 1 { floor_y = min(floor_y, 76 + 10 * island * island); }
    var drip = 0.0;
    let d = (x - 83) / 9;
    if abs(d) < 1 { drip = 50 - 4 * d * d; }
    return y < max(roof, drip) || y > floor_y;
}

fn floor_at(x: f64) -> f64 {
    var y = 60.0;
    while y < 98 && !solid_at(x, y) { y += 1; }
    return y;
}

// Water speed at a point. A vent blows up from the floor, a channel runs between the rocks.
fn current(x: f64, y: f64, on: bool) -> f64, f64 {
    if !on { return 0.0, 0.0; }
    var cx = 0.0;
    var cy = 0.0;
    let v = (x - VENT_X) / 9;
    if abs(v) < 1 && y > 18 {
        let fade = clamp((y - 18) / 14, 0.0, 1.0);
        cy = -42 * (1 - v * v) * fade;
    }
    let u = (y - 58) / 11;
    if abs(u) < 1 && x > 60 && x < 112 {
        let ends = min(1.0, min((x - 60) / 10, (112 - x) / 10));
        cx = 46 * (1 - u * u) * ends;
    }
    return cx, cy;
}

struct Bit { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, kind: f64 = 0 }

struct Pearl { x: f64, y: f64, big: bool }
let PEARLS = [Pearl { 28, 68, false }, Pearl { 44, 28, false }, Pearl { 124, 58, false }, Pearl { 146, 44, true }];
// The autopilot's route: down to the first pearl, up the vent, through the channel, out the far side.
let ROUTE = [
    Pearl { 28, 68, false }, Pearl { 42, 70, false }, Pearl { 44, 28, false }, Pearl { 58, 44, false },
    Pearl { 66, 58, false }, Pearl { 124, 58, false }, Pearl { 146, 44, false },
];

struct Sub {
    x: f64 = 14, y: f64 = 52, vx: f64 = 0, vy: f64 = 0,
    pitch: f64 = 0, turn: f64 = 1, thrust: f64 = 0, spin: f64 = 0,
}
struct World {
    sub: Sub = Sub {},
    got: bool[4] = [false;4],
    stop: i64 = 0,           // which waypoint the autopilot is flying to
    seed: i64 = 7,
    spawn_vent: f64 = 0, spawn_channel: f64 = 0, spawn_bubble: f64 = 0,
    hold: f64 = 0,           // how long since the last pearl, to start the level over
}
var s = World {};
var bits: Bit[96] = [Bit {}; 96];
var snow: Bit[44] = [Bit {}; 44];

fn rnd() -> f64 {
    s.seed = (s.seed * 1103515245 + 12345) % 2147483648;
    return (s.seed / 65536 % 32768) / 32768.0;
}

fn restart() {
    s = World {};
    for i in 96 { bits[i] = Bit {}; }
    for i in 44 {
        snow[i] = Bit { rnd() * 160, 14 + rnd() * 80, 0, 0, 1, 0 };
    }
}

// Measure the cave once, column by column, from the middle of the open water.
fn measure_cave() {
    for i in 50 {
        let x = clamp(i * 3.2 + 1.6, 4.0, 155.0);
        var y = 58.0;
        while y > 0 && !solid_at(x, y) { y -= 0.5; }
        roof_at[i] = y;
        y = 58;
        while y < 100 && !solid_at(x, y) { y += 0.5; }
        ground_at[i] = y;
    }
    ready = true;
}

fn free_at(x: f64, y: f64) -> bool {
    return !solid_at(x, y);
}

// The hull is a small box. Corners and edge midpoints are enough to find rock.
fn hull_free(x: f64, y: f64) -> bool {
    return free_at(x - 6, y) && free_at(x + 6, y) && free_at(x, y - 3.5) && free_at(x, y + 3.5)
        && free_at(x - 5, y - 3) && free_at(x + 5, y - 3) && free_at(x - 5, y + 3) && free_at(x + 5, y + 3);
}

// Nobody playing: follow the route with a soft proportional steer, slowing near each waypoint.
fn autopilot(drag: f64, neutral: bool) -> Input {
    if s.stop >= 7 { return Input {}; }
    let t = ROUTE[s.stop];
    let ex = t.x - s.sub.x;
    let ey = t.y - s.sub.y;
    if hypot(ex, ey) < 5 && s.stop < 7 { s.stop += 1; }
    let lift = if neutral { 0.0 } else { -SINK / THRUST };
    return Input {
        x: clamp(ex * 0.12 - s.sub.vx * 0.05, -1.0, 1.0),
        y: clamp(ey * 0.12 - s.sub.vy * 0.05 + lift, -1.0, 1.0),
    };
}

fn step(ctrl: Pad, drag: f64, flow: bool, neutral: bool) {
    let b .= s.sub;
    let cx, cy = current(b.x, b.y, flow);

    // 1. Thrust is a force along the stick, and gravity only exists when buoyancy is off.
    var ax = ctrl.x * THRUST;
    var ay = ctrl.y * THRUST;
    if !neutral { ay += SINK; }

    // 2. Drag pushes against the speed relative to the WATER, not relative to the cave.
    //    A little linear drag stops the sub quickly, the speed-squared part sets a soft top speed.
    let rx = b.vx - cx;
    let ry = b.vy - cy;
    let k = drag * (0.8 + 0.03 * hypot(rx, ry));
    ax -= k * rx;
    ay -= k * ry;
    b.vx += ax * STEP;
    b.vy += ay * STEP;

    // Move one axis at a time. Hitting rock kills most of the speed on that axis.
    if hull_free(b.x + b.vx * STEP, b.y) { b.x += b.vx * STEP; } else { b.vx = -b.vx * 0.2; }
    if hull_free(b.x, b.y + b.vy * STEP) { b.y += b.vy * STEP; } else { b.vy = -b.vy * 0.2; }

    // The nose turns towards where the sub is going, a little late.
    let want = clamp(atan2(b.vy, max(abs(b.vx), 14.0)) * 0.8, -0.5, 0.5);
    b.pitch += (want - b.pitch) * min(1.0, 5 * STEP);
    let face = if b.vx > 6 { 1.0 } else if b.vx < -6 { -1.0 } else if ctrl.x > 0 { 1.0 } else if ctrl.x < 0 { -1.0 } else { b.turn };
    b.turn += (face - b.turn) * min(1.0, 12 * STEP);
    b.thrust = hypot(ctrl.x, ctrl.y);
    b.spin += b.thrust * STEP * 40;

    // Bubbles leave the propeller in proportion to thrust.
    s.spawn_bubble += b.thrust * 26 * STEP;
    if s.spawn_bubble >= 1 {
        s.spawn_bubble -= 1;
        let side = if b.turn >= 0 { 1.0 } else { -1.0 };
        add_bit(b.x - side * 9.0, b.y + 0.6, b.vx * 0.3 - side * 11.0 + (rnd() - 0.5) * 8.0, b.vy * 0.3 + (rnd() - 0.5) * 8.0, 1.5, 2);
    }
    // Water that is moving: streaks in the vent and the channel, and drifting specks everywhere.
    if flow {
        s.spawn_vent += 20 * STEP;
        s.spawn_channel += 28 * STEP;
        if s.spawn_vent >= 1 {
            s.spawn_vent -= 1;
            let sx = VENT_X + (rnd() - 0.5) * 14;
            add_bit(sx, floor_at(sx) - 3, 0, 0, 3, 1);
        }
        if s.spawn_channel >= 1 {
            s.spawn_channel -= 1;
            add_bit(62, 49 + rnd() * 18, 0, 0, 3, 1);
        }
    }
    for i in 96 {
        let p .= bits[i];
        if p.life > 0 {
            let wx, wy = current(p.x, p.y, flow);
            if p.kind == 1 {
                // A streak is just a bit of water, so it moves at the water's speed.
                p.vx = wx;
                p.vy = wy;
            } else {
                // A bubble is pulled towards the water's speed and floats up a little.
                p.vx += (wx - p.vx) * 2 * STEP;
                p.vy += (wy - 16 - p.vy) * 2 * STEP;
            }
            p.x += p.vx * STEP;
            p.y += p.vy * STEP;
            p.life -= STEP;
            if p.kind == 1 && (wx == 0 && wy == 0) { p.life = 0; }
            if p.y < 16 || p.x > 158 || p.x < 4 { p.life = 0; }
        }
    }
    for i in 44 {
        let p .= snow[i];
        let wx, wy = current(p.x, p.y, flow);
        p.vx += (wx - 1.5 - p.vx) * 1.5 * STEP;
        p.vy += (wy + 1.2 * sin(sim_time() * 0.7 + i) - p.vy) * 1.5 * STEP;
        p.x += p.vx * STEP;
        p.y += p.vy * STEP;
        if p.x < 0 { p.x += 160; }
        if p.x > 160 { p.x -= 160; }
        if p.y < 14 { p.y += 84; }
        if p.y > 98 { p.y -= 84; }
    }

    // Pearls.
    for i in 4 {
        let q = PEARLS[i];
        if !s.got[i] && hypot(q.x - b.x, q.y - b.y) < 8 { s.got[i] = true; }
    }
    if s.got[3] { s.hold += STEP; }
    if s.hold > 2.0 && playing() { restart(); }
}

fn add_bit(x: f64, y: f64, vx: f64, vy: f64, life: f64, kind: f64) {
    for i in 96 {
        if bits[i].life <= 0 {
            bits[i] = Bit { x, y, vx, vy, life, kind };
            return;
        }
    }
}

// ---- The reef ----

fn reef(t: f64) {
    side3(t, 0.16, "#2fd0e8", "#1a5fc0");
    // Far rocks, paler with distance.
    for i in 9 {
        let x = i * 22.0 - 6;
        shape3(BALL, x, -90 - (i % 2) * 18, 2, 30, 20, 46 + 30 * scenic_seed(i), if i % 2 == 0 { "#3f9ce0" } else { "#3488d4" });
        shape3(BALL, x + 9, -100, 108, 34, 20, 24 + 20 * scenic_seed(i + 9), "#48b4ec");
    }
    for i in 50 {
        let x = i * 3.2 + 1.6;
        let wall = i == 0 || i == 49;
        let top = high(ground_at[i]);
        let low = high(roof_at[i]);
        let c = ["#ff9a8a", "#ff8a9e", "#f7a77c"][(i / 2) % 3];
        if wall { shape3(ROUND, x, -13, 50, 3.6, 30, 108, "#e87a96"); continue; }
        shape3(ROUND, x, -13, top / 2 - 3, 3.7, 30, top + 6, c);
        shape3(ROUND, x, -13, top - 0.4, 4, 31, 2.4, if i % 2 == 0 { "#ffe0a0" } else { "#ffd488" });
        shape3(ROUND, x, -13, (low + 106) / 2, 3.7, 30, 106 - low, if i % 2 == 0 { "#c878e0" } else { "#b56cd8" });
        if i % 3 == 0 { shape3(CONE, x, -4, low - 1.5, 3.4, 3.4, 5, "#e09af0", 0, 0, PI); }
    }
    // Coral along the floor.
    for i in 13 {
        let x = 9 + i * 11.6;
        if abs(x - VENT_X) < 9 { continue; }
        let z = high(floor_at(x));
        let y = -3 - (i * 5 % 9) * 1.0;
        let c = ["#ff4f8a", "#ffb02e", "#8f6bff", "#3fe0c4"][i % 4];
        if i % 2 == 0 {
            for k in 4 {
                let a = (k - 1.5) * 0.5 + 0.06 * sin(t * 2 + i);
                rod3(x, y, z - 0.5, x + sin(a) * 6, y, z + cos(a) * 6, 0.9, c);
                shape3(ROCK, x + sin(a) * 6, y, z + cos(a) * 6, 2.2, 2.2, 2.2, "#fff0e0");
            }
        } else {
            shape3(BALL, x, y, z, 7, 6, 5, c);
            for k in 4 { shape3(ROCK, x - 2.4 + k * 1.6, y + 2, z + 1.4 + (k % 2) * 0.8, 1.2, 1.2, 1.2, "#fff0e0"); }
        }
    }
    // The vent.
    let vz = high(floor_at(VENT_X));
    for k in 3 { shape3(DRUM, VENT_X, -8, vz + k * 1.8, 15 - k * 3, 13 - k * 2, 2.6, if k % 2 == 0 { "#7a5ce0" } else { "#9a7cf4" }); }
    shape3(DRUM, VENT_X, -8, vz + 5.4, 7, 6, 0.6, "#8ff8ff", NEON);
}

fn kelp(x: f64, flow: bool, phase: f64) {
    let base = high(floor_at(x)) - 0.5;
    let len = 15.0;
    let cx, cy = current(x, high(base + 6), flow);
    let lean = cx * 0.22 + 1.4 * sin(sim_time() * 1.4 + phase);
    var px = x;
    var pz = base;
    for i in 6 {
        let f = (i + 1) / 6.0;
        let nx = x + lean * f * f * len / 8.0 + cy * 0.04 * sin(sim_time() * 9.0 + phase + i);
        let nz = base + len * f;
        rod3(px, -5, pz, nx, -5, nz, 0.75 - f * 0.3, "#1fae6a");
        let side = if i % 2 == 0 { 1.0 } else { -1.0 };
        shape3(BALL, nx + side * 1.8, -5, nz, 4 - f, 1.4, 1.7, if i % 2 == 0 { "#3fe08a" } else { "#8cf07a" }, 0, 0, 0, -side * 0.5);
        px = nx;
        pz = nz;
    }
}

fn little_fish(t: f64) {
    for i in 9 {
        let u = t * (0.35 + 0.08 * (i % 3)) + i * 0.24;
        let x = 122 + 20 * sin(u) + (i % 3) * 5;
        let z = 66 + 5 * sin(u * 1.7 + i) - (i / 3) * 4;
        let dir = if cos(u) > 0 { 1.0 } else { -1.0 };
        push3(x, -20 - (i % 3) * 5.0, z, if dir > 0 { 0.2 } else { PI - 0.2 }, 0, 0, 0.8);
        let c = ["#ffd23c", "#ff7a4a", "#ffffff"][i % 3];
        shape3(BALL, 0, 0, 0, 5, 1.8, 3.4, c);
        shape3(CONE, -3.2, 0, 0, 3, 1, 3, c, 0, 0.5 * sin(t * 14 + i), 0, PI / 2);
        shape3(ROCK, 1.5, dir * 0.9, 0.4, 0.8, 0.5, 0.9, "#24184a");
        pop3();
    }
}

// The submarine: a yellow hull, a glass dome with the captain inside, a propeller and a lamp.
fn submarine(b: Sub) {
    // It swings its nose past the camera when it turns round.
    let half = (1 - b.turn) / 2;
    push3(b.x, -2, high(b.y), mix_value(0.3, PI - 0.3, half), 0, b.pitch, 0.92);
    shape3(BALL, 0, 0, 0, 17, 8.6, 8.4, "#ffd21f");
    shape3(BALL, 0, 0, -1.6, 15, 8.4, 6, "#ff9a2e");
    shape3(DRUM, 0, 0, 0, 8.9, 8.9, 1.4, "#ffffff", 0, 0, 0, PI / 2);
    for k in 2 {
        let s = k * 2 - 1.0;
        for n in 2 {
            shape3(DRUM, -3.4 + n * 6, s * 3.7, 0.6, 3.4, 3.4, 1.2, "#ff5f5c", METAL, 0, PI / 2);
            shape3(DRUM, -3.4 + n * 6, s * 4, 0.6, 2.3, 2.3, 1.2, "#a8f4ff", METAL, 0, PI / 2);
        }
        shape3(ROUND, -5, s * 4, -0.6, 4, 3, 1, "#ff5f5c");
    }
    // The captain, half out of the hatch.
    shape3(DRUM, 0.6, 0, 4.4, 6.4, 6.4, 2, "#ff5f5c", METAL);
    push3(0.8, 0, 6.8, 0.5);
    shape3(BALL, 0, 0, 0, 4.6, 4.8, 4.8, "#8ff07a");
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 1, s * 1.3, 2.1, 1.9, 1.9, 2, "#8ff07a");
        shape3(BALL, 1.8, s * 1.3, 2.2, 0.9, 1.3, 1.4, "#ffffff");
        shape3(BALL, 2.2, s * 1.3, 2.2, 0.4, 0.7, 0.8, "#24184a");
    }
    shape3(DRUM, -0.6, 0, 3.3, 3.4, 3.4, 1, "#ffffff");
    pop3();
    rod3(-3, 0, 3.6, -3, 0, 7.6, 0.6, "#ff5f5c", METAL);
    rod3(-3, 0, 7.6, -1.4, 0, 7.6, 0.6, "#ff5f5c", METAL);
    // Propeller.
    rod3(-8, 0, 0, -10, 0, 0, 0.8, "#ffffff", METAL);
    push3(-10.2, 0, 0, 0, b.spin);
    for k in 3 { shape3(BALL, 0, 1.7 * cos(k * 2.094), 1.7 * sin(k * 2.094), 0.8, 3.2, 1.6, "#ff5f5c", 0, 0, k * 2.094); }
    pop3();
    shape3(ROUND, -7, 0, 3, 3, 0.9, 4.4, "#ff9a2e", 0, 0, 0, -0.4);
    // Lamp.
    shape3(BALL, 8, 0, -0.4, 2.6, 3, 3, "#fffbe0", NEON);
    pop3();
}

export "submarine-handling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drag = number_control("drag", 1.0);
    let flow = toggle("current");
    let neutral = toggle("neutral");
    if !ready { measure_cave(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        let c = tick(autopilot(drag, neutral));
        step(c, drag, flow, neutral);
    }

    let t = sim_time();
    reef(t);
    let stalks = [20.0, 35, 57, 75, 83, 91, 116, 128];
    for i in 8 { kelp(stalks[i], flow, i * 1.3); }
    little_fish(t);

    // Specks drift with the water. A speck in moving water stretches into a streak.
    for i in 44 {
        let p = snow[i];
        if free_at(p.x, p.y) {
            rod3(p.x, -4, high(p.y), p.x - p.vx * 0.1 - 0.5, -4, high(p.y - p.vy * 0.1), 0.3, "#c8fbff", NEON);
        }
    }
    for i in 96 {
        let p = bits[i];
        if p.life <= 0 || !free_at(p.x, p.y) { continue; }
        if p.kind == 1 {
            rod3(p.x, -3, high(p.y), p.x - p.vx * 0.2 - 0.1, -3, high(p.y - p.vy * 0.2), 0.42 * min(1.0, p.life), "#a8fbff", NEON);
        } else {
            let d = 1 + p.life * 1.1;
            shape3(ROCK, p.x, 1, high(p.y), d, d, d, "#d8fcff", METAL);
        }
    }

    // Pearls, each with a ring of sparks.
    for i in 4 {
        let q = PEARLS[i];
        if s.got[i] { continue; }
        let r = if q.big { 7.0 } else { 5.0 };
        let z = high(q.y) + 0.8 * sin(t * 3 + i);
        shape3(BALL, q.x, -3, z, r, r, r, "#fff6fc", METAL);
        for k in 8 {
            let a = k * PI / 4 + t * 1.6;
            shape3(GEM, q.x + (r * 0.5 + 2.2) * cos(a), -3, z + (r * 0.5 + 2.2) * sin(a), 1.2, 1.2, 1.2, if k % 2 == 0 { "#ffe27a" } else { "#ff9fe0" }, NEON);
        }
    }
    submarine(s.sub);
    finish_side3();

    // Light falling through the water.
    additive(true);
    for i in 6 {
        let x = 8 + i * 28.0 + sin(t * 0.75 + i * 1.4) * 5.0;
        opacity(0.07 + 0.04 * sin(t * 1.3 + i * 2.1));
        quad(x, 0, x + 9, 0, x + 34, 100, x + 14, 100, "#c8fff4");
    }
    additive(false);
    opacity(1);

    round_rect(3, 3, 53, 9.4, 3, "rgba(24,30,110,0.92)");
    label("PEARLS", 7, 5.6, "#c8e8ff", 4.4);
    for i in 4 { ell(33 + i * 5.6, 7.7, 1.9, 1.9, if s.got[i] { "#fff0fa" } else { "#4a5cb8" }); }
    if !neutral {
        round_rect(59, 3, 38, 9.4, 3, "rgba(150,24,60,0.94)");
        label("SINKING", 78, 5.6, "#ffffff", 4.4, 1);
    }
}
