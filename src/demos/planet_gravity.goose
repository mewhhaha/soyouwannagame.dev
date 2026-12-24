namespace planet_gravity_lesson;
import stage;
import kit;
import std;
import math;

// Gravity on little round worlds, as in Super Mario Galaxy.
// There is no global "down". Every frame the explorer finds the planet whose surface is
// nearest and falls toward its centre. Walking travels around the sphere, jumping launches
// along local "up", and the camera glides to keep "up" pointing to the top of the screen.

let LOOP = 10.0;
let WALK = 46.0;
let JUMP = 118.0;
let ZOOM = 1.0;

// Four miniature planetoids in a ring: x, y, radius.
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

// ---- The little worlds. The planets lie on the stage plane and the camera looks straight down,
// so the simulation's x and y are the miniature's x and y, and "up" is a direction in that plane. ----

// Stand something on a planet. a is where on the rim, and lean tips it toward the camera.
// Inside, z is height above the surface.
fn stand(i: i64, a: f64, lean: f64, size: f64) {
    push3(PX[i], PY[i], 0, a + PI / 2);
    push3(0, 0, 0, 0, PI / 2 - lean);
    push3(0, 0, PR[i] - 0.4, 0, 0, 0, size);
}
fn stood() { pop3(); pop3(); pop3(); }

fn planet_ball(i: i64) {
    let r = PR[i];
    let ground = ["#6fe07a", "#c9f4ff", "#ffc060", "#c79bff"][i];
    let spot = ["#4cc4f4", "#8fdcff", "#ff9a5a", "#a873f0"][i];
    shape3(BALL, PX[i], PY[i], 0, r * 2, r * 2, r * 2, ground);
    // Ponds, ice sheets, dunes and craters: flattened balls set into the surface.
    for k in 9 {
        let a = hash(i + 3, k) * 6.283 + k * 0.7;
        stand(i, a, 0.25 + 1.2 * hash(k, i + 7), 1);
        let d = 5 + 5 * hash(i, k + 9);
        shape3(BALL, 0, 0, -0.2, d, d * 0.85, 1.6, spot, if i == 0 { METAL } else { 0.0 });
        stood();
    }
}

fn flower(c: const u8[:]) {
    rod3(0, 0, 0, 0, 0, 2.4, 0.3, "#2f9a56");
    for k in 5 { shape3(ROCK, 1.1 * cos(k * 1.257), 1.1 * sin(k * 1.257), 2.6, 1.3, 1.3, 0.8, c); }
    shape3(ROCK, 0, 0, 3, 1, 1, 1, "#ffe27a");
}

fn landmarks(i: i64) {
    let count = 15;
    for k in count {
        let a = k * 6.283 / count + 0.5 * hash(i, k);
        let lean = if k % 2 == 0 { 0.12 } else { 0.55 + 0.6 * hash(k, i) };
        let size = 0.75 + 0.35 * hash(k, i + 4);
        stand(i, a, lean, size);
        if i == 0 {
            if k == 9 { lodge3(0, 0, 0, 0.62, "#ff5f7c"); }
            else if k % 3 == 0 { pine3(0, 0, 0, 0.62); }
            else { flower(["#ff8fc0", "#ffffff", "#ffb02e"][k % 3]); }
        } else if i == 1 {
            shape3(GEM, 0, 0, 2.6, 3, 3, 9, "#7fdcff", METAL, k);
            shape3(GEM, 2, 0.6, 1.4, 2, 2, 5.4, "#ffffff", METAL, k, 0, 0.4);
        } else if i == 2 {
            if k % 3 == 0 {
                rod3(0, 0, 0, 0, 0, 6.4, 1.2, "#3fae5e");
                shape3(BALL, 0, 0, 6.6, 2.5, 2.5, 2.6, "#3fae5e");
                rod3(0, 0, 3, 2.6, 0, 3.4, 0.8, "#57c874");
                rod3(2.6, 0, 3.4, 2.6, 0, 5.4, 0.8, "#57c874");
                shape3(ROCK, 0, 0, 8, 1.7, 1.7, 1.2, "#ff6f9c");
            } else { shape3(ROCK, 0, 0, 0.8, 4, 3.4, 3.4, if k % 2 == 0 { "#f08050" } else { "#ffdc9a" }, 0, k); }
        } else {
            rod3(0, 0, 0, 0, 0, 3.4, 0.9, "#fff4e4");
            shape3(BALL, 0, 0, 3.8, 5.8, 5.8, 4, if k % 2 == 0 { "#ff5f94" } else { "#ffb02e" });
            for n in 4 { shape3(ROCK, 1.8 * cos(n * 1.57 + 0.6), 1.8 * sin(n * 1.57 + 0.6), 5, 1.2, 1.2, 0.8, "#fff4e4"); }
        }
        stood();
    }
}

// The explorer: a rabbit in a space suit. Its ears swing behind however it is moving.
fn rabbit(h: Hero, time: f64) {
    let u = up_of(h);
    let rise = if h.ground { 0.0 } else { h.vx * u[0] + h.vy * u[1] };
    let phase = if h.ground { atan2(h.y - PY[h.planet], h.x - PX[h.planet]) * PR[h.planet] * 0.62 } else { 0.0 };
    let moving = h.ground && abs(h.speed) > 4;
    push3(h.x, h.y, 7, camera_angle(h));
    push3(0, 0, 0, 0, PI / 2);
    push3(0, 0, 0, if h.face > 0 { 0.55 } else { PI - 0.55 }, 0, 0, 1.06);
    let hop = if moving { 0.8 * abs(sin(phase)) } else { 0.0 };
    let suit = "#ff8a3c";
    for k in 2 {
        let s = k * 2 - 1.0;
        let step = if moving { sin(phase) * s } else { 0.0 };
        let lift = if h.ground { max(0.0, cos(phase) * s) * abs(step) } else { 0.8 };
        shape3(ROUND, step * 2.2 + 1, s * 1.9, 1 + lift, 5, 3, 2, "#ffffff");
        rod3(0, s * 1.6, 4 + hop, step * 2, s * 1.9, 1.6 + lift, 1.1, suit);
        // Arms: up in a jump, swinging in a walk.
        if h.ground { rod3(0, s * 3, 7 + hop, -step * 2.6 + 0.8, s * 3.9, 4.4 + hop, 1, suit); }
        else { rod3(0, s * 3, 7, 1.6, s * 4.4, 11, 1, suit); }
    }
    shape3(BALL, 0, 0, 5.8 + hop, 7, 7.4, 7, suit);
    shape3(BALL, 1.2, 0, 5.8 + hop, 6, 4.8, 4.8, "#fff4e4");
    shape3(ROUND, -3.8, 0, 6.8 + hop, 2.8, 5, 5.4, "#5b6fe0");
    shape3(DRUM, 0, 0, 8.8 + hop, 6.4, 6.4, 1.3, "#ffd23c", METAL);
    push3(0.3, 0, 12.4 + hop);
    shape3(BALL, 0, 0, 0, 8.6, 9, 7.8, "#ffffff");
    shape3(BALL, 3.6, 0, -1.1, 3, 4, 2.8, "#ffe6ee");
    shape3(BALL, 5, 0, -0.3, 0.9, 1.4, 1, "#ff6f9c");
    let blink = if (time * 0.4) % 1 < 0.04 { 0.3 } else { 1.0 };
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 3.6, s * 2.1, 0.9, 1.1, 1.4, 2 * blink, "#2a1c4a");
        let swing = clamp(rise * 0.008, -0.8, 0.9) + (if moving { 0.25 + 0.16 * sin(phase * 2 + k) } else { 0.06 * sin(time * 3 + k) });
        push3(-0.4, s * 2, 3, 0, 0, -swing);
        shape3(BALL, 0, 0, 4, 2, 3, 8.6, "#ffffff");
        shape3(BALL, 0.8, 0, 4, 1.2, 1.8, 6.4, "#ffa3c4");
        pop3();
    }
    pop3();
    if !h.ground && rise > 0 {
        // A puff of jet flame on the way up.
        for k in 2 { shape3(CONE, -3.8, k * 3 - 1.5, 2.6, 2, 2, 4 + sin(time * 50 + k), "#ffc02e", NEON, 0, PI); }
    }
    pop3();
    pop3();
    pop3();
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

    // The camera looks straight down. Turning it is the same as turning the world the other way.
    scene3(time, 0, PI / 2, ZOOM, "#1c1450", "#7a3aa8", 80, 53, 0, 420);
    push3(80, 53, 0, -w.cam_turn);
    push3(-w.cam_x, -w.cam_y, 0);
    for i in 140 {
        let r = (0.5 + hash(i, 11) * 0.9) * (0.8 + 0.3 * sin(time * (2.2 + hash(i, 5) * 3.0) + i));
        shape3(GEM, star_x[i], star_y[i], -70, r, r, r, if i % 7 == 0 { "#ffe082" } else if i % 5 == 0 { "#96e6ff" } else { "#e4dcff" }, NEON);
    }
    for i in 4 {
        planet_ball(i);
        landmarks(i);
        // Star bits circle each planet.
        for b in 3 {
            let a = time * (0.65 + i * 0.12) + b * 2.094 + i * 1.3;
            shape3(GEM, PX[i] + cos(a) * (PR[i] + 13), PY[i] + sin(a) * (PR[i] + 13), 6 * sin(a * 2), 2.4, 2.4, 3, ["#ffd94a", "#62e2ff", "#ff70b8"][b], NEON, time * 3);
        }
    }
    let h = w.hero;
    let u = up_of(h);
    // A dotted ring marks the planet whose gravity is pulling.
    let reach = PR[h.planet] + 17 + 0.8 * sin(time * 4.5);
    for k in 48 {
        let a = k * PI / 24 + time * 0.2;
        shape3(GEM, PX[h.planet] + reach * cos(a), PY[h.planet] + reach * sin(a), 0, 1.1, 1.1, 1.1, "#8ff4ff", NEON);
    }
    if !h.ground {
        // The pull itself, from the rabbit toward the planet's centre.
        push3(h.x - u[0] * 3, h.y - u[1] * 3, 9, atan2(-u[1], -u[0]));
        rod3(0, 0, 0, 9, 0, 0, 0.9, "#ffd23c", NEON);
        shape3(CONE, 11, 0, 0, 5, 5, 5, "#ffd23c", NEON, 0, 0, PI / 2);
        pop3();
    }
    rabbit(h, time);
    pop3();
    pop3();
    finish3();

    round_rect(3, 3, 60, 9.4, 3, "rgba(44,26,110,0.92)");
    label(if h.ground { "WALKING" } else { "FALLING TO" }, 7, 5.6, if h.ground { "#8ff4ff" } else { "#ffd23c" }, 4.4);
    label(["MEADOW", "ICE", "DESERT", "SHROOM"][h.planet], 59, 5.6, WHITE, 4.4, 2);
}
