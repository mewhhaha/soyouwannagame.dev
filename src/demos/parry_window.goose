namespace parry_window_lesson;
import stage;
import kit;
import std;
import math;

// A parry is a window in time. Pressing the button opens it for a few frames; if the enemy's
// hit lands while it is open the hit is turned away, and if not it hurts. Press too early and
// the window closes and the knight is stuck in recovery when the hit arrives.
// The lane at the bottom scrolls: the white line is now and the future runs to the right.

let RUN = 40.0;
let GRAVITY = 420.0;
let LOOP = 5.6;
let ENEMY_X = 112.0;
let HOME = 68.0;
let WHIFF = 0.35;        // recovery after a parry window that caught nothing
let FREEZE = 0.14;       // hit stop on a good parry

// The sword swing repeats: wind up, land at one instant, recover, wait.
let FIRST = 0.5;
let CYCLE = 1.6;
let WINDUP = 0.5;
let RECOVER = 0.5;

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

struct World {
    hero: Body = Body { x: 68, y: 78, w: 10, h: 22 },
    hp: i64 = 3,
    par: f64 = -1,         // seconds since the window opened, or -1
    lock: f64 = 0,         // recovery after a wasted window
    band: f64 = -9,        // when the last window opened (for the lane)
    band_w: f64 = 0,
    band_ok: i64 = -1,     // 1 caught the hit, 0 caught nothing
    freeze: f64 = 0,
    stun: f64 = 0,
    hurt: f64 = 9,
    good: f64 = 9,         // seconds since the last good parry
    recoil: f64 = 0,       // the enemy reeling after a parry
    shift: f64 = 0,        // how far good parries have delayed the enemy
    resolved: bool = false,
    n: i64 = 0,            // swings so far
    t: f64 = 0,
    fx: f64 = 0,           // effects clock, runs through hit stop
    spark_at: f64 = -9,
}
var w = World {};

// Seconds since the swing began, or -1 while the enemy waits. `e` is the enemy's own clock.
fn swing(e: f64) -> f64 {
    if e < FIRST { return -1.0; }
    let p = (e - FIRST) % CYCLE;
    if p < WINDUP + RECOVER { return p; }
    return -1.0;
}

// Parry the first swing in the middle of the window, mash far too early on the second, then
// parry the third.
fn replay(window: f64) -> Input {
    let e = w.t - w.shift;
    let k = max(0.0, ceil((e - FIRST - WINDUP) / CYCLE));
    let impact = FIRST + WINDUP + k * CYCLE + w.shift;
    let at = if w.n % 3 == 1 { impact - 0.5 } else { impact - window / 2 };
    if w.t >= at && w.t < at + 0.03 { return Input { action: true }; }
    if w.hero.x < HOME - 3 { return Input { x: 1 }; }
    return Input { x: 0.0 };
}

fn step(ctrl: Pad, window: f64, reward: bool) {
    w.fx += STEP;
    if w.freeze > 0 {
        w.freeze -= STEP;
        return;
    }
    var h .= w.hero;
    w.t += STEP;
    w.hurt += STEP;
    w.good += STEP;
    w.recoil = max(0.0, w.recoil - STEP);
    w.stun = max(0.0, w.stun - STEP);
    w.lock = max(0.0, w.lock - STEP);

    if w.par >= 0 {
        w.par += STEP;
        if w.par >= window {
            w.par = -1;
            w.lock = WHIFF;
            w.band_ok = 0;
        }
    } else if ctrl.action_pressed && w.lock <= 0 && w.stun <= 0 {
        w.par = 0;
        w.band = w.t;
        w.band_w = window;
        w.band_ok = -1;
    }
    if w.stun <= 0 && w.par < 0 && w.lock <= 0 {
        h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    } else if w.stun <= 0 {
        h.vx = 0;
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    h.x = clamp(h.x, 30.0, 86.0);

    // The moment the blade lands: one check, against the window as it is right now.
    let s = swing(w.t - w.shift);
    if s < WINDUP { w.resolved = false; }
    if s >= WINDUP && !w.resolved {
        w.resolved = true;
        w.n += 1;
        if w.par >= 0 {
            w.par = -1;
            w.band_ok = 1;
            w.good = 0;
            w.spark_at = w.fx;
            w.recoil = 0.6;
            w.shift += 0.6;
            if reward { w.freeze = FREEZE; }
        } else if h.x > ENEMY_X - 44 {
            w.hp = if w.hp > 1 { w.hp - 1 } else { 3 };
            w.hurt = 0;
            w.stun = 0.3;
            h.vx = -100;
            h.vy = -80;
        }
    }
}

// The sword's angle from the enemy's hand: raised for the wind-up, brought down at the impact.
fn blade_angle(s: f64) -> f64 {
    if s < 0 { return 2.2; }
    if s < WINDUP { return mix_value(2.2, 4.9, ease_in_out(s / WINDUP)); }
    let r = (s - WINDUP) / RECOVER;
    return mix_value(2.7, 2.2, ease_in_out(min(1.0, r)));
}

fn spark(x: f64, y: f64, age: f64) {
    guard age >= 0 && age < 0.3 else { return; }
    let fade = 1 - age / 0.3;
    additive(true);
    opacity(0.6 * fade);
    glow(x, y, 12, 255, 220, 140);
    opacity(1);
    let r = 14 * (1 - age / 0.3) + 4;
    save();
    translate(x, y);
    quad(-r * 1.5, 0, 0, -1.4, r * 1.5, 0, 0, 1.4, WHITE);
    quad(0, -r, 1.2, 0, 0, r, -1.2, 0, GOLD);
    restore();
    additive(false);
}

fn seg(x0: f64, x1: f64, y: f64, h: f64, c: const u8[:]) {
    let a = max(x0, 6.0);
    let b = min(x1, 154.0);
    if b > a { rect(a, y, b - a, h, c); }
}

export "parry-window" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.15);
    let reward = toggle("reward");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(window)), window, reward);
    }

    draw_image("bg/courtyard.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    opacity(0.18);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);


    let frozen = w.freeze > 0 && reward;
    let e = w.t - w.shift;
    let s = swing(e);
    let h = w.hero;

    // The enemy: braced for the wind-up, then lunging; thrown back by a good parry.
    let slide = if w.recoil > 0 { 12 * (1 - exp(-w.good * 14)) * min(1.0, w.recoil * 3) } else { 0.0 };
    let ex = ENEMY_X + slide;
    let epose = if w.recoil > 0 { LAND } else if s < 0 { STAND } else if s < WINDUP { BRACE } else { REACH };
    opacity(0.45);
    ell(ex, 78, 9, 2, "#000000");
    opacity(1);
    actor(ex, 78, epose, 2, if frozen { "white" } else { "base" }, "challenger", true);
    // The blade.
    let a = if w.recoil > 0 { 2.2 } else { blade_angle(s) };
    save();
    translate(ex - 5, 64);
    rotate(a);
    rect(-2, -1, 28, 2, "#cfd6ff");
    rect(-2, -2, 4, 4, DIRT2);
    restore();

    // The knight raises a guard while the window is open, and stoops in recovery.
    let pose = if w.hurt < 0.3 { BRACE } else if w.par >= 0 { REACH } else if w.lock > 0 { LAND } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    opacity(0.45);
    ell(h.x, 78, 7, 1.5, "#000000");
    opacity(1);
    actor(h.x, h.y, pose, 2, if frozen { "white" } else { "base" }, "boxer", false);
    if w.par >= 0 {
        ring(h.x + 7, h.y - 12, 6, GOLD);
    }
    if w.hurt < 0.1 {
        opacity(1 - w.hurt / 0.1);
        actor(h.x, h.y, pose, 2, "white", "boxer", false);
        opacity(1);
    }
    if reward {
        spark(h.x + 12, 64, w.fx - w.spark_at);
    }
    if reward && frozen {
        opacity(0.2);
        rect(0, 0, 160, 78, WHITE);
        opacity(1);
    }

    for i in 3 {
        let c = if i < w.hp { RED } else { "#3a2030" };
        ell(26 + i * 9 - 1.6, 8, 2.2, 2.2, c);
        ell(26 + i * 9 + 1.6, 8, 2.2, 2.2, c);
        quad(26 + i * 9 - 3.6, 8.8, 26 + i * 9 + 3.6, 8.8, 26 + i * 9, 13, 26 + i * 9, 13, c);
    }

    // The lane. Now is the white line; the next hit is the red tick.
    opacity(0.72);
    rect(0, 83, 160, 17, "#05060f");
    opacity(1);
    let scale = 70.0;
    let nowx = 30.0;
    let k = max(0.0, floor((e - FIRST + 0.3) / CYCLE));
    let start = FIRST + k * CYCLE + w.shift;
    let landing = start + WINDUP;
    seg(nowx + (start - w.t) * scale, nowx + (landing - w.t) * scale, 86, 4, "#c98a2b");
    seg(nowx + (landing - w.t) * scale, nowx + (landing + RECOVER - w.t) * scale, 86, 4, "#4a3a5e");
    if w.band_ok >= 0 || w.par >= 0 {
        seg(nowx + (w.band - w.t) * scale, nowx + (w.band + w.band_w - w.t) * scale, 92, 4, if w.band_ok == 1 { MOSS } else { GOLD });
        if w.band_ok == 0 {
            seg(nowx + (w.band + w.band_w - w.t) * scale, nowx + (w.band + w.band_w + WHIFF - w.t) * scale, 92, 4, "#4a3a5e");
        }
    }
    seg(nowx + (landing - w.t) * scale - 0.6, nowx + (landing - w.t) * scale + 0.6, 84, 8, RED);
    rect(nowx - 0.5, 83, 1.2, 16, WHITE);
    signal_jump(clock.prev.action);
}
