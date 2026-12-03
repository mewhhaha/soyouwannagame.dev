namespace dodge_roll_lesson;
import stage;
import kit;
import std;
import math;

// A dodge roll is three stretches of time: start-up, then invulnerable frames, then recovery.
// An attack hurts only if it is active at a moment the roll is not invulnerable.
// The lane under the floor shows both timelines on the same scale.

let RUN = 48.0;
let GRAVITY = 420.0;
let LOOP = 3.6;
let ENEMY_X = 120.0;
let HOME = 78.0;         // where the knight waits
let STARTUP = 0.10;      // seconds before the invulnerable part begins
let ROLL_SPEED = 80.0;

// The club swing repeats on a rhythm: wind up, one short active moment, recover, wait.
let FIRST = 0.4;
let CYCLE = 1.8;
let WINDUP = 0.55;
let ACTIVE = 0.12;
let RECOVER = 0.5;

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

struct World {
    hero: Body = Body { x: 78, y: 78, w: 10, h: 22 },
    hp: i64 = 3,
    roll: f64 = -1,      // seconds since the roll began, or -1
    stun: f64 = 0,
    hurt: f64 = 9,
    landed: bool = false,   // this swing has already hurt us
    t: f64 = 0,
}
var w = World {};

// Where the enemy is in its rhythm, in seconds since the swing began, or -1 while it waits.
fn swing_clock(t: f64) -> f64 {
    if t < FIRST { return -1.0; }
    let p = (t - FIRST) % CYCLE;
    if p < WINDUP + ACTIVE + RECOVER { return p; }
    return -1.0;
}

// The knight rolls in the middle of the first swing's active moment, and far too early on the second.
fn replay(iframes: f64) -> Input {
    let strike = FIRST + WINDUP + ACTIVE / 2;
    let first = strike - STARTUP - iframes / 2;
    let second = strike + CYCLE - 0.62;
    let t = w.t;
    if (t >= first && t < first + 0.04) || (t >= second && t < second + 0.04) {
        return Input { action: true };
    }
    if w.hero.x > HOME + 3 { return Input { x: -1 }; }
    return Input { x: 0.0 };
}

fn step(ctrl: Pad, iframes: f64, recovery: f64) {
    var h .= w.hero;
    w.t += STEP;
    w.hurt += STEP;
    w.stun = max(0.0, w.stun - STEP);
    let total = STARTUP + iframes + recovery;

    if w.roll >= 0 {
        w.roll += STEP;
        // The roll carries the knight toward the enemy, and ends where recovery begins.
        h.vx = if w.roll < STARTUP + iframes { ROLL_SPEED } else { 0.0 };
        if w.roll >= total { w.roll = -1; }
    } else if w.stun <= 0 {
        if ctrl.action_pressed && h.ground {
            w.roll = 0;
        } else {
            h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
        }
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);

    // The swing's hitbox is live only for a moment. It hurts once, unless the roll is invulnerable.
    let s = swing_clock(w.t);
    let active = s >= WINDUP && s < WINDUP + ACTIVE;
    if s < WINDUP { w.landed = false; }
    let invulnerable = w.roll >= STARTUP && w.roll < STARTUP + iframes;
    if active && !w.landed && !invulnerable && h.x + 5 > ENEMY_X - 44 && h.x - 5 < ENEMY_X - 4 {
        w.landed = true;
        w.hp = if w.hp > 1 { w.hp - 1 } else { 3 };
        w.hurt = 0;
        w.roll = -1;
        w.stun = 0.3;
        h.vx = -110;
        h.vy = -80;
    }
}

// The club's angle from the enemy's hand: raised for the wind-up, swept through for the strike.
fn club_angle(s: f64) -> f64 {
    if s < 0 { return 2.2; }
    if s < WINDUP { return mix_value(2.2, 4.9, ease_in_out(s / WINDUP)); }
    if s < WINDUP + ACTIVE { return mix_value(4.9, 2.6, (s - WINDUP) / ACTIVE); }
    let r = (s - WINDUP - ACTIVE) / RECOVER;
    return mix_value(2.6, 2.2, ease_in_out(r));
}

fn brute(s: f64) {
    let windup = s >= 0 && s < WINDUP;
    opacity(0.45);
    ell(ENEMY_X, 78, 16, 3, "#000000");
    opacity(1);
    let lean = if windup { 3.0 * s / WINDUP } else { 0.0 };
    ell(ENEMY_X + lean, 58, 14, 17, "#59356b");
    ell(ENEMY_X + lean - 1, 55, 11, 12, "#7d4b94");
    ell(ENEMY_X + lean - 3, 36, 8, 8, "#7d4b94");
    rect(ENEMY_X + lean - 8, 34, 4, 2, if windup { SUN } else { WHITE });
    rect(ENEMY_X + lean - 7, 34, 2, 2, INK);
    rect(ENEMY_X - 9, 74, 7, 4, "#3a2347");
    rect(ENEMY_X + 3, 74, 7, 4, "#3a2347");
    let a = club_angle(s);
    let hx = ENEMY_X + lean - 6;
    let hy = 58.0;
    save();
    translate(hx, hy);
    rotate(a);
    rect(-1, -2, 32, 4, DIRT);
    rect(22, -4, 12, 8, DIRT2);
    restore();
    ell(hx, hy, 3, 3, "#7d4b94");
}

// One bar of three coloured stretches, left to right, with a marker at `at` seconds in.
fn lane(y: f64, scale: f64, a: f64, b: f64, c: f64, ca: const u8[:], cb: const u8[:], cc: const u8[:], at: f64) {
    rect(6, y, a * scale, 3, ca);
    rect(6 + a * scale, y, b * scale, 3, cb);
    rect(6 + (a + b) * scale, y, c * scale, 3, cc);
    if at >= 0 { rect(6 + at * scale - 0.5, y - 1.5, 1.2, 6, WHITE); }
}

export "dodge-roll" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let iframes = number_control("iframes", 0.25);
    let recovery = number_control("recovery", 0.22);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(iframes)), iframes, recovery);
    }

    artwork("cave");
    opacity(0.5);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);
    ledge(0, 78, 160, 22);

    let s = swing_clock(w.t);
    brute(s);
    // The hitbox, flashed while the swing is live.
    if s >= WINDUP && s < WINDUP + ACTIVE {
        opacity(0.35);
        rect(ENEMY_X - 44, 56, 40, 22, RED);
        opacity(1);
    }

    let h = w.hero;
    let invulnerable = w.roll >= STARTUP && w.roll < STARTUP + iframes;
    let pose = if w.hurt < 0.3 { BRACE } else if w.roll >= 0 { if invulnerable { DASH } else { LAND } } else if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    opacity(0.45);
    ell(h.x, 78, 7, 1.5, "#000000");
    opacity(1);
    if invulnerable {
        // A gold glow while attacks pass through.
        additive(true);
        opacity(0.7);
        glow(h.x, h.y - 10, 15, 255, 205, 110);
        additive(false);
        opacity(0.5);
        actor(h.x, h.y, pose, 2, "white", "knight", false);
        opacity(0.7);
    }
    actor(h.x, h.y, pose, 2, "base", "knight", false);
    opacity(1);
    if w.hurt < 0.1 {
        opacity(1 - w.hurt / 0.1);
        actor(h.x, h.y, pose, 2, "white", "knight", false);
        opacity(1);
    }
    if w.hurt < 0.18 {
        let u = w.hurt / 0.18;
        opacity(1 - u);
        ring(h.x, h.y - 11, 4 + 12 * u, WHITE);
        opacity(1);
    }

    for i in 3 {
        let c = if i < w.hp { RED } else { "#3a2030" };
        ell(26 + i * 9 - 1.6, 8, 2.2, 2.2, c);
        ell(26 + i * 9 + 1.6, 8, 2.2, 2.2, c);
        quad(26 + i * 9 - 3.6, 8.8, 26 + i * 9 + 3.6, 8.8, 26 + i * 9, 13, 26 + i * 9, 13, c);
    }

    // The timelines, on one scale (60 pixels per second). White marks where each one is now.
    opacity(0.72);
    rect(0, 83, 160, 17, "#05060f");
    opacity(1);
    let scale = 60.0;
    lane(86, scale, WINDUP, ACTIVE, RECOVER, "#c98a2b", RED, "#4a3a5e", s);
    lane(92, scale, STARTUP, iframes, recovery, "#5d6fd6", GOLD, "#4a3a5e", w.roll);
    signal_jump(clock.prev.action);
}
