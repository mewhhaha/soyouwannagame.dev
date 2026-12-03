namespace slope_momentum_lesson;
import stage;
import kit;
import std;
import math;

let R = 6.0;            // ball radius
let ACC = 70.0;         // running acceleration
let DECEL = 210.0;      // braking when the stick points the other way
let FRICTION = 70.0;
let SLOPE = 75.0;       // how hard a 90 degree slope would pull, per second
let AIR_G = 300.0;
let JUMP = 130.0;

// The track: a hill, a flat valley, a ramp that ends in a lip, and a landing strip beyond it.
fn surface(x: f64) -> f64 {
    if x < 22 { return 26.0; }
    if x < 64 { return 26.0 + 54.0 * (0.5 - 0.5 * cos((x - 22) / 42.0 * 3.14159265)); }
    if x < 76 { return 80.0; }
    if x < 108 {
        let t = (x - 76) / 32.0;
        return 80.0 - 20.0 * t * t;
    }
    return 80.0;
}
// Rise over run, measured behind the ball so the lip's drop does not read as a wall.
fn gradient(x: f64) -> f64 { return clamp(surface(x) - surface(x - 1.0), -3.0, 3.0); }

struct World {
    x: f64 = 24,           // where the ball touches the track
    ground: f64 = 0,       // ground speed: how fast it moves along the track
    air: bool = false,
    cx: f64 = 0, cy: f64 = 0, vx: f64 = 0, vy: f64 = 0,   // used while flying
    roll: f64 = 0, age: f64 = 0,
    trail: f64[40] = [0.0; 40], trail_n: i64 = 0, trail_age: f64 = 0,
    land_x: f64 = -1, land_age: f64 = 9,
}
var w = World {};

// Where the ball's centre is while it rolls: one radius off the track, along its normal.
fn centre(x: f64) -> f64, f64 {
    let g = gradient(x);
    let len = sqrt(1.0 + g * g);
    return x + R * g / len, surface(x) - R / len;
}

fn replay(world: World) -> Input {
    return Input { x: if world.age > 0.4 { 1.0 } else { 0.0 } };
}

fn step(ctrl: Pad, on: bool, top: f64) {
    w.age += STEP;
    w.land_age += STEP;
    w.trail_age += STEP;
    if w.air {
        w.vy += AIR_G * STEP;
        w.cx += w.vx * STEP;
        w.cy += w.vy * STEP;
        w.roll += w.vx * STEP / R;
        if w.trail_n < 20 && w.trail_age >= w.trail_n * 0.035 {
            w.trail[w.trail_n * 2] = w.cx;
            w.trail[w.trail_n * 2 + 1] = w.cy;
            w.trail_n += 1;
        }
        if w.cy >= surface(w.cx) - R && w.vy > 0 {
            // Landing: keep the part of the speed that points along the ground.
            let g = gradient(w.cx);
            w.ground = (w.vx + w.vy * g) / sqrt(1.0 + g * g);
            w.x = w.cx;
            w.air = false;
            w.land_x = w.cx;
            w.land_age = 0;
        }
        return;
    }
    let g = gradient(w.x);
    let len = sqrt(1.0 + g * g);
    // Running: push toward the stick up to the top speed, never beyond it.
    // Braking is stronger, and with no stick friction slows the ball.
    if ctrl.x != 0 {
        if w.ground * ctrl.x < 0 {
            w.ground += ctrl.x * DECEL * STEP;
        } else if abs(w.ground) < top {
            w.ground = clamp(w.ground + ctrl.x * ACC * STEP, -top, top);
        }
    } else {
        w.ground -= min(abs(w.ground), FRICTION * STEP) * (if w.ground > 0 { 1.0 } else { -1.0 });
    }
    // The slope term: ground speed grows going down and shrinks going up, in proportion to
    // the sine of the slope angle. It is not capped by the top speed.
    if on { w.ground += SLOPE * g / len * STEP; }
    if ctrl.jump_pressed {
        w.air = true;
        w.cx, w.cy = centre(w.x);
        w.vx = (w.ground + JUMP * g) / len;
        w.vy = (w.ground * g - JUMP) / len;
        w.trail_n = 0;
        w.trail_age = 0;
        return;
    }
    let before = surface(w.x);
    w.x += w.ground / len * STEP;
    w.roll += w.ground * STEP / R;
    if w.x < 0 { w.x = 0; w.ground = 0; }
    if surface(w.x) - before > 4 {
        // The track fell away under the ball: it leaves along the slope it was on.
        w.air = true;
        w.cx, w.cy = centre(w.x - w.ground / len * STEP);
        w.vx = w.ground / len;
        w.vy = w.ground * g / len;
        w.trail_n = 0;
        w.trail_age = 0;
    }
}

export "slope-momentum" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("on");
    let top = number_control("top", 40);
    let steps, reset = advance(time, dt, 7.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), on, top);
        if w.x > 164 || w.cx > 170 { w = World {}; }
    }

    artwork("valley");
    // The track, in thin strips.
    var x = 0.0;
    while x < 160 {
        let a = surface(x);
        let b = surface(x + 2.5);
        quad(x, a, x + 2.5, b, x + 2.5, 100, x, 100, DIRT);
        quad(x, a + 14, x + 2.5, b + 14, x + 2.5, 100, x, 100, DIRT2);
        quad(x, a, x + 2.5, b, x + 2.5, b + 2, x, a + 2, LEAF);
        x += 2;
    }

    // Dots along the last flight.
    for i in 0..w.trail_n {
        opacity(0.8);
        ell(w.trail[i * 2], w.trail[i * 2 + 1], 1.1, 1.1, WHITE);
    }
    opacity(1);
    if w.land_age < 1.5 {
        opacity(1 - w.land_age / 1.5);
        line(w.land_x, surface(w.land_x) - 14, w.land_x, surface(w.land_x), WHITE, 2, 2);
        opacity(1);
    }

    // The ball.
    var bx = w.cx;
    var by = w.cy;
    if !w.air { bx, by = centre(w.x); }
    ell(bx, by, R, R, SKY);
    ell(bx - 1.2, by - 1.6, R - 1.8, R - 2.2, MINT);
    let c = cos(w.roll);
    let s = sin(w.roll);
    line(bx - c * (R - 1), by - s * (R - 1), bx + c * (R - 1), by + s * (R - 1), INK);
    line(bx + s * (R - 1), by - c * (R - 1), bx - s * (R - 1), by + c * (R - 1), INK);
    ring(bx, by, R, INK);

    // Speed meter: the tick is the top running speed, and a slope can push past it.
    let speed = if w.air { sqrt(w.vx * w.vx + w.vy * w.vy) } else { w.ground };
    rect(30, 6, 70, 5, INK);
    rect(30, 6, clamp(abs(speed) / 140.0, 0.0, 1.0) * 70, 5, if abs(speed) > top + 1 { GOLD } else { MOSS });
    rect(30 + top / 140.0 * 70, 4, 1, 9, WHITE);
    signal_jump(clock.prev.jump);
}
