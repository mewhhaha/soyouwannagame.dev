namespace pogo_bounce_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 62.0;
let JUMP = 185.0;
let GRAVITY = 420.0;
let BOUNCE = 160.0;     // upward speed a successful downward strike gives
let TOP = 72.0;
let SPIKES = 92.0;      // the spikes' tips
let NAIL = 14.0;        // how far the strike reaches below the feet
let FOE = 6.0;          // enemy radius

let LEFT = Solid { 0, TOP, 24, 28 };
let RIGHT = Solid { 136, TOP, 24, 28 };
let BANKS = [LEFT, RIGHT];
let FOE_X = [68.0, 110.0];
let FOE_Y = 80.0;

struct World {
    hero: Body = Body { x: 12, y: TOP },
    age: f64 = 0,
    air_jump: bool = true,   // one extra jump, given back on every landing and every bounce
    strike: f64 = 0,         // time left on the downward strike
    blade: f64 = 0,          // how long the blade stays drawn, so a hit is easy to see
    flash: f64[2] = [0.0; 2],
    done: f64 = 0,           // time spent standing safe on the far bank
    hit_x: f64 = 0, hit_y: f64 = 0, hit_age: f64 = 9, hit_ok: bool = false,
}
var w = World {};
// Where the last run ended badly, kept when the world starts over.
var scar_x = 0.0;
var scar_y = 0.0;
var scar_age = 9.0;

fn foe_y(i: i64, age: f64) -> f64 { return FOE_Y + 3.0 * sin(age * 3.0 + i * 2.0); }

// The replay runs off the near bank, flies toward the next enemy and strikes down onto it
// from above. It never uses the extra jump.
fn replay(world: World) -> Input {
    let h = world.hero;
    if h.ground {
        return Input { x: 1.0, jump: h.x > 18 && h.x < 24 };
    }
    var goal = 152.0;
    for i in 0..2 {
        if FOE_X[i] > h.x + 6 && goal > 140 { goal = FOE_X[i]; }
    }
    let falling = h.vy > 0;
    var low = 999.0;
    for i in 0..2 {
        let top = foe_y(i, world.age) - FOE;
        if abs(FOE_X[i] - h.x) < 8 && top >= h.y && top - h.y < 20 { low = top - h.y; }
    }
    let go = falling && low < 20;
    return Input { x: if abs(goal - h.x) < 2 { 0.0 } else if goal > h.x { 1.0 } else { -1.0 }, y: if go { 1.0 } else { 0.0 }, action: go };
}

fn hurt(h: Body) -> bool {
    if h.y > SPIKES - 2 { return true; }
    for i in 0..2 {
        let dx = abs(FOE_X[i] - h.x);
        let ey = foe_y(i, w.age);
        if dx < FOE + h.w / 2 - 1 && h.y > ey - FOE + 1 && h.y - h.h < ey + FOE { return true; }
    }
    return false;
}

fn step(ctrl: Pad, bounce: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed {
        if h.ground { h.vy = -JUMP; }
        else if w.air_jump { h.vy = -JUMP * 0.9; w.air_jump = false; }
    }
    // Pressing the action button while holding down in the air starts a downward strike.
    if ctrl.action_pressed && ctrl.y > 0.5 && !h.ground && w.strike <= 0 { w.strike = 0.3; w.blade = 0.3; }
    h.vy += GRAVITY * STEP;
    move_body(h, BANKS[..], STEP);
    if h.ground { w.air_jump = true; w.strike = 0; w.done += STEP; } else { w.done = 0; }
    if w.strike > 0 {
        w.strike -= STEP;
        // The strike's reach: a box under the feet. It counts as a hit on anything it touches.
        var target = h.y + NAIL >= SPIKES;
        var hit_y = SPIKES;
        for i in 0..2 {
            let ey = foe_y(i, w.age);
            if abs(FOE_X[i] - h.x) < FOE + 4 && h.y + NAIL >= ey - FOE && h.y <= ey + FOE {
                target = true;
                hit_y = ey - FOE;
                w.flash[i] = 0.15;
            }
        }
        if target && h.vy > -50 {
            w.hit_x = h.x; w.hit_y = hit_y; w.hit_age = 0; w.hit_ok = bounce;
            if bounce {
                // The bounce: send the body upward and hand back the extra jump.
                h.vy = -BOUNCE;
                w.air_jump = true;
                w.strike = 0;
                w.blade = 0.12;
            }
        }
    }
    for i in 0..2 { w.flash[i] = max(0.0, w.flash[i] - STEP); }
    w.blade = max(0.0, w.blade - STEP);
    w.age += STEP;
    w.hit_age += STEP;
    scar_age += STEP;
    h.x = clamp(h.x, 6.0, 154.0);
    if hurt(h) {
        scar_x = h.x;
        scar_y = h.y - 8;
        scar_age = 0;
        w = World {};
    } else if w.done > 0.8 {
        w = World {};
    }
}

fn draw_foe(x: f64, y: f64, lit: bool) {
    let body = if lit { WHITE } else { PINK };
    // Little spikes all round, so it reads as something that hurts to touch.
    for i in 0..8 {
        let a = i * 0.7854 + 0.4;
        line(x + cos(a) * (FOE - 1), y + sin(a) * (FOE - 1), x + cos(a) * (FOE + 2.5), y + sin(a) * (FOE + 2.5), if lit { WHITE } else { RED });
    }
    ell(x, y, FOE, FOE, body);
    ell(x - 2, y - 1, 1.8, 2.2, WHITE);
    ell(x + 2, y - 1, 1.8, 2.2, WHITE);
    ell(x - 1.6, y - 0.6, 0.9, 1.1, INK);
    ell(x + 2.4, y - 0.6, 0.9, 1.1, INK);
}

fn draw_spikes() {
    rect(24, SPIKES + 4, 112, 8, DIRT2);
    var x = 24.0;
    while x < 136 {
        quad(x, SPIKES + 4, x + 3, SPIKES, x + 6, SPIKES + 4, x, SPIKES + 4, STONE);
        x += 6;
    }
}

export "pogo-bounce" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let bounce = toggle("on");
    let steps, reset = advance(time, dt, 12.0);
    if reset { w = World {}; scar_age = 9; }
    for i in steps {
        step(tick(replay(w)), bounce);
    }

    artwork("cave");
    draw_solids(BANKS[..]);
    draw_spikes();
    for i in 0..2 { draw_foe(FOE_X[i], foe_y(i, w.age), w.flash[i] > 0); }

    // The strike itself: a blade pointing down from the feet.
    if w.blade > 0 {
        let b = w.hero;
        quad(b.x, b.y + NAIL, b.x - 2.2, b.y + 1, b.x, b.y - 5, b.x + 2.2, b.y + 1, WHITE);
    }
    draw_body(w.hero);
    // The spare jump: a dot over the head while it is available.
    ring(w.hero.x, w.hero.y - 28, 2.5, if w.air_jump { MOSS } else { LINE });

    if w.hit_age < 0.5 {
        opacity(1 - w.hit_age / 0.5);
        ring(w.hit_x, w.hit_y, 2 + 12 * w.hit_age, if w.hit_ok { GOLD } else { RED });
        opacity(1);
    }
    if scar_age < 0.8 {
        opacity(1 - scar_age / 0.8);
        cross(scar_x, scar_y, RED, 5);
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
