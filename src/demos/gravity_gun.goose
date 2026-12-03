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

// ---- drawing ----

fn draw_thing(t: Thing, lit: bool) {
    ell(t.x + 0.8, FLOOR - 0.6, t.r * 0.9, 0.9, "#00000050");
    save();
    translate(t.x, t.y);
    rotate(t.ang);
    if t.kind == 0 {
        ell(0, 0, t.r, t.r, "#ff769d");
        ell(0, 0, t.r * 0.62, t.r * 0.62, "#ffc7d6");
        quad(-t.r, -0.35, t.r, -0.35, t.r, 0.35, -t.r, 0.35, "#ff4f87");
    } else if t.kind == 1 {
        ell(0, 0, t.r, t.r, "#8d93b8");
        ell(-t.r * 0.35, -t.r * 0.25, t.r * 0.3, t.r * 0.26, "#6d7299");
        ell(t.r * 0.3, t.r * 0.3, t.r * 0.22, t.r * 0.2, "#6d7299");
        ell(t.r * 0.2, -t.r * 0.45, t.r * 0.15, t.r * 0.13, "#b9bfdf");
    } else {
        ell(0, 0, t.r, t.r, "#5a6a4a");
        ell(-t.r * 0.25, -t.r * 0.35, t.r * 0.55, t.r * 0.4, "#3ed598");
        ell(t.r * 0.4, t.r * 0.35, t.r * 0.28, t.r * 0.24, "#3f4a38");
        ell(-t.r * 0.45, t.r * 0.4, t.r * 0.2, t.r * 0.18, "#3f4a38");
    }
    restore();
    if lit {
        opacity(0.8);
        ring(t.x, t.y, t.r + 1.4, "#ffd447");
        opacity(1);
    }
}

fn draw_player() {
    let m = w.me;
    ell(m.x, FLOOR - 0.4, 5, 1.1, "#00000050");
    // Legs, body, head, in a small original stand-in.
    let step_phase = if abs(m.vx) > 4 { sin(sim_time() * 14) * 1.6 } else { 0.0 };
    rect(m.x - 2.2 + step_phase * 0.5, m.y - 4, 1.8, 4, "#2b2d44");
    rect(m.x + 0.4 - step_phase * 0.5, m.y - 4, 1.8, 4, "#2b2d44");
    ell(m.x, m.y - 7.2, 3.3, 3.6, "#6fa8ff");
    ell(m.x + w.face * 0.5, m.y - 10.8, 2.6, 2.5, "#ffe0b8");
    rect(m.x + w.face * 1.4 - 0.5, m.y - 11.3, 1, 1.3, INK);
    // The gun: a barrel along the aim, with a glowing tip.
    let mx = muzzle_x();
    let my = muzzle_y();
    let dx = dir_x();
    let dy = dir_y();
    let ex = mx + dx * 5;
    let ey = my + dy * 5;
    quad(mx - dy * 1.6, my + dx * 1.6, ex - dy * 1.2, ey + dx * 1.2, ex + dy * 1.2, ey - dx * 1.2, mx + dy * 1.6, my - dx * 1.6, "#2b2d44");
    ell(ex, ey, 1.5, 1.5, if w.held >= 0 { "#ffb04a" } else { "#ffd98a" });
}

export "gravity-gun" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let spring = toggle("spring");
    let stiff = number_control("stiffness", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { reset_world(); }
    for i in steps {
        step(tick(replay()), spring, stiff);
    }

    // The room.
    rect(0, 0, 160, 100, "#232845");
    for k in 8 {
        rect(0, k * 12 + 4, 160, 1, "#2b3158");
    }
    for k in 16 {
        rect(k * 10 + (k % 2) * 4, 0, 1, 84, "#262b4d");
    }
    // Three tall windows with moonlight on the floor under them.
    for k in 3 {
        let wx = 52 + k * 30;
        rect(wx, 14, 16, 34, "#3d4a8a");
        rect(wx + 1, 15, 14, 32, "#6f84d6");
        rect(wx + 1, 15, 14, 8, "#9db1f0");
        rect(wx + 7.5, 15, 1, 32, "#3d4a8a");
        rect(wx + 1, 30, 14, 1, "#3d4a8a");
    }
    rect(0, FLOOR, 160, 16, "#3a4172");
    rect(0, FLOOR, 160, 2, "#5d6bb4");
    for k in 3 {
        let wx = 52 + k * 30;
        quad(wx + 1, 86, wx + 15, 86, wx + 27, 98, wx - 7, 98, "#ffffff14");
    }
    // The wall in the middle.
    rect(36, 56, 5, 28, "#566099");
    rect(35, 55, 7, 2, "#8d93d6");

    // The target.
    let since = sim_time() - w.hit;
    let glow = if since >= 0 && since < 0.5 { 1 - since / 0.5 } else { 0.0 };
    ell(TARGET_X, TARGET_Y, TARGET_R, TARGET_R, "#f3f4ff");
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.72, TARGET_R * 0.72, if glow > 0 { "#ffd447" } else { "#ff5d6c" });
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.42, TARGET_R * 0.42, "#f3f4ff");
    ell(TARGET_X, TARGET_Y, TARGET_R * 0.18, TARGET_R * 0.18, if glow > 0 { "#ffd447" } else { "#ff5d6c" });
    if glow > 0 {
        opacity(glow);
        ring(TARGET_X, TARGET_Y, TARGET_R + (1 - glow) * 12, "#ffd447");
        opacity(1);
    }

    for i in 4 {
        draw_thing(w.things[i], false);
    }

    // The hold point, and a band from it to the held thing: the spring made visible.
    let hx = hold_x();
    let hy = hold_y();
    if w.held >= 0 {
        let t = w.things[w.held];
        additive(true);
        opacity(0.5);
        line(muzzle_x() + dir_x() * 5, muzzle_y() + dir_y() * 5, t.x, t.y, "#ff9a3d");
        opacity(1);
        additive(false);
        line(hx, hy, t.x, t.y, "#ffffff", 1.2, 1.2);
        draw_thing(t, true);
    }
    opacity(0.9);
    quad(hx, hy - 2.2, hx + 2.2, hy, hx, hy + 2.2, hx - 2.2, hy, if w.held >= 0 { "#ffd447" } else { "#ffffff88" });
    opacity(1);

    draw_player();

    // A ring where the last launch left the gun.
    let age = sim_time() - w.shot;
    if age >= 0 && age < 0.3 {
        opacity(1 - age / 0.3);
        ring(w.shot_x, w.shot_y, 2 + age * 40, "#ffd98a");
        opacity(1);
    }
}
