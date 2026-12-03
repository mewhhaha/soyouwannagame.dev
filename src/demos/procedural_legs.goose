namespace procedural_legs_lesson;
import stage;
import kit;
import std;
import math;

// A creature with no walk cycle. Every foot stays where it was put until the body has moved
// too far away from it, then steps to a fresh spot ahead. The leg is never animated: it is
// solved each frame from the hip and the foot with two-bone inverse kinematics.

let LOOP = 20.0;
let SPEED = 36.0;
let MAXL = 12;
let BONE = 13.0;        // each of the two leg bones
let STEP_TIME = 0.17;   // seconds a foot spends in the air

struct World {
    x: f64 = 80, y: f64 = 50, vx: f64 = 0, vy: f64 = 0, heading: f64 = 0,
    fx: f64[12] = [0.0; 12],      // where each foot is planted
    fy: f64[12] = [0.0; 12],
    sx: f64[12] = [0.0; 12],      // where the step started
    sy: f64[12] = [0.0; 12],
    tx: f64[12] = [0.0; 12],      // where it will land
    ty: f64[12] = [0.0; 12],
    air: f64[12] = [-1.0; 12],    // how far through a step, 0 to 1, or -1 on the ground
    dots_x: f64[160] = [0.0; 160],
    dots_y: f64[160] = [0.0; 160],
    dots_t: f64[160] = [-99.0; 160],
    next_dot: i64 = 0,
}
var w = World {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;
var pairs = 3;

// Where leg `i` lives on the body, and where its foot would like to be, both in the body's
// own frame (x ahead, y to the side). The first half of the legs are on the left.
fn side_of(i: i64) -> f64 { return if i < pairs { -1.0 } else { 1.0 }; }
fn slot_of(i: i64) -> f64 { return (i % pairs) - (pairs - 1) / 2.0; }

fn to_world(lx: f64, ly: f64) -> f64, f64 {
    let c = cos(w.heading);
    let s = sin(w.heading);
    return w.x + lx * c - ly * s, w.y + lx * s + ly * c;
}

fn hip_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 4.0, side_of(i) * 5.0);
}

fn home_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 9.0 + 2.0, side_of(i) * 19.0);
}

fn restart() {
    w = World {};
    for i in MAXL {
        let hx, hy = home_of(i);
        w.fx[i] = hx;
        w.fy[i] = hy;
    }
}

// Nobody playing: follow a figure of eight. Pointing at the picture steers toward the pointer instead.
fn replay() -> Input {
    var dx = 0.0;
    var dy = 0.0;
    if aiming && !playing() {
        dx = aim_x - w.x;
        dy = aim_y - w.y;
    } else {
        let t = sim_time();
        dx = 80 + 52 * sin(0.4 * t) - w.x;
        dy = 50 + 26 * sin(0.8 * t) - w.y;
    }
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp((d - 4) / 8, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn lay_dot(x: f64, y: f64) {
    w.dots_x[w.next_dot] = x;
    w.dots_y[w.next_dot] = y;
    w.dots_t[w.next_dot] = sim_time();
    w.next_dot = (w.next_dot + 1) % 160;
}

fn step(ctrl: Pad, reach: f64, stepping: bool) {
    // The body glides toward where the controls point, and turns to face the way it goes.
    w.vx = approach(w.vx, ctrl.x * SPEED, 160 * STEP);
    w.vy = approach(w.vy, ctrl.y * SPEED, 160 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 26.0, 134.0);
    w.y = clamp(w.y + w.vy * STEP, 24.0, 76.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 4 {
        let want = atan2(w.vy, w.vx);
        w.heading = w.heading + angle_delta(w.heading, want) * min(1.0, 5 * STEP);
    }

    for i in pairs * 2 {
        let hx, hy = home_of(i);
        if !stepping {
            // No stepping: the foot is simply glued to its home, so it drags along.
            w.fx[i] = hx;
            w.fy[i] = hy;
            w.air[i] = -1.0;
            continue;
        }
        if w.air[i] >= 0 {
            // In the air: slide from the start to the landing spot, and land.
            w.air[i] = w.air[i] + STEP / STEP_TIME;
            let u = min(w.air[i], 1.0);
            let e = u * u * (3 - 2 * u);
            w.fx[i] = w.sx[i] + (w.tx[i] - w.sx[i]) * e;
            w.fy[i] = w.sy[i] + (w.ty[i] - w.sy[i]) * e;
            if w.air[i] >= 1 {
                w.air[i] = -1.0;
                lay_dot(w.fx[i], w.fy[i]);
            }
        } else {
            // On the ground: step when the home spot has got `reach` away. Legs are in two
            // groups, and one group never steps while the other is in the air.
            let far = hypot(hx - w.fx[i], hy - w.fy[i]);
            let ax, ay = hip_of(i);
            let stretched = hypot(w.fx[i] - ax, w.fy[i] - ay) > BONE * 1.85;
            let mine = (i % pairs + (if side_of(i) > 0 { 1 } else { 0 })) % 2;
            var blocked = false;
            for j in pairs * 2 {
                let theirs = (j % pairs + (if side_of(j) > 0 { 1 } else { 0 })) % 2;
                if w.air[j] >= 0 && theirs != mine { blocked = true; }
            }
            if (far > reach && !blocked) || stretched {
                w.sx[i] = w.fx[i];
                w.sy[i] = w.fy[i];
                // Land a little ahead of home, in the direction of travel.
                w.tx[i] = hx + w.vx * 0.12;
                w.ty[i] = hy + w.vy * 0.12;
                w.air[i] = 0;
            }
        }
    }
}

fn angle_delta(from: f64, to: f64) -> f64 {
    var d = to - from;
    while d > PI { d = d - 2 * PI; }
    while d < -PI { d = d + 2 * PI; }
    return d;
}

// ---- drawing ----

fn bone(ax: f64, ay: f64, bx: f64, by: f64, wid: f64, color: const u8[:]) {
    let d = max(hypot(bx - ax, by - ay), 0.0001);
    let nx = -(by - ay) / d * wid;
    let ny = (bx - ax) / d * wid;
    quad(ax + nx, ay + ny, bx + nx, by + ny, bx - nx, by - ny, ax - nx, ay - ny, color);
    ell(ax, ay, wid, wid, color);
    ell(bx, by, wid, wid, color);
}

// Two-bone IK: the knee sits where two circles meet, one around the hip and one around the foot,
// each as far as a bone is long. Of the two meeting points, take the one pointing away from the body.
fn knee_of(ax: f64, ay: f64, px: f64, py: f64) -> f64, f64 {
    let dx = px - ax;
    let dy = py - ay;
    let d = clamp(hypot(dx, dy), 0.001, BONE * 1.98);
    let half = d / 2;
    let h = sqrt(max(BONE * BONE - half * half, 0.0));
    let mx = ax + dx / max(hypot(dx, dy), 0.001) * half;
    let my = ay + dy / max(hypot(dx, dy), 0.001) * half;
    let ux = -dy / max(hypot(dx, dy), 0.001);
    let uy = dx / max(hypot(dx, dy), 0.001);
    let k1x = mx + ux * h;
    let k1y = my + uy * h;
    let k2x = mx - ux * h;
    let k2y = my - uy * h;
    if hypot(k1x - w.x, k1y - w.y) > hypot(k2x - w.x, k2y - w.y) { return k1x, k1y; }
    return k2x, k2y;
}

fn draw_ground() {
    rect(0, 0, 160, 100, "#1c2a2a");
    for i in 8 {
        for j in 5 {
            ell(10 + i * 20.0 + (j % 2) * 10.0, 10 + j * 20.0, 0.9, 0.9, "#26393a");
        }
    }
}

fn draw_creature(stepping: bool, markers: bool) {
    // Footprints, fading with age.
    for k in 160 {
        let age = sim_time() - w.dots_t[k];
        if age >= 0 && age < 3 {
            opacity(0.5 * (1 - age / 3));
            ell(w.dots_x[k], w.dots_y[k], 1.5, 1.5, "#9ad9c0");
        }
    }
    opacity(1);
    for i in pairs * 2 {
        let ax, ay = hip_of(i);
        let kx, ky = knee_of(ax, ay, w.fx[i], w.fy[i]);
        let up = if w.air[i] >= 0 { sin(PI * min(w.air[i], 1.0)) } else { 0.0 };
        // A foot in the air has a shadow on the ground, and is drawn bigger.
        if up > 0 {
            opacity(0.4);
            ell(w.fx[i] + 0.8, w.fy[i] + 2.0, 2.2, 1.5, "#0b1414");
            opacity(1);
        }
        bone(ax, ay, kx, ky, 1.9, if up > 0 { "#5fd0ac" } else { "#3aa58a" });
        bone(kx, ky, w.fx[i], w.fy[i], 1.4, if up > 0 { "#7fe0be" } else { "#4cbf9e" });
        ell(w.fx[i], w.fy[i], 1.9 + up * 1.3, 1.9 + up * 1.3, if up > 0 { "#d6fff0" } else { "#c2f0e0" });
        if markers {
            let hx, hy = home_of(i);
            ring(hx, hy, 1.6, GOLD);
        }
    }
    // The body: a rounded shell with two eyes at the front.
    save();
    translate(w.x, w.y);
    rotate(w.heading);
    ell(0, 0, 13, 9.5, "#1d6a58");
    ell(0, 0, 12, 8.5, "#2f9c80");
    ell(-1.5, 0, 8.5, 5.5, "#43b999");
    ell(9, -3.2, 2.1, 2.4, WHITE);
    ell(9, 3.2, 2.1, 2.4, WHITE);
    ell(9.8, -3.2, 1.1, 1.3, INK);
    ell(9.8, 3.2, 1.1, 1.3, INK);
    restore();
}

export "procedural-legs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stepping = toggle("stepping");
    let reach = number_control("distance", 7);
    let markers = toggle("homes");
    pairs = clamp(number_control("legs", 3), 2.0, 6.0) as i64;
    aiming = hover;
    aim_x = px;
    aim_y = py;
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        step(tick(replay()), reach, stepping);
    }
    draw_ground();
    draw_creature(stepping, markers);
}
