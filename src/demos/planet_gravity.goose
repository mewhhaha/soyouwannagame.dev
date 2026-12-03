namespace planet_gravity_lesson;
import stage;
import kit;
import std;
import math;

// Tiny planets. There is no "down" in this world. Each frame the character looks for the planet
// whose surface is nearest and falls toward that planet's centre. "Up" is whatever points away
// from that centre. Walking goes round the planet, a jump goes along "up", and the camera turns
// so that "up" is up on the screen.

let LOOP = 10.0;
let WALK = 46.0;
let JUMP = 118.0;
let ZOOM = 1.0;

// Four planets in a ring: x, y, radius.
let PX = [50.0, 112.0, 155.0, 98.0];
let PY = [70.0, 36.0, 88.0, 118.0];
let PR = [24.0, 15.0, 18.0, 14.0];

struct Hero {
    x: f64 = 50, y: f64 = 46, vx: f64 = 0, vy: f64 = 0,
    planet: i64 = 0, ground: bool = true, speed: f64 = 0, face: f64 = 1,
}
struct World { hero: Hero = Hero {}, cam_x: f64 = 50, cam_y: f64 = 40, cam_turn: f64 = 0 }
var w = World {};

var star_x: f64[140] = [0.0; 140];
var star_y: f64[140] = [0.0; 140];

fn hash(i: i64, k: i64) -> f64 {
    return ((i * 7919 + k * 104729 + i * k * 31) % 997) / 997.0;
}

// The planet whose surface is nearest to a point.
fn nearest(x: f64, y: f64) -> i64 {
    var best = 0;
    var best_d = 1000000.0;
    for i in 4 {
        let d = hypot(x - PX[i], y - PY[i]) - PR[i];
        if d < best_d { best_d = d; best = i; }
    }
    return best;
}

// Which way is up for the character: away from the centre of its planet.
fn up_of(h: Hero) -> f64[2] {
    let dx = h.x - PX[h.planet];
    let dy = h.y - PY[h.planet];
    let d = max(hypot(dx, dy), 0.001);
    return [dx / d, dy / d];
}

fn camera_angle(h: Hero) -> f64 {
    let u = up_of(h);
    return atan2(u[0], -u[1]);
}

fn step(ctrl: Pad, gravity: f64, follow: bool) {
    var h .= w.hero;
    if h.ground {
        // On the ground: walk round the planet, and jump along "up".
        let r = PR[h.planet];
        h.speed = approach(h.speed, ctrl.x * WALK, 600 * STEP);
        if ctrl.x != 0 { h.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
        let a = atan2(h.y - PY[h.planet], h.x - PX[h.planet]) + h.speed * STEP / r;
        h.x = PX[h.planet] + cos(a) * r;
        h.y = PY[h.planet] + sin(a) * r;
        if ctrl.jump_pressed {
            h.vx = cos(a) * JUMP - sin(a) * h.speed * 0.6;
            h.vy = sin(a) * JUMP + cos(a) * h.speed * 0.6;
            h.ground = false;
        }
    } else {
        // In the air: pulled toward whichever planet is nearest right now.
        h.planet = nearest(h.x, h.y);
        let dx = h.x - PX[h.planet];
        let dy = h.y - PY[h.planet];
        let d = max(hypot(dx, dy), 0.001);
        let ux = dx / d;
        let uy = dy / d;
        h.vx += (-ux * gravity - uy * ctrl.x * 40) * STEP;
        h.vy += (-uy * gravity + ux * ctrl.x * 40) * STEP;
        h.x += h.vx * STEP;
        h.y += h.vy * STEP;
        if ctrl.x != 0 { h.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
        let nd = hypot(h.x - PX[h.planet], h.y - PY[h.planet]);
        if nd <= PR[h.planet] && h.vx * ux + h.vy * uy < 0 {
            // Landed: stand on the surface and keep the sideways speed.
            let nx = (h.x - PX[h.planet]) / nd;
            let ny = (h.y - PY[h.planet]) / nd;
            h.speed = clamp(-h.vx * ny + h.vy * nx, -WALK, WALK);
            h.x = PX[h.planet] + nx * PR[h.planet];
            h.y = PY[h.planet] + ny * PR[h.planet];
            h.vx = 0;
            h.vy = 0;
            h.ground = true;
        }
    }
    if hypot(h.x - PX[h.planet], h.y - PY[h.planet]) > 140 {
        w.hero = Hero {};
    }

    // The camera follows, a little late, and turns so that up is up.
    let u = up_of(h);
    w.cam_x += (h.x + u[0] * 8 - w.cam_x) * min(1.0, 5 * STEP);
    w.cam_y += (h.y + u[1] * 8 - w.cam_y) * min(1.0, 5 * STEP);
    let want = if follow { camera_angle(h) } else { 0.0 };
    w.cam_turn += wrap_angle(want - w.cam_turn) * min(1.0, 6 * STEP);
}

// Nobody playing: go round the ring. Walk to the point on this planet that faces the next one,
// then jump straight up.
fn replay() -> Input {
    let h = w.hero;
    if !h.ground { return Input {}; }
    let next = (h.planet + 1) % 4;
    let facing = atan2(PY[next] - PY[h.planet], PX[next] - PX[h.planet]);
    let here = atan2(h.y - PY[h.planet], h.x - PX[h.planet]);
    let off = wrap_angle(facing - here);
    if abs(off) < 0.07 { return Input { jump: true }; }
    return Input { x: if off > 0 { 1.0 } else { -1.0 } };
}

// ---- drawing ----

fn draw_planet(i: i64) {
    let x = PX[i];
    let y = PY[i];
    let r = PR[i];
    // The soft glow of its air.
    ell(x, y, r + 7, r + 7, "#ffffff0c");
    ell(x, y, r + 3.5, r + 3.5, "#ffffff10");
    let crust = if i == 0 { "#3ed598" } else if i == 1 { "#cfeeff" } else if i == 2 { "#f0a050" } else { "#b08ae8" };
    let soil = if i == 0 { "#7c4c3a" } else if i == 1 { "#6fa8ff" } else if i == 2 { "#b0663a" } else { "#6a4aa8" };
    let core = if i == 0 { "#5a3a30" } else if i == 1 { "#4a7ad0" } else if i == 2 { "#8a4a2c" } else { "#4c3688" };
    ell(x, y, r, r, crust);
    ell(x, y, r - 2.2, r - 2.2, soil);
    ell(x, y, r * 0.55, r * 0.55, core);
    // Things standing on the surface, each pointing away from the centre.
    let count = 7 + i;
    for k in count {
        let a = hash(i, k) * 6.283 + k * 0.9;
        save();
        translate(x + cos(a) * r, y + sin(a) * r);
        rotate(a + PI / 2);
        if i == 0 {
            // Little trees.
            quad(-0.5, 0, 0.5, 0, 0.5, -3, -0.5, -3, "#7c4c3a");
            quad(-2.6, -2.5, 2.6, -2.5, 0, -7.5 - hash(k, i) * 2.5, 0, -7.5 - hash(k, i) * 2.5, "#2c8a62");
        } else if i == 1 {
            // Crystals.
            let hgt = 3.5 + hash(k, i) * 4;
            quad(-1.3, 0, 1.3, 0, 0.4, -hgt, -0.4, -hgt, "#f3f4ff");
        } else if i == 2 {
            // Rocks.
            ell(0, -1.2, 2.2 + hash(k, i), 1.8, "#8a4a2c");
        } else {
            // Mushrooms.
            quad(-0.5, 0, 0.5, 0, 0.5, -2.5, -0.5, -2.5, "#f3f4ff");
            ell(0, -3, 2.4, 1.6, "#ff769d");
        }
        restore();
    }
}

fn draw_hero(h: Hero, time: f64) {
    let u = up_of(h);
    let turn = atan2(u[0], -u[1]);
    save();
    translate(h.x, h.y);
    rotate(turn);
    scale(1.5, 1.5);
    // The character, upright in its own frame: feet at the origin, up is negative y.
    let moving = h.ground && abs(h.speed) > 4;
    let bob = if moving { sin(time * 18) * 0.5 } else { 0.0 };
    let stretch = if !h.ground { 1.12 } else { 1.0 };
    ell(0, 0, 3.2, 0.9, "#00000044");
    rect(-2 + bob * 0.4, -2.6, 1.6, 2.6, "#2b2d44");
    rect(0.4 - bob * 0.4, -2.6, 1.6, 2.6, "#2b2d44");
    ell(0, -5.2, 3.0, 3.0 * stretch, "#ff769d");
    ell(0.3 * h.face, -8.4 - (stretch - 1) * 4, 2.6, 2.4, "#fff0d8");
    rect(h.face * 1.2 - 0.4, -9.2 - (stretch - 1) * 4, 0.9, 1.3, INK);
    rect(h.face * 0.0 - 0.4, -9.2 - (stretch - 1) * 4, 0.9, 1.3, INK);
    // A scarf that trails against the way it is going.
    quad(-h.face * 2.4, -6.2, -h.face * 5.6, -5.4 - bob, -h.face * 5.6, -4.4 - bob, -h.face * 2.4, -5.2, "#ffd447");
    restore();
}

export "planet-gravity" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let gravity = number_control("gravity", 170);
    let follow = toggle("follow");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.cam_turn = if follow { camera_angle(w.hero) } else { 0.0 };
        for i in 140 {
            star_x[i] = -110 + hash(i, 3) * 440;
            star_y[i] = -90 + hash(i, 7) * 340;
        }
    }
    for i in steps {
        step(tick(replay()), gravity, follow);
    }

    rect(0, 0, 160, 100, "#0d1030");
    // The camera: put the character in the middle, then turn the world.
    save();
    translate(80, 54);
    rotate(-w.cam_turn);
    scale(ZOOM, ZOOM);
    translate(-w.cam_x, -w.cam_y);
    for i in 140 {
        let size = 0.4 + hash(i, 11) * 0.5;
        ell(star_x[i], star_y[i], size, size, if i % 5 == 0 { "#ffd98a" } else { "#cfd6ff" });
    }
    for i in 4 { draw_planet(i); }
    // The pull: a short arrow from the character toward the centre of its planet.
    let h = w.hero;
    let u = up_of(h);
    if !h.ground {
        let tx = h.x - u[0] * 11;
        let ty = h.y - u[1] * 11;
        opacity(0.7);
        line(h.x - u[0] * 3, h.y - u[1] * 3, tx, ty, "#ffd447");
        line(tx, ty, tx + u[0] * 2.4 - u[1] * 1.8, ty + u[1] * 2.4 + u[0] * 1.8, "#ffd447");
        line(tx, ty, tx + u[0] * 2.4 + u[1] * 1.8, ty + u[1] * 2.4 - u[0] * 1.8, "#ffd447");
        opacity(1);
    }
    draw_hero(h, time);
    restore();
}
