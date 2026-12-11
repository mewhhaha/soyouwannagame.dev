namespace gravity_gun_lesson;
import stage;
import kit;
import std;
import math;

// A gravity gun in three parts. There is a hold point in front of the player. While you hold the
// button, a spring pulls the held object toward that point, so it arrives late, swings, and
// bumps into things on the way. Let go and it drops. Launching is one push: a fixed impulse
// divided by the object's mass, so light things fly and heavy things lob.

let LOOP = 10.0;
let GRAV = 260.0;
let RUN = 36.0;
let REACH = 22.0;        // how far in front of the muzzle the hold point sits
let RANGE = 80.0;        // how far away the gun can grab
let LAUNCH = 480.0;      // the impulse of a launch
let FLOOR = 84.0;

let LEVEL = [Solid { 0, 84, 160, 20 }, Solid { -10, -10, 10, 120 }, Solid { 160, -10, 10, 120 },
             Solid { 0, -10, 160, 10 }, Solid { 36, 56, 5, 28 }];
let TARGET_X = 148.0;
let TARGET_Y = 30.0;
let TARGET_R = 9.0;

struct Thing { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, r: f64 = 3, m: f64 = 1, ang: f64 = 0, kind: i64 = 0 }

struct World {
    me: Body = Body { x: 12, y: 84, w: 6, h: 12 },
    face: f64 = 1,
    aim: f64 = 0.12,         // how far the barrel points above level, in radians
    things: Thing[4] = [Thing {}; 4],
    held: i64 = -1,
    hit: f64 = -99,          // when the target was last hit
    shot: f64 = -99,         // when the last launch happened
    shot_x: f64 = 0, shot_y: f64 = 0,
}
var w = World {};

fn reset_world() {
    w = World {};
    w.things[0] = Thing { 50, 80.8, 0, 0, 3.2, 1.5, 0, 0 };
    w.things[1] = Thing { 68, 77.8, 0, 0, 6.2, 5.5, 0, 2 };
    w.things[2] = Thing { 88, 79.4, 0, 0, 4.6, 3.2, 0, 1 };
    w.things[3] = Thing { 108, 81.5, 0, 0, 2.5, 0.9, 0, 0 };
}

fn muzzle_x() -> f64 { return w.me.x + w.face * 4; }
fn muzzle_y() -> f64 { return w.me.y - 8; }
fn dir_x() -> f64 { return w.face * cos(w.aim); }
fn dir_y() -> f64 { return -sin(w.aim); }
// The hold point.
fn hold_x() -> f64 { return muzzle_x() + dir_x() * REACH; }
fn hold_y() -> f64 { return muzzle_y() + dir_y() * REACH; }

// Push a circle out of a rectangle and bounce it. Returns true if it touched.
fn bounce_off_box(t: Thing&, s: Solid, e: f64) -> bool {
    let cx = clamp(t.x, s.x, s.x + s.w);
    let cy = clamp(t.y, s.y, s.y + s.h);
    var dx = t.x - cx;
    var dy = t.y - cy;
    var d = hypot(dx, dy);
    if d >= t.r { return false; }
    if d < 0.001 {
        // The centre is inside the box: leave by the nearest side.
        dx = 0;
        dy = -1;
        d = 0;
        t.y = s.y - t.r;
    }
    let nx = dx / max(d, 0.001);
    let ny = dy / max(d, 0.001);
    t.x += nx * (t.r - d);
    t.y += ny * (t.r - d);
    let vn = t.vx * nx + t.vy * ny;
    if vn < 0 {
        t.vx -= (1 + e) * vn * nx;
        t.vy -= (1 + e) * vn * ny;
        // A little friction against whatever it hit.
        let tx = -ny;
        let ty = nx;
        let vt = t.vx * tx + t.vy * ty;
        t.vx -= vt * 0.03 * tx;
        t.vy -= vt * 0.03 * ty;
    }
    return true;
}

fn collide_things(a: Thing&, b: Thing&) {
    let dx = b.x - a.x;
    let dy = b.y - a.y;
    let d = hypot(dx, dy);
    let reach = a.r + b.r;
    if d >= reach || d < 0.001 { return; }
    let nx = dx / d;
    let ny = dy / d;
    let total = a.m + b.m;
    a.x -= nx * (reach - d) * b.m / total;
    a.y -= ny * (reach - d) * b.m / total;
    b.x += nx * (reach - d) * a.m / total;
    b.y += ny * (reach - d) * a.m / total;
    let vn = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
    if vn < 0 {
        let j = -(1 + 0.3) * vn / (1 / a.m + 1 / b.m);
        a.vx -= j * nx / a.m;
        a.vy -= j * ny / a.m;
        b.vx += j * nx / b.m;
        b.vy += j * ny / b.m;
    }
}

fn step(ctrl: Pad, spring: bool, stiff: f64) {
    // The player: walk, and stand on the floor. The barrel follows the stick up and down.
    var me .= w.me;
    me.vx = approach(me.vx, ctrl.x * RUN, 700 * STEP);
    me.vy += GRAV * STEP;
    move_body(me, LEVEL[..], STEP);
    if ctrl.x != 0 { w.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    w.aim = clamp(w.aim - ctrl.y * 1.2 * STEP, -0.35, 1.3);

    // Pick something up: the nearest thing in front, within range.
    if ctrl.action_pressed && w.held < 0 {
        var best = -1;
        var best_d = RANGE;
        for i in 4 {
            let t = w.things[i];
            let d = hypot(t.x - muzzle_x(), t.y - muzzle_y());
            if d < best_d && (t.x - w.me.x) * w.face > -4 { best_d = d; best = i; }
        }
        w.held = best;
    }
    if !ctrl.action { w.held = -1; }
    // Launch: one impulse along the barrel. Speed is impulse divided by mass.
    if w.held >= 0 && ctrl.jump_pressed {
        var t .= w.things[w.held];
        t.vx = dir_x() * LAUNCH / t.m;
        t.vy = dir_y() * LAUNCH / t.m;
        w.held = -1;
        w.shot = sim_time();
        w.shot_x = muzzle_x();
        w.shot_y = muzzle_y();
    }

    for i in 4 {
        var t .= w.things[i];
        if i == w.held {
            if spring {
                // A damped spring toward the hold point. The force is capped, and the same
                // force moves a heavy thing less. No gravity while it is held.
                var fx = stiff * (hold_x() - t.x);
                var fy = stiff * (hold_y() - t.y);
                let f = hypot(fx, fy);
                let cap = stiff * 34;
                if f > cap { fx *= cap / f; fy *= cap / f; }
                let damp = 2 * sqrt(stiff * t.m) * 0.7;
                fx -= damp * t.vx;
                fy -= damp * t.vy;
                t.vx += fx / t.m * STEP;
                t.vy += fy / t.m * STEP;
            } else {
                // The wrong way: put it at the hold point. No lag, no weight, and walls do not matter.
                t.x = hold_x();
                t.y = hold_y();
                t.vx = 0;
                t.vy = 0;
            }
        } else {
            t.vy += GRAV * STEP;
        }
        t.x += t.vx * STEP;
        t.y += t.vy * STEP;
        if !(i == w.held && !spring) {
            var floor_hit = false;
            for s in LEVEL {
                if bounce_off_box(t, s, 0.4) && s.y == FLOOR { floor_hit = true; }
            }
            if floor_hit {
                // Rolling on the floor slows it down.
                t.vx *= 1 - 0.55 * STEP;
                t.ang += t.vx * STEP / t.r;
            }
            // The target is a fixed disc.
            let tx = t.x - TARGET_X;
            let ty = t.y - TARGET_Y;
            let td = hypot(tx, ty);
            if td < TARGET_R * 0.8 + t.r && td > 0.01 {
                let nx = tx / td;
                let ny = ty / td;
                t.x = TARGET_X + nx * (TARGET_R * 0.8 + t.r);
                t.y = TARGET_Y + ny * (TARGET_R * 0.8 + t.r);
                let vn = t.vx * nx + t.vy * ny;
                if vn < -30 { w.hit = sim_time(); }
                if vn < 0 {
                    t.vx -= 1.5 * vn * nx;
                    t.vy -= 1.5 * vn * ny;
                }
            }
        }
        if !floor_touch(t) { t.ang += t.vx * STEP / t.r * 0.3; }
    }
    for i in 4 {
        for j in i + 1..4 {
            if spring || (i != w.held && j != w.held) {
                var a .= w.things[i];
                var b .= w.things[j];
                collide_things(a, b);
            }
        }
    }
}

fn floor_touch(t: Thing) -> bool { return t.y > FLOOR - t.r - 0.5; }

// Nobody playing: pull the ball up and over the wall and launch it at the target. Pull the heavy
// boulder: it arrives late, rests against the wall, climbs it slowly and lobs a short way.
fn replay() -> Input {
    let t = sim_time();
    var y = 0.0;
    var hold = false;
    var launch = false;
    if t >= 0.3 && t < 3.1 { hold = true; }
    if t >= 1.2 && t < 1.9 { y = -1.0; }
    if t >= 2.3 && t < 2.7 { y = 1.0; }
    if t >= 3.0 && t < 3.1 { launch = true; }
    if t >= 3.8 && t < 8.1 { hold = true; }
    if t >= 5.4 && t < 6.4 { y = -1.0; }
    if t >= 6.8 && t < 7.2 { y = 1.0; }
    if t >= 8.0 && t < 8.1 { launch = true; }
    return Input { x: 0.0, y: y, jump: launch, action: hold };
}

// ---- Half-Life 2 drawing ----

fn draw_sawblade(t: Thing) {
    let r = t.r;
    save();
    translate(t.x, t.y);
    rotate(t.ang);
    // Razor steel teeth around the circular blade
    for k in 12 {
        let a = (k as f64) * 2.0 * PI / 12.0;
        let a1 = a + 0.24;
        let a2 = a + 0.42;
        tri(
            cos(a) * (r * 0.78), sin(a) * (r * 0.78),
            cos(a1) * (r * 1.12), sin(a1) * (r * 1.12),
            cos(a2) * (r * 0.78), sin(a2) * (r * 0.78),
            "#c8d0dc"
        );
    }
    // Machined metallic steel disc with slight Ravenholm rust patina
    ell(0, 0, r * 0.86, r * 0.86, "#464d59");
    ell(0, 0, r * 0.78, r * 0.78, "#9aa4b5");
    ring_w(0, 0, r * 0.56, "#666e7d", 0.45);
    // Metallic highlight sheen & weathered rust fleck
    arc_stroke(0, 0, r * 0.62, -2.4, -0.8, "#e6eef8", 0.6);
    arc_stroke(0, 0, r * 0.76, 0.3, 1.4, "#8a4225", 0.55);
    // Center steel arbor hub & bore hole
    ell(0, 0, r * 0.28, r * 0.28, "#333842");
    ell(0, 0, r * 0.14, r * 0.14, "#15181e");
    restore();
}

fn draw_thing(t: Thing, lit: bool) {
    // Grounded contact shadow on the sunlit concrete warehouse floor
    let h = max(0.0, FLOOR - t.y - t.r);
    let sh = clamp(1.0 - h / 55.0, 0.2, 1.0);
    ell(t.x + 1.0, FLOOR + 0.4, t.r * 1.05 * sh, 1.3 * sh, "rgba(10,10,14,0.48)");

    if lit {
        additive(true);
        radial_glow(t.x, t.y, t.r * 2.4, "rgba(255,155,40,0.52)", "rgba(255,120,20,0.0)");
        additive(false);
    }

    if t.kind == 0 {
        draw_sawblade(t);
    } else {
        // Iconic weathered Half-Life 2 Supply Crate sprite
        let side = t.r * 2.02;
        draw_frame("sprites/hl2-crate.webp", 0, 0, 1, 1, t.x - side * 0.5, t.y - side * 0.5, side, side, false, t.ang);
        if t.kind == 2 {
            // Heavy reinforced steel corner brackets on the bulky 5.5-mass supply crate
            save();
            translate(t.x, t.y);
            rotate(t.ang);
            let e = t.r * 0.92;
            let b = 2.6;
            rect(-e, -e, b, 1.1, "#2f343d");
            rect(-e, -e, 1.1, b, "#2f343d");
            rect(e - b, -e, b, 1.1, "#2f343d");
            rect(e - 1.1, -e, 1.1, b, "#2f343d");
            rect(-e, e - 1.1, b, 1.1, "#2f343d");
            rect(-e, e - b, 1.1, b, "#2f343d");
            rect(e - b, e - 1.1, b, 1.1, "#2f343d");
            rect(e - 1.1, e - b, 1.1, b, "#2f343d");
            restore();
        }
    }

    if lit {
        // Zero-point amber energy field hugging the held prop
        additive(true);
        let spin = sim_time() * 5.0;
        arc_stroke(t.x, t.y, t.r + 1.5, spin, spin + 1.7, "#ffbd4a", 1.0);
        arc_stroke(t.x, t.y, t.r + 1.5, spin + PI, spin + PI + 1.7, "#ff8c24", 1.0);
        ring_w(t.x, t.y, t.r + 1.1, "rgba(255,220,130,0.65)", 0.6);
        additive(false);
    }
}

fn draw_tractor_beam(t: Thing) {
    let dx = dir_x();
    let dy = dir_y();
    let sx = muzzle_x() + dx * 6.0;
    let sy = muzzle_y() + dy * 6.0;
    let bx = t.x - sx;
    let by = t.y - sy;
    let dist = max(hypot(bx, by), 0.1);
    let nx = -by / dist;
    let ny = bx / dist;

    // Soft glowing golden-orange energy beam envelope
    additive(true);
    opacity(0.32);
    line_w(sx, sy, t.x, t.y, "#ff8a1f", 4.6);
    opacity(0.55);
    line_w(sx, sy, t.x, t.y, "#ffc85c", 1.8);
    opacity(1.0);

    // Two crackling zero-point energy tractor-beam arcs
    let now = sim_time();
    for arc in 2 {
        let sign = if arc == 0 { 1.0 } else { -1.0 };
        var px0 = sx;
        var py0 = sy;
        for seg in 1..7 {
            let u = (seg as f64) / 6.0;
            let env = sin(u * PI);
            let jitter = sin(now * 38.0 + u * 16.0 + (arc as f64) * 3.1) * 2.2
                       + cos(now * 61.0 - u * 23.0 + (arc as f64) * 1.7) * 1.1;
            let off = sign * env * (1.8 + jitter);
            let px1 = sx + bx * u + nx * off;
            let py1 = sy + by * u + ny * off;
            line_w(px0, py0, px1, py1, if arc == 0 { "#ffaa33" } else { "#fff0b3" }, if arc == 0 { 1.1 } else { 0.7 });
            px0 = px1;
            py0 = py1;
        }
    }
    additive(false);
}

fn draw_player() {
    let m = w.me;
    let f = w.face;
    // Grounded contact shadow on the concrete warehouse floor
    ell(m.x + 0.5, FLOOR + 0.4, 5.8, 1.4, "rgba(10,10,14,0.52)");

    let stride = if abs(m.vx) > 4 { sin(sim_time() * 14.0) * 1.8 } else { 0.0 };

    // Armored HEV charcoal & burnt-orange legs and boots
    line_w(m.x - 1.3 + stride * 0.5, m.y - 4.8, m.x - 1.6 + stride, m.y - 0.8, "#232833", 2.2);
    line_w(m.x + 1.3 - stride * 0.5, m.y - 4.8, m.x + 1.6 - stride, m.y - 0.8, "#2f3644", 2.2);
    // HEV orange kneepads & armored boots
    round_rect(m.x - 2.6 + stride, m.y - 1.7, 2.4, 1.7, 0.5, "#191c24");
    round_rect(m.x + 0.3 - stride, m.y - 1.7, 2.4, 1.7, 0.5, "#191c24");
    rect(m.x - 2.1 + stride * 0.7, m.y - 3.6, 1.4, 1.1, "#e8701a");
    rect(m.x + 0.8 - stride * 0.7, m.y - 3.6, 1.4, 1.1, "#ff8b2b");

    // HEV Mark V armored chest & torso
    round_rect(m.x - 3.6, m.y - 10.6, 7.2, 6.4, 1.8, "#1f242e");
    round_rect(m.x - 3.1, m.y - 10.2, 6.2, 5.0, 1.4, "#e66b14");
    // Highlight armor plate & chest emblem
    round_rect(m.x - 2.3 + f * 0.5, m.y - 9.7, 4.2, 2.8, 0.9, "#ff972e");
    rect(m.x + f * 1.0 - 0.5, m.y - 8.7, 1.2, 1.2, "#ffe28a");
    // Dark charcoal protective collar
    round_rect(m.x - 2.4, m.y - 11.1, 4.8, 1.6, 0.6, "#2c323f");

    // Scientist hero head (distinctive brown hair, goatee, and glinting glasses)
    ell(m.x + f * 0.3, m.y - 13.0, 2.6, 2.5, "#f0c59e");
    // Hair cap
    arc_fill(m.x + f * 0.1, m.y - 13.2, 2.65, PI + 0.2, 2.0 * PI - 0.1, "#4a2e1f");
    ell(m.x - f * 1.0, m.y - 13.5, 1.6, 1.8, "#4a2e1f");
    // Rimmed glasses glinting in the warehouse sunlight
    rect(m.x + f * 1.4 - 1.0, m.y - 13.6, 2.1, 1.15, "#1b1d24");
    rect(m.x + f * 1.5 - 0.6, m.y - 13.4, 1.3, 0.75, "#9ee6ff");
    // Signature goatee
    ell(m.x + f * 1.6, m.y - 11.4, 0.95, 0.7, "#4a2e1f");

    // Iconic Half-Life 2 Gravity Gun (Zero-Point Energy Field Manipulator)
    let mx = muzzle_x();
    let my = muzzle_y();
    let dx = dir_x();
    let dy = dir_y();
    let nx = -dy;
    let ny = dx;
    let ex = mx + dx * 6.2;
    let ey = my + dy * 6.2;

    // HEV gloved arm holding the gun
    line_w(m.x + f * 0.8, m.y - 8.2, mx + dx * 1.2, my + dy * 1.2, "#e66b14", 2.0);
    // Heavy gunmetal chassis & orange industrial casing
    quad(
        mx - dx * 2.0 - nx * 1.9, my - dy * 2.0 - ny * 1.9,
        ex - dx * 1.2 - nx * 1.5, ey - dy * 1.2 - ny * 1.5,
        ex - dx * 1.2 + nx * 1.5, ey - dy * 1.2 + ny * 1.5,
        mx - dx * 2.0 + nx * 1.9, my - dy * 2.0 + ny * 1.9,
        "#252a35"
    );
    line_w(mx - dx * 0.8, my - dy * 0.8, ex - dx * 2.0, ey - dy * 2.0, "#f27d16", 1.5);
    // Emitter claws flanking the glowing orange zero-point core
    let claw_spread = if w.held >= 0 { 2.4 } else { 1.7 };
    line_w(ex - dx * 1.5 + nx * 1.3, ey - dy * 1.5 + ny * 1.3, ex + dx * 1.4 + nx * claw_spread, ey + dy * 1.4 + ny * claw_spread, "#6a7488", 0.95);
    line_w(ex - dx * 1.5 - nx * 1.3, ey - dy * 1.5 - ny * 1.3, ex + dx * 1.4 - nx * claw_spread, ey + dy * 1.4 - ny * claw_spread, "#6a7488", 0.95);
    // Radiant glowing orange Zero-Point Energy core
    additive(true);
    let core_r = if w.held >= 0 { 6.5 + 1.2 * sin(sim_time() * 24.0) } else { 4.2 };
    radial_glow(ex, ey, core_r, "rgba(255,175,45,0.9)", "rgba(255,110,15,0.0)");
    additive(false);
    ell(ex, ey, 1.5, 1.5, if w.held >= 0 { "#ffaa2b" } else { "#ffd070" });
    ell(ex, ey, 0.75, 0.75, "#fff8d6");
}

fn draw_barricade() {
    // Rugged City 17 concrete & rusted-steel mid-room wall (Solid { 36, 56, 5, 28 })
    ell(39.0, FLOOR + 0.5, 5.2, 1.4, "rgba(8,8,12,0.55)");
    rect(36, 56, 5, 28, "#3e424a");
    rect(36, 56, 1.6, 28, "#595f6b");
    rect(39.8, 56, 1.2, 28, "#25282e");
    // Weathered concrete seam lines
    for k in 4 {
        rect(36, 61 + (k as f64) * 6.0, 5, 0.55, "#2b2e36");
    }
    // Steel hazard-striped top cap
    round_rect(35.0, 54.8, 7.0, 2.4, 0.6, "#21242b");
    rect(35.5, 55.2, 2.0, 1.5, "#e8a31a");
    rect(39.5, 55.2, 2.0, 1.5, "#e8a31a");
}

fn draw_target() {
    let since = sim_time() - w.hit;
    let glow = if since >= 0 && since < 0.55 { 1.0 - since / 0.55 } else { 0.0 };
    // Steel wall mounting struts
    rect(TARGET_X - 1.5, TARGET_Y - TARGET_R - 4.0, 3.0, 5.0, "#2c313b");
    rect(TARGET_X + TARGET_R - 2.0, TARGET_Y - 1.5, 6.0, 3.0, "#2c313b");
    // Drop shadow onto brick wall
    ell(TARGET_X + 1.0, TARGET_Y + 1.2, TARGET_R + 1.1, TARGET_R + 1.1, "rgba(0,0,0,0.45)");
    // Heavy steel sensor rim + crisp bullseye
    ell(TARGET_X, TARGET_Y, TARGET_R + 0.9, TARGET_R + 0.9, "#2a2f3a");
    ell(TARGET_X, TARGET_Y, TARGET_R, TARGET_R, "#eef1f7");
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.72, TARGET_R * 0.72, if glow > 0 { "#ffaa24" } else { "#d93b3b" });
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.44, TARGET_R * 0.44, "#eef1f7");
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.20, TARGET_R * 0.20, if glow > 0 { "#fff1a8" } else { "#d93b3b" });
    if glow > 0 {
        additive(true);
        radial_glow(TARGET_X, TARGET_Y, TARGET_R * 2.2, "rgba(255,195,60,0.75)", "rgba(255,130,20,0.0)");
        opacity(glow);
        ring_w(TARGET_X, TARGET_Y, TARGET_R + (1.0 - glow) * 14.0, "#ffd447", 1.5);
        additive(false);
        opacity(1.0);
    }
}

export "gravity-gun" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let spring = toggle("spring");
    let stiff = number_control("stiffness", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { reset_world(); }
    for i in steps {
        step(tick(replay()), spring, stiff);
    }

    // City 17 brick warehouse backdrop with sunlit concrete floor
    rect(0, 0, 160, 100, "#1c1916");
    draw_image("bg/hl2-warehouse.webp", 0, 0, 160, 100);
    // Subtle drifting dust motes caught in the warehouse window sunbeams
    additive(true);
    for k in 10 {
        let kf = k as f64;
        let mx = 42.0 + ((kf * 13.7 + time * 2.4) % 72.0);
        let my = 20.0 + ((kf * 9.3 + sin(time * 0.8 + kf) * 4.0) % 58.0);
        opacity(0.22 + 0.14 * sin(time * 2.1 + kf * 1.9));
        ell(mx, my, 0.7, 0.7, "#ffe4a8");
    }
    additive(false);
    opacity(1.0);

    // Subtle concrete floor horizon highlight & mid-room barricade
    opacity(0.22);
    line_w(0, FLOOR + 0.5, 160, FLOOR + 0.5, "#ffe4b5", 0.7);
    opacity(1.0);
    draw_barricade();
    draw_target();

    for i in 4 {
        if i != w.held {
            draw_thing(w.things[i], false);
        }
    }

    // The hold point, crackling tractor beam, and visible damped-spring tether
    let hx = hold_x();
    let hy = hold_y();
    if w.held >= 0 {
        let t = w.things[w.held];
        draw_tractor_beam(t);
        line_w(hx, hy, t.x, t.y, "#ffffff", 0.9, 1.8, 1.5);
        draw_thing(t, true);
    }
    // Glowing golden hold-point reticle
    opacity(0.92);
    ring_w(hx, hy, 2.5, if w.held >= 0 { "#ffd447" } else { "rgba(255,235,190,0.6)" }, 0.75);
    quad(hx, hy - 1.6, hx + 1.6, hy, hx, hy + 1.6, hx - 1.6, hy, if w.held >= 0 { "#fff2a8" } else { "rgba(255,255,255,0.65)" });
    opacity(1.0);

    draw_player();

    // Explosive orange Zero-Point launch impulse shockwave
    let age = sim_time() - w.shot;
    if age >= 0 && age < 0.32 {
        let f = 1.0 - age / 0.32;
        additive(true);
        radial_glow(w.shot_x + dir_x() * 6.0, w.shot_y + dir_y() * 6.0, 14.0 * f, "rgba(255,205,90,0.85)", "rgba(255,110,20,0.0)");
        opacity(f);
        ring_w(w.shot_x, w.shot_y, 2.5 + age * 46.0, "#ffad33", 1.8 * f);
        ring_w(w.shot_x, w.shot_y, 1.5 + age * 30.0, "#fff4c2", 1.0 * f);
        additive(false);
        opacity(1.0);
    }

    // Sleek Half-Life 2 HEV-amber HUD pill
    round_rect(3.5, 3.0, 74.0, 9.5, 2.5, "rgba(12,13,18,0.82)");
    label(if spring { "SPRING CARRY" } else { "DIRECT SNAP" }, 6.5, 5.5, if spring { "#ffae2b" } else { "#ff6b7a" }, 3.8, 0.0);
    label("K=", 60.0, 5.5, "#9ea6ba", 3.8, 2.0);
    label_number(stiff, 0, 74.5, 5.5, "#ffe099", 3.8, 2.0);
}
