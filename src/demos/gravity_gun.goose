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

// ---- The cargo deck. The stage's y points down, and the miniature's z points up from the floor. ----

fn high(y: f64) -> f64 { return FLOOR - y; }

// The whole room leans back by this angle and the camera leans with it. Nothing moves on
// screen, but the sun now reaches the fronts of things.
let LEAN = 0.95;
fn lean_y(y: f64, z: f64) -> f64 { return y * cos(LEAN) - z * sin(LEAN); }
fn lean_z(y: f64, z: f64) -> f64 { return y * sin(LEAN) + z * cos(LEAN); }
fn lamp(x: f64, y: f64, z: f64, reach: f64) { light3(x, lean_y(y, z), lean_z(y, z), reach); }
fn on_screen(axis: f64, x: f64, y: f64, z: f64) -> f64 { return screen3(axis, x, lean_y(y, z), lean_z(y, z)); }

fn cargo_deck(time: f64) {
    scene3(time, 0, 0.2 + LEAN, 0.98, "#241d5c", "#6a4fc0", 80, lean_y(0, 35), lean_z(0, 35), 420);
    push3(0, 0, 0, 0, LEAN);
    // Floor plates.
    for i in 10 {
        for j in 6 {
            shape3(ROUND, i * 20 - 10.0, 46 - j * 16.0, -2, 19.4, 15.4, 4, if (i + j) % 2 == 0 { "#ffb25e" } else { "#ff9a5a" });
        }
    }
    // The back wall, with three round windows onto space.
    shape3(BLOCK, 80, -52, 45, 260, 4, 110, "#8f74f0");
    for i in 9 { shape3(ROUND, i * 24 - 16.0, -49, 45, 3, 3, 110, "#ac96ff"); }
    for z in 2 { shape3(ROUND, 80, -48.4, 8 + z * 66.0, 260, 3, 4, "#4c34a4"); }
    for i in 3 {
        let x = 32 + i * 48.0;
        shape3(DRUM, x, -49.6, 45, 41, 41, 4, "#ffd56a", METAL, 0, PI / 2);
        shape3(DRUM, x, -48.2, 45, 34, 34, 4, "#15103c", 0, 0, PI / 2);
        for k in 7 {
            let a = k * 2.4 + i;
            let r = 4 + 10 * scenic_seed(i * 9 + k);
            shape3(GEM, x + r * cos(a), -45.6, 45 + r * sin(a), 1, 0.5, 1 + 0.4 * sin(time * 3 + k), "#fff6c8", NEON);
        }
    }
    // A ringed planet drifts past the middle window.
    let drift = 5 * sin(time * 0.5);
    push3(80 + drift, -46, 45, 0, 0, -0.35);
    shape3(BALL, 0, 0, 0, 17, 3, 17, "#ff7fb4", PLANET);
    shape3(BALL, 0, 1.4, 0, 27, 1.6, 3, "#ffe39a", NEON);
    pop3();
    // Shelves of spare cargo.
    for i in 2 {
        let x = 8 + i * 112.0;
        shape3(ROUND, x, -38, 16, 26, 12, 2, "#4c34a4");
        for k in 3 { shape3(ROUND, x - 8 + k * 8, -38, 20.4, 6.6, 7, 6.6, ["#4fe0d0", "#ffd23c", "#ff6f9c"][(k + i) % 3], 0, k * 0.3); }
    }
}

// The wall in the middle of the room.
fn barricade() {
    for k in 4 { shape3(ROUND, 38.5, -2, 3.4 + k * 7, 5, 24, 6.8, if k % 2 == 0 { "#ffd23c" } else { "#4a3a8c" }); }
    shape3(ROUND, 38.5, -2, 28.2, 6.4, 25.4, 2, "#fff1c8", METAL);
}

fn target_disc() {
    let since = sim_time() - w.hit;
    let glow = if since >= 0 && since < 0.7 { 1.0 - since / 0.7 } else { 0.0 };
    let z = high(TARGET_Y);
    rod3(160, -6, z, TARGET_X, -4, z, 1.6, "#c9d0ec", METAL);
    push3(TARGET_X, 0, z, 0, 0, glow * 0.3 * sin(since * 40), 1 + 0.16 * glow);
    let rings = ["#e8304a", "#fff4e0", "#e8304a", "#ffd23c"];
    for k in 4 { shape3(DRUM, 0, k * 0.9, 0, 18.6 - k * 4.8, 18.6 - k * 4.8, 3, rings[k], if glow > 0 && k % 2 == 1 { NEON } else { 0.0 }, 0, PI / 2); }
    pop3();
    if glow > 0 {
        // Confetti.
        for k in 22 {
            let a = k * 2.4;
            let v = 20 + 32 * scenic_seed(k);
            shape3(BLOCK, TARGET_X - 6 + v * cos(a) * since, 6, z + v * sin(a) * since - 60 * since * since, 1.7, 0.6, 1.7,
                   ["#4fe0d0", "#ffd23c", "#ff6f9c", "#ffffff"][k % 4], NEON, k + since * 9, since * 12);
        }
    }
}

fn draw_thing(t: Thing, lit: bool) {
    let r = t.r;
    push3(t.x, 0, high(t.y), 0, 0, t.ang);
    if t.kind == 0 {
        // A beach ball.
        shape3(BALL, 0, 0, 0, r * 2, r * 2, r * 2, "#ffffff");
        for k in 3 { shape3(BALL, 0, 0, 0, r * 0.8, r * 2.08, r * 2.04, ["#ff4f74", "#3cc8ff", "#ffd23c"][k], 0, 0, 0, k * PI / 3); }
        shape3(BALL, 0, r * 0.6, 0, r * 0.8, r * 0.92, r * 0.8, "#ffffff");
    } else {
        // A crate. The heavy one is iron with a weight stamped on the front.
        let heavy = t.kind == 2;
        let side = r * 1.86;
        shape3(ROUND, 0, 0, 0, side, side, side, if heavy { "#5b78c8" } else { "#e8a050" }, if heavy { METAL } else { 0.0 });
        let trim = if heavy { "#ffd23c" } else { "#a8602c" };
        for k in 2 {
            let s = k * 2 - 1.0;
            shape3(BLOCK, 0, side * 0.48, s * side * 0.4, side * 1.03, side * 0.12, side * 0.2, trim);
            shape3(BLOCK, s * side * 0.4, side * 0.48, 0, side * 0.2, side * 0.12, side * 1.03, trim);
            shape3(BLOCK, s * side * 0.4, 0, side * 0.46, side * 0.2, side * 1.03, side * 0.12, trim);
        }
        if heavy {
            shape3(ROUND, 0, side * 0.52, -0.8, 4.6, 1.2, 3.8, "#fff4e0");
            shape3(BALL, 0, side * 0.52, 1.6, 2.6, 1.2, 2.6, "#fff4e0");
        } else {
            shape3(BLOCK, 0, side * 0.46, 0, side * 0.18, side * 0.1, side * 1.05, trim, 0, 0, 0, PI / 4);
        }
    }
    pop3();
    if lit {
        // Sparks circle whatever the beam is holding.
        for k in 10 {
            let a = k * PI / 5 + sim_time() * 5;
            shape3(GEM, t.x + (r + 2.6) * cos(a), 3 * sin(a * 2), high(t.y) + (r + 2.6) * sin(a), 1.5, 1.5, 1.5, if k % 2 == 0 { "#ffe27a" } else { "#ff9c2e" }, NEON);
        }
    }
}

// Two crackling strands from the gun to the object, plus a soft core.
fn beam(t: Thing) {
    let sx = muzzle_x() + dir_x() * 9;
    let sz = high(muzzle_y() + dir_y() * 9);
    let bx = t.x - sx;
    let bz = high(t.y) - sz;
    let d = max(hypot(bx, bz), 0.1);
    let now = sim_time();
    for strand in 3 {
        var x0 = sx;
        var z0 = sz;
        for seg in 1..9 {
            let u = seg / 8.0;
            let bend = if strand == 2 { 0.0 } else {
                sin(u * PI) * (strand * 2 - 1.0) * (2.4 + 1.6 * sin(now * 38 + u * 16 + strand * 3) + 1.1 * cos(now * 61 - u * 23))
            };
            let x1 = sx + bx * u - bz / d * bend;
            let z1 = sz + bz * u + bx / d * bend;
            rod3(x0, 3, z0, x1, 3, z1, if strand == 2 { 0.9 } else { 0.42 }, if strand == 2 { "#ffb52e" } else { "#fff0b0" }, NEON);
            x0 = x1;
            z0 = z1;
        }
    }
    lamp(t.x, 16, high(t.y) + 4, 24);
}

fn player() {
    let m = w.me;
    push3(m.x, 0, high(m.y), if w.face > 0 { -1.0 } else { 1.0 }, 0, 0, 0.94);
    bot3(m.x * 0.55, "#3fe0c4");
    pop3();
    // The gun, turned to the aim.
    let kick = clamp(1 - (sim_time() - w.shot) / 0.25, 0.0, 1.0) * (if w.shot > -50 { 1.0 } else { 0.0 });
    let a = atan2(dir_y(), dir_x());
    push3(muzzle_x() - dir_x() * kick * 3, 4.6, high(muzzle_y()), 0, 0, a);
    let hot = w.held >= 0;
    shape3(ROUND, 0, 0, 0, 9, 4.4, 4.6, "#ff8a2e", METAL);
    shape3(ROUND, -3.6, 0, 0, 3, 5, 5.4, "#3a2f7c", METAL);
    shape3(BALL, 1, 1.8, 0.4, 3, 2, 3, "#fff0b0", NEON);
    for k in 3 {
        // Three claws open while it is pulling.
        push3(4, 0, 0, 0, k * 2.094);
        rod3(0, 0, 1.4, 3, 0, if hot { 3.8 } else { 2.6 }, 0.7, "#dfe4ff", METAL);
        rod3(3, 0, if hot { 3.8 } else { 2.6 }, 6, 0, if hot { 2.8 } else { 1.6 }, 0.6, "#dfe4ff", METAL);
        pop3();
    }
    let core = if hot { 3.6 + 0.8 * sin(sim_time() * 24) } else { 2.4 };
    shape3(BALL, 5.2, 0, 0, core, core, core, "#ffd86a", NEON);
    pop3();
}

export "gravity-gun" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let spring = toggle("spring");
    let stiff = number_control("stiffness", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { reset_world(); }
    for i in steps {
        step(tick(replay()), spring, stiff);
    }

    cargo_deck(time);
    barricade();
    target_disc();
    for i in 4 { draw_thing(w.things[i], i == w.held); }
    if w.held >= 0 { beam(w.things[w.held]); }
    player();

    // The hold point, a ring in the air where the object should end up.
    let hx = hold_x();
    let hz = high(hold_y());
    push3(hx, 6, hz, 0, PI / 2);
    for k in 12 {
        let a = k * PI / 6 + time;
        shape3(GEM, 3.6 * cos(a), 3.6 * sin(a), 0, 1.1, 1.1, 1.1, if w.held >= 0 { "#ffffff" } else { "#8ff4ff" }, NEON);
    }
    pop3();

    // The launch: an expanding ring of sparks at the muzzle.
    let age = sim_time() - w.shot;
    if age >= 0 && age < 0.32 {
        let f = 1.0 - age / 0.32;
        let x = w.shot_x + dir_x() * 10;
        let z = high(w.shot_y + dir_y() * 10);
        lamp(x, 12, z, 50 * f);
        shape3(BALL, x, 5, z, 15 * f, 10 * f, 15 * f, "#fff0b0", NEON);
        for k in 14 {
            let a = k * PI / 7;
            shape3(GEM, x + (5 + age * 80) * cos(a), 5, z + (5 + age * 80) * sin(a), 2, 2, 5 * f, "#ffa32e", NEON, 0, 0, PI / 2 - a);
        }
    }
    pop3();
    finish3();

    if w.held >= 0 {
        // The spring itself, from the hold point to the object.
        let t = w.things[w.held];
        line_w(on_screen(0, hx, 6, hz), on_screen(1, hx, 6, hz), on_screen(0, t.x, 6, high(t.y)), on_screen(1, t.x, 6, high(t.y)), "#ffffff", 0.9, 1.8, 1.4);
    }
    round_rect(3, 3, 66, 9.4, 3, "rgba(44,26,110,0.92)");
    label(if spring { "SPRING CARRY" } else { "SNAPPED IN PLACE" }, 7, 5.6, if spring { "#ffe27a" } else { "#ff8fa8" }, 4.4);
    if spring { label_number(stiff, 0, 65, 5.6, WHITE, 4.4, 2); }
}
