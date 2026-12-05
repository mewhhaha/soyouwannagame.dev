namespace hover_suspension_lesson;
import stage;
import kit;
import std;
import math;

// A craft that floats on springs it does not have. Four probes under the hull each measure the
// distance straight down to the track. A probe closer than the rest height pushes the craft up,
// like a spring: harder the more it is squashed. A damper adds a push against the speed the
// distance is changing at, which is what stops the bouncing. Front and back probes push by
// different amounts over a bump, so the nose pitches by itself.

let LOOP = 15.0;
let GRAVITY = 120.0;
let REST = 14.0;           // the height each probe tries to hold above the track
let INERTIA = 110.0;
let SCREEN_X = 62.0;       // the craft stays here, the track scrolls past
let PROBE_X = [-13.0, -4.5, 4.5, 13.0];

struct Craft {
    y: f64 = 54, vy: f64 = 0, angle: f64 = 0.0, spin: f64 = 0, dist: f64 = 0, speed: f64 = 70,
    gap: f64[4] = [REST; 4],      // each probe's distance to the track
    push: f64[4] = [0.0; 4],      // and the push it gave this step
}
var craft = Craft {};

// Height of the track at distance x along it: a long swell, a ramp with a step, and a patch of ripples.
fn ground(x: f64) -> f64 {
    let p = x % 360;
    var rise = 0.0;
    if p > 140 && p < 185 { rise = 10 * ease((p - 140) / 45); }
    if p >= 185 && p <= 225 { rise = 10; }
    if p > 225 && p < 245 { rise = 10 * (1 - ease((p - 225) / 20)); }
    if p > 275 && p < 345 { rise = 3.0 * sin((p - 275) * 0.55) * sin((p - 275) / 70 * PI); }
    return 88 - rise + 1.5 * sin(x * 0.035);
}
fn ease(t: f64) -> f64 { return t * t * (3 - 2 * t); }

fn start_over() {
    craft = Craft {};
    for i in 4 {
        craft.gap[i] = REST;
    }
}

fn step(ctrl: Pad, stiff: f64, damper: f64) {
    var c .= craft;
    if ctrl.jump_pressed { c.vy -= 70; }
    c.speed = approach(c.speed, 70 + ctrl.x * 35, 60 * STEP);
    c.dist += c.speed * STEP;

    var force = 0.0;
    var torque = 0.0;
    for i in 4 {
        // Where this probe is, and how far above the track.
        let rx = PROBE_X[i] * cos(c.angle) - 4.5 * sin(c.angle);
        let ry = PROBE_X[i] * sin(c.angle) + 4.5 * cos(c.angle);
        let gap = ground(c.dist + rx) - (c.y + ry);
        // How fast the gap is shrinking. This is what the damper pushes against.
        let closing = (c.gap[i] - gap) / STEP;
        c.gap[i] = gap;
        var push = 0.0;
        if gap < REST {
            push = stiff * (REST - gap) + damper * closing;
            // A probe can push but never pull.
            push = max(push, 0.0);
        }
        c.push[i] = push;
        force += push;
        torque -= push * rx;
    }
    c.vy += (GRAVITY - force) * STEP;
    c.spin += torque / INERTIA * STEP;
    c.y += c.vy * STEP;
    c.angle += c.spin * STEP;
    // A craft cannot tip over: stop the pitch at the limit.
    if abs(c.angle) > 0.55 {
        c.angle = clamp(c.angle, -0.55, 0.55);
        c.spin = 0;
    }
}

fn draw_craft() {
    save();
    translate(SCREEN_X, craft.y);
    rotate(craft.angle);
    // Hull, cockpit, tail fin and the pads under it, drawn bigger than the probe spread.
    scale(1.25, 1.25);
    quad(-14, -3.4, 9, -5, 15.5, 0.5, -14, 3.6, "#8d93b8");
    quad(-14, 3.6, 15.5, 0.5, 11, 3.8, -13, 4.8, "#5b6088");
    quad(-14, -3.4, -16.5, -9.5, -9.5, -4, -9.5, -3.4, "#ff5d6c");
    ell(2, -4, 4.6, 2.4, "#5ad1ff");
    ell(0, -4.7, 2.0, 0.9, "#d6f3ff");
    for i in 4 {
        rect(PROBE_X[i] / 1.25 - 1.8, 3.6, 3.6, 1.2, "#3a3f5e");
    }
    restore();
}

export "hover-suspension" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stiff = number_control("stiffness", 22);
    let damper = if toggle("damp") { number_control("damper", 2.4) } else { 0.0 };
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(Input {}), stiff, damper);
    }

    // Sky and distant hills that scroll slower than the track.
    rect(0, 0, 160, 100, "#14162b");
    for i in 80 {
        let sx = i * 2.0;
        let far = craft.dist * 0.25 + sx;
        let top = 62 - 9 * sin(far * 0.03) - 5 * sin(far * 0.071 + 1);
        rect(sx, top, 2.2, 100 - top, "#1e2142");
    }

    // The track, one column at a time, with a lighter top edge.
    for i in 81 {
        let sx = i * 2.0;
        let top = ground(craft.dist + sx - SCREEN_X);
        rect(sx, top, 2.2, 100 - top, "#454a66");
        rect(sx, top, 2.2, 1.4, "#8a91c4");
    }

    // The probe beams, coloured by how hard each is pushing, and the glow where they land.
    for i in 4 {
        let rx = PROBE_X[i] * cos(craft.angle) - 4.5 * sin(craft.angle);
        let ry = PROBE_X[i] * sin(craft.angle) + 4.5 * cos(craft.angle);
        let gx = SCREEN_X + rx;
        let gy = craft.y + ry + craft.gap[i];
        let hit = clamp(craft.push[i] / 160, 0.0, 1.0);
        opacity(0.7);
        line(gx, craft.y + ry, gx, gy, if craft.push[i] > 0 { "#ffd447" } else { "#6a6fa0" }, 1.4, 1.2);
        opacity(1);
        if craft.gap[i] < REST + 6 {
            additive(true);
            opacity(0.5 + 0.5 * hit);
            ell(gx, gy, 3 + 4 * hit, 1.2 + 1.5 * hit, "#5ad1ff");
            additive(false);
            opacity(1);
        }
    }
    draw_craft();

    label("stiffness", 118, 3.5, "#5ad1ff", 4.5, 2);
    label_number(stiff, 0, 156, 3.5, "#f3f4ff", 4.5, 2);
    label("damping", 118, 10.5, "#ffd447", 4.5, 2);
    label_number(damper, 1, 156, 10.5, "#f3f4ff", 4.5, 2);
    signal_jump(clock.prev.jump);
}
