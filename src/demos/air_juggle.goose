namespace air_juggle_lesson;
import stage;
import kit;
import std;
import math;

// A launcher throws the enemy up. Every later hit resets its fall with a small upward pop, so
// it hangs in the air while the knight keeps hitting it. Each hit also makes gravity a bit
// stronger, so the pops get lower and the combo runs out on its own.

let RUN = 60.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let LAUNCH = 135.0;      // upward speed of the launcher
let POP = 75.0;          // upward speed of each hit after it
let G0 = 260.0;          // the enemy's gravity before any hit
let FLOOR = 78.0;
let LOOP = 9.0;

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

// One dot on the enemy's path, so you can see each arc get lower.
struct Dot { x: f64 = 0, y: f64 = 0, hit: i64 = 0 }

struct Enemy {
    x: f64 = 92, y: f64 = 78, vx: f64 = 0, vy: f64 = 0,
    down: f64 = 0,         // seconds left lying on the floor
    flash: f64 = 9,        // seconds since the last hit
}

struct World {
    hero: Body = Body { x: 66, y: 78, w: 10, h: 22 },
    foe: Enemy = Enemy {},
    hits: i64 = 0,         // hits in this combo
    cd: f64 = 0,           // the knight's attack cooldown
    swing: f64 = 9,        // seconds since the last swing started
    gap: f64 = 0,          // time to the next path dot
    dots: Dot[160] = [Dot {}; 160],
    count: i64 = 0,
    spark_x: f64 = 0, spark_y: f64 = 0,
    t: f64 = 0,
}
var w = World {};

// Gravity for the enemy right now: a little stronger after every hit.
fn gravity(scaling: f64) -> f64 { return G0 * (1 + scaling * w.hits); }

fn reach(h: Body, e: Enemy) -> bool {
    let near = if h.facing > 0 { e.x > h.x - 2 && e.x < h.x + 34 } else { e.x < h.x + 2 && e.x > h.x - 34 };
    return near && e.y > h.y - 28 && e.y - 22 < h.y + 6;
}

// The knight chases the enemy, launches it from the floor, jumps after it and keeps hitting it.
fn replay() -> Input {
    let h = w.hero;
    let e = w.foe;
    var x = 0.0;
    let target = e.x - 24;
    if h.x < target - 2 { x = 1; } else if h.x > target + 2 { x = -1; }
    let flying = e.y < 70 && w.hits > 0;
    let jump = flying && h.ground;
    let grounded = e.y >= 78 && e.down <= 0 && h.ground;
    let action = w.cd <= 0 && ((grounded && reach(h, e)) || (!h.ground && flying && reach(h, e)));
    return Input { x: x, jump: jump, action: action };
}

fn drop_dot() {
    w.dots[w.count % 160] = Dot { w.foe.x, w.foe.y - 11, w.hits };
    w.count += 1;
}

fn step(ctrl: Pad, pop: bool, scaling: f64) {
    var h .= w.hero;
    var e .= w.foe;
    w.t += STEP;
    w.swing += STEP;
    w.cd = max(0.0, w.cd - STEP);
    e.flash += STEP;

    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    if ctrl.x == 0 && e.x < h.x && h.x - e.x < 40 && !h.ground { h.facing = -1; }

    if ctrl.action_pressed && w.cd <= 0 {
        w.cd = 0.2;
        w.swing = 0;
        let airborne = e.y < FLOOR;
        if reach(h, e) && (airborne || e.down <= 0) {
            if !airborne {
                // The launcher: throw it up and start a new combo.
                e.vy = -LAUNCH;
                w.hits = 1;
                w.count = 0;
            } else {
                w.hits += 1;
                // The pop: a hit in the air replaces its fall with a small upward speed.
                if pop { e.vy = -POP; }
            }
            e.vx = 14 * h.facing;
            e.flash = 0;
            w.spark_x = e.x - 5 * h.facing;
            w.spark_y = e.y - 12;
            // The knight hangs in the air a moment too, to keep up.
            if !h.ground { h.vy = min(h.vy, -30.0); }
        }
    }

    // The enemy: falls with the combo's gravity, lies down when it lands, then gets up.
    if e.y < FLOOR || e.vy < 0 {
        e.vy += gravity(scaling) * STEP;
        e.y += e.vy * STEP;
        e.x += e.vx * STEP;
        e.vx = approach(e.vx, 0.0, 70 * STEP);
        w.gap -= STEP;
        if w.gap <= 0 { drop_dot(); w.gap = 0.03; }
        if e.y >= FLOOR {
            e.y = FLOOR;
            e.vy = 0;
            e.vx = 0;
            e.down = 0.9;
        }
    } else if e.down > 0 {
        e.down -= STEP;
        if e.down <= 0 { w.hits = 0; }
    } else {
        e.x += clamp(92 - e.x, -1.0, 1.0) * 20 * STEP;
    }
    e.x = clamp(e.x, 20.0, 148.0);
}

fn slash(h: Body, age: f64) {
    guard age >= 0 && age < 0.13 else { return; }
    let f = h.facing;
    let sweep = age / 0.13;
    for i in 6 {
        let u0 = i / 6.0;
        let u1 = (i + 1) / 6.0;
        let a0 = -1.3 + 2.4 * mix_value(max(0.0, sweep * 1.6 - 0.6), min(1.0, sweep * 1.6), u0);
        let a1 = -1.3 + 2.4 * mix_value(max(0.0, sweep * 1.6 - 0.6), min(1.0, sweep * 1.6), u1);
        let cx = h.x + 3 * f;
        let cy = h.y - 14;
        quad(cx + cos(a0) * 24 * f, cy + sin(a0) * 18, cx + cos(a1) * 24 * f, cy + sin(a1) * 18,
             cx + cos(a1) * 17 * f, cy + sin(a1) * 13, cx + cos(a0) * 17 * f, cy + sin(a0) * 13,
             if u0 < 0.5 { SKY } else { WHITE });
    }
}

export "air-juggle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pop = toggle("pop");
    let scaling = number_control("scaling", 0.25);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), pop, scaling);
    }

    artwork("cave");
    opacity(0.5);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);
    ledge(0, 78, 160, 22);

    let h = w.hero;
    let e = w.foe;

    // The path so far: each dot is tinted by how many hits had landed when it was left.
    for k in 160 {
        if k < w.count {
            let d = w.dots[k];
            let u = d.hit / 10.0;
            rect(d.x - 0.6, d.y - 0.6, 1.4, 1.4, if u < 0.35 { MINT } else if u < 0.7 { GOLD } else { PINK });
        }
    }

    // The shadow shrinks as the enemy rises, so height reads at a glance.
    let lift = clamp((FLOOR - e.y) / 60.0, 0.0, 1.0);
    opacity(0.45 * (1 - 0.6 * lift));
    ell(e.x, 78, 9 - 4 * lift, 2 - lift, "#000000");
    opacity(0.45);
    ell(h.x, 78, 7, 1.5, "#000000");
    opacity(1);

    let epose = if e.down > 0 { LAND } else if e.y < FLOOR { DESCEND } else { STAND };
    actor(e.x, e.y, epose, 2, "rose", "plain", true);
    if e.flash < 0.08 {
        opacity(1 - e.flash / 0.08);
        actor(e.x, e.y, epose, 2, "white", "plain", true);
        opacity(1);
    }

    let hpose = if w.swing < 0.18 { REACH } else if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    actor(h.x, h.y, hpose, 2, "base", "knight", h.facing < 0);
    slash(h, w.swing);

    // A flash at each contact.
    let sage = e.flash;
    if sage < 0.2 {
        additive(true);
        opacity(0.7 * (1 - sage / 0.2));
        glow(w.spark_x, w.spark_y, 10, 255, 215, 130);
        additive(false);
        opacity(1);
    }

    // Hits so far, one pip each, and the gravity they have built up.
    for i in 12 {
        let c = if i < w.hits { GOLD } else { "#1b2036" };
        rect(112 + i * 4 - 0, 6, 3, 5, c);
    }
    let gmax = G0 * 5;
    rect(112, 14, 47, 2, "#1b2036");
    rect(112, 14, 47 * min(1.0, gravity(scaling) / gmax), 2, if gravity(scaling) > G0 * 3 { PINK } else { MINT });
    signal_jump(clock.prev.jump);
}
