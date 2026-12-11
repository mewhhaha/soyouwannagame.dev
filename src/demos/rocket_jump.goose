namespace rocket_jump_lesson;
import stage;
import kit;
import std;
import math;

// An explosion pushes everything near it, away from the blast, and harder the closer it is.
// Nothing in that rule knows who fired the rocket. Fire at your own feet and you are one of
// the things being pushed.

let LOOP = 7.0;
let RUN = 60.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let PUSH = 560.0;        // speed given to something standing right in the blast
let HURT = 60.0;         // damage to something standing right in the blast
let FLIGHT = 260.0;      // rocket speed

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { 110, 38, 50, 62 }, Solid { 160, -200, 40, 300 }, Solid { -40, -200, 40, 300 }];

struct Rocket { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false }
struct World {
    hero: Body = Body { x: 88, y: 78 },
    barrel: Body = Body { x: 28, y: 78, w: 7, h: 7 },
    face: f64 = -1,
    health: f64 = 100,
    cooldown: f64 = 0,
    rocket: Rocket = Rocket {},
    // The last blast: where, when, and what it did to the player.
    bx: f64 = 0, by: f64 = 0, born: f64 = -9, ix: f64 = 0, iy: f64 = 0, hx: f64 = 0, hy: f64 = 0,
    gem: bool = true,
    t: f64 = 0,
}
var w = World {};

// The trick. Everything inside the radius gets a push along the line from the blast to its
// middle, scaled by how close it is. Returns how close it was and the push it got.
fn blast_push(b: Body&, x: f64, y: f64, radius: f64, power: f64) -> f64, f64, f64 {
    let cx = b.x;
    let cy = b.y - b.h / 2;
    let d = max(0.5, hypot(cx - x, cy - y));
    if d >= radius { return 0.0, 0.0, 0.0; }
    let near = 1 - d / radius;
    b.vx += (cx - x) / d * near * power;
    b.vy += (cy - y) / d * near * power;
    return near, (cx - x) / d * near * power, (cy - y) / d * near * power;
}

fn explode(x: f64, y: f64, radius: f64, selfpush: f64, hurts: bool) {
    w.bx = x;
    w.by = y;
    w.born = w.t;
    w.hx = w.hero.x;
    w.hy = w.hero.y - w.hero.h / 2;
    let near, ix, iy = blast_push(w.hero, x, y, radius, PUSH * selfpush);
    w.ix = ix;
    w.iy = iy;
    if hurts { w.health = max(0.0, w.health - near * HURT); }
    blast_push(w.barrel, x, y, radius, PUSH * 1.3);
    w.rocket.live = false;
}

// Nobody playing: walk to a spot, face away from the ledge, fire at the ground, run for the
// ledge. If it did not work, try again.
fn pilot() -> Input {
    let h = w.hero;
    if h.y < 60 {
        return Input { x: if h.x < 138 { 1.0 } else { 0.0 } };
    }
    if w.t < 1.0 { return Input { x: if h.x > 46 { -1.0 } else { -0.02 } }; }
    let phase = (w.t - 1.0) % 1.3;
    if phase < 0.2 { return Input { x: -0.02 }; }
    if phase < 0.26 { return Input { action: true }; }
    return Input { x: 1 };
}

fn step(ctrl: Pad, radius: f64, selfpush: f64, hurts: bool) {
    var h .= w.hero;
    let alive = w.health > 0;
    let x = if alive { ctrl.x } else { 0.0 };
    if abs(x) > 0.01 { w.face = sign(x); }
    let grip = if h.ground { 900.0 } else { 100.0 };
    h.vx = approach(h.vx, x * RUN, grip * STEP);
    if alive && ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    w.cooldown -= STEP;
    if alive && ctrl.action_pressed && w.cooldown <= 0 {
        // Level, diagonal or straight down, from what the arrows say.
        let tilt = if ctrl.y > 0.5 { 1.45 } else if ctrl.y < -0.5 { 0.2 } else { 1.1 };
        w.rocket = Rocket { h.x + w.face * 3, h.y - 14, w.face * cos(tilt) * FLIGHT, sin(tilt) * FLIGHT, true };
        w.cooldown = 0.6;
    }
    if w.rocket.live {
        let r = w.rocket;
        w.rocket.x = r.x + r.vx * STEP;
        w.rocket.y = r.y + r.vy * STEP;
        if w.rocket.y >= 78 {
            explode(w.rocket.x, 78, radius, selfpush, hurts);
        } else if w.rocket.x >= 110 && w.rocket.y >= 38 {
            explode(110, w.rocket.y, radius, selfpush, hurts);
        } else if w.rocket.x < -4 || w.rocket.y < -20 {
            w.rocket.live = false;
        }
    }
    move_body(h, LEVEL[..], STEP);

    var c .= w.barrel;
    c.vy += GRAVITY * STEP;
    if c.ground { c.vx = approach(c.vx, 0.0, 300 * STEP); }
    move_body(c, LEVEL[..], STEP);
    if c.x < 2 || c.x > 158 { c.vx = -c.vx * 0.5; c.x = clamp(c.x, 2.0, 158.0); }

    if w.gem && h.x > 134 && h.y < 60 { w.gem = false; }
    w.t += STEP;
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    let len = hypot(dx, dy);
    if len < 1 { return; }
    let ux = dx / len;
    let uy = dy / len;
    line(x, y, x + dx, y + dy, color);
    line(x + dx, y + dy, x + dx - ux * 3 + uy * 2, y + dy - uy * 3 - ux * 2, color);
    line(x + dx, y + dy, x + dx - ux * 3 - uy * 2, y + dy - uy * 3 + ux * 2, color);
}

export "rocket-jump" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let selfpush = number_control("push", 1);
    let radius = number_control("radius", 30);
    let hurts = toggle("hurt");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        if playing() && w.t >= LOOP { w = World {}; }
        step(tick(pilot()), radius, selfpush, hurts);
    }

    draw_image("bg/furnace.webp");
    draw_solids(LEVEL[..], "rust");
    if w.gem {
        let bob = sin(w.t * 4) * 1.2;
        quad(140, 28 + bob, 143, 31 + bob, 140, 34 + bob, 137, 31 + bob, GOLD);
    }

    // The blast: a flash that grows to the radius, and the radius left behind as a ring.
    let age = w.t - w.born;
    if age >= 0 && age < 1.4 {
        let grow = min(1.0, age / 0.12);
        opacity(0.7 * max(0.0, 1 - age / 0.35));
        ell(w.bx, w.by, radius * grow, radius * grow, SUN);
        opacity(1);
        ring(w.bx, w.by, radius, WHITE, 2, 2);
        label("blast radius", w.bx, w.by - radius - 6, WHITE, 4, 1);
        // The push on the player, from where they stood when it went off.
        if age < 1.0 {
            line(w.bx, w.by, w.hx, w.hy, WHITE, 1, 2);
            arrow(w.hx, w.hy, w.ix * 0.12, w.iy * 0.12, MAG);
            if hypot(w.ix, w.iy) > 40 { label("push", w.hx - 3, w.hy + 4, MAG, 4, 2); }
        }
    }

    // The barrel is pushed by the same blast.
    let c = w.barrel;
    rect(c.x - 3.5, c.y - 7, 7, 7, "#b0583a");
    rect(c.x - 3.5, c.y - 5, 7, 1.2, "#7c3a28");

    if w.rocket.live {
        let r = w.rocket;
        line(r.x, r.y, r.x - r.vx * 0.03, r.y - r.vy * 0.03, SUN);
        ell(r.x, r.y, 1.4, 1.4, WHITE);
    }

    let h = w.hero;
    let pose = if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    actor(h.x, h.y, pose, 2, if w.health > 0 { "base" } else { "white" }, "pilot", w.face < 0);

    // Health.
    rect(100, 5, 54, 5, "#1b1b22");
    rect(101, 6, 52 * w.health / 100, 3, if w.health > 30 { MOSS } else { RED });
    label("health", 154, 12, WHITE, 4, 2);
    signal_jump(clock.prev.jump);
}
