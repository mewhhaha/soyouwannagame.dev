namespace submarine_handling_lesson;
import stage;
import kit;
import std;
import math;

var backdrop: u8[64000] = [0;64000];   // water and rock, painted once
var rock: u8[16000] = [0;16000];       // 1 where the cave is solid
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

fn paint_cave() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let inside = solid_at(x, y);
            rock[i] = if inside { 1 } else { 0 };
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if inside {
                // Rock, with a little grain and a lighter rim where it meets the water.
                let grain = 0.5 + 0.5 * sin(x * 0.9 + y * 0.35) * sin(y * 0.7 - x * 0.2);
                r = 36 + 12 * grain;
                g = 40 + 12 * grain;
                b = 62 + 14 * grain;
                if !solid_at(x, y + 1) || !solid_at(x, y - 1) || !solid_at(x - 1, y) || !solid_at(x + 1, y) {
                    r = 86;
                    g = 104;
                    b = 128;
                }
            } else {
                // Water, lighter at the top and darker toward the floor.
                let k = y / 100.0;
                r = 22 - 14 * k;
                g = 84 - 46 * k;
                b = 128 - 52 * k;
            }
            backdrop[i * 4] = r as u8;
            backdrop[i * 4 + 1] = g as u8;
            backdrop[i * 4 + 2] = b as u8;
            backdrop[i * 4 + 3] = 255;
        }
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
        add_bit(b.x - side * 8, b.y + 0.5, b.vx * 0.3 - side * 9 + (rnd() - 0.5) * 8, b.vy * 0.3 + (rnd() - 0.5) * 8, 1.4, 2);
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

fn kelp(x: f64, base: f64, len: f64, flow: bool, phase: f64) {
    // Each stalk leans with the water at its middle, and everything sways a little.
    let cx, cy = current(x, base - len * 0.5, flow);
    let lean = cx * 0.22 + 1.2 * sin(sim_time() * 1.3 + phase);
    var px = x;
    var py = base;
    for i in 6 {
        let f = (i + 1) / 6.0;
        let nx = x + lean * f * f * len / 8 + cy * 0.04 * sin(sim_time() * 9 + phase + i);
        let ny = base - len * f;
        line(px, py, nx, ny, "#2fae7a");
        px = nx;
        py = ny;
    }
    ell(px, py, 1.2, 1.6, "#6be0a4");
}

fn draw_sub(b: Sub) {
    save();
    translate(b.x, b.y);
    scale(b.turn, 1.0);
    rotate(b.pitch);
    // Propeller, fin, hull, tower and porthole.
    ell(-8.5, 0, 0.9, 1.6 + 1.4 * abs(sin(b.spin)), "#d9dff0");
    quad(-7, -1, -9.5, -4.5, -8, -4.5, -5, -1, "#e0a92a");
    ell(0, 0, 7.5, 3.6, SUN);
    rect(-2, -6, 5, 3, "#e0a92a");
    rect(-1, -7, 2.5, 1.5, "#e0a92a");
    ell(3.2, -0.4, 1.4, 1.4, "#1d3b66");
    ell(2.8, -0.8, 0.5, 0.5, "#9fd8ff");
    restore();
}

export "submarine-handling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let drag = number_control("drag", 1.0);
    let flow = toggle("current");
    let neutral = toggle("neutral");
    if !ready { paint_cave(); }
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        let c = tick(autopilot(drag, neutral));
        step(c, drag, flow, neutral);
    }

    pixel_buffer(backdrop[..], 160, 100);

    // Kelp on the floor and on the mound. The ones in the current lean over.
    kelp(20, floor_at(20), 13, flow, 0.0);
    kelp(35, floor_at(35), 12, flow, 1.7);
    kelp(53, floor_at(53), 14, flow, 3.1);
    kelp(75, floor_at(75), 12, flow, 4.2);
    kelp(83, 66, 14, flow, 0.9);
    kelp(91, floor_at(91), 13, flow, 2.5);
    kelp(116, floor_at(116), 15, flow, 5.0);
    kelp(124, floor_at(124), 12, flow, 1.1);

    // Specks in the water, so you can see which way it moves.
    for i in 44 {
        let p = snow[i];
        if free_at(p.x, p.y) {
            opacity(0.5);
            line(p.x, p.y, p.x - p.vx * 0.1, p.y - p.vy * 0.1, "#cfeeff");
            opacity(1);
        }
    }
    for i in 96 {
        let p = bits[i];
        if p.life > 0 && free_at(p.x, p.y) {
            if p.kind == 1 {
                opacity(0.7 * min(1.0, p.life));
                line(p.x, p.y, p.x - p.vx * 0.16, p.y - p.vy * 0.16, "#e8f8ff");
            } else {
                opacity(0.8 * min(1.0, p.life * 2));
                ring(p.x, p.y, 0.8 + p.life * 0.5, "#cfeeff");
            }
            opacity(1);
        }
    }

    // Pearls to collect.
    for i in 4 {
        let q = PEARLS[i];
        if !s.got[i] {
            let pulse = 1 + 0.2 * sin(sim_time() * 4 + i);
            glow(q.x, q.y, (if q.big { 11.0 } else { 7.0 }) * pulse, 120, 255, 220);
            ell(q.x, q.y, if q.big { 3.0 } else { 2.0 }, if q.big { 3.0 } else { 2.0 }, "#eafff8");
        }
    }

    draw_sub(s.sub);

    // How far along: one pip per pearl.
    for i in 4 {
        rect(5 + i * 5, 4, 3, 3, if s.got[i] { MINT } else { "#2a3355" });
    }
}
