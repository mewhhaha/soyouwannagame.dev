namespace screen_wrap_lesson;
import stage;
import kit;
import std;
import math;

// A wrap-around screen is a torus: leave one edge and come back on the opposite one. Moving
// the centre across the edge is the easy half. The hard half is the object that sits ON the
// edge. Draw it at every position it overlaps, and measure distances the short way around.

let W = 160.0;
let H = 100.0;
let LOOP = 15.0;
let TURN = 3.4;          // radians per second
let THRUST = 40.0;
let TOP_SPEED = 36.0;
let SHIP_R = 4.5;
let SIZE = 1.4;        // how much bigger than the base outline the ship is drawn
let ROCKS = 5;

struct Rock { x: f64, y: f64, vx: f64, vy: f64, r: f64, ang: f64, spin: f64, flash: f64 = -9 }

struct World {
    x: f64 = 20, y: f64 = 57.6, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0,
    burn: f64 = 0, flash: f64 = -9,
    rocks: Rock[5] = [
        Rock { x: 6, y: 34, vx: -1.2, vy: 1.5, r: 13, ang: 0.3, spin: 0.25 },
        Rock { x: 155, y: 93, vx: 1.2, vy: 1, r: 12, ang: 1.0, spin: -0.25 },
        Rock { x: 80, y: 3, vx: -2.5, vy: -1.5, r: 10, ang: 2.0, spin: 0.35 },
        Rock { x: 104, y: 24, vx: -5, vy: 2, r: 7, ang: 0.0, spin: -0.4 },
        Rock { x: 45, y: 78, vx: 5, vy: -4, r: 5, ang: 0.8, spin: 0.6 },
    ],
}
var w = World {};

// Wrap a coordinate into 0..size.
fn wrap(v: f64, size: f64) -> f64 {
    var r = v % size;
    if r < 0 { r += size; }
    return r;
}

// The shortest way from a to b, going across the edge when that is nearer.
fn gap(a: f64, b: f64, size: f64) -> f64 {
    let d = b - a;
    return d - size * round(d / size);
}

// A scripted pilot: fly across the right edge into a rock, turn around, then cross the top.
fn replay() -> Input {
    let t = sim_time();
    if t < 1.2 { return Input { y: -1 }; }
    if t < 5.0 { return Input {}; }
    if t < 6.0 { return Input { x: 1 }; }
    if t < 6.9 { return Input { y: -1 }; }
    if t < 8.5 { return Input {}; }
    if t < 9.2 { return Input { x: -1 }; }
    if t < 10.4 { return Input { y: -1 }; }
    return Input {};
}

fn step(ctrl: Pad) {
    w.ang += ctrl.x * TURN * STEP;
    w.burn = 0;
    if ctrl.y < -0.5 {
        w.vx += cos(w.ang) * THRUST * STEP;
        w.vy += sin(w.ang) * THRUST * STEP;
        w.burn = 1;
    }
    let speed = hypot(w.vx, w.vy);
    if speed > TOP_SPEED {
        w.vx = w.vx / speed * TOP_SPEED;
        w.vy = w.vy / speed * TOP_SPEED;
    }
    // Move, then wrap the centre. The centre is always on the screen.
    w.x = wrap(w.x + w.vx * STEP, W);
    w.y = wrap(w.y + w.vy * STEP, H);

    for i in ROCKS {
        var r .= w.rocks[i];
        r.x = wrap(r.x + r.vx * STEP, W);
        r.y = wrap(r.y + r.vy * STEP, H);
        r.ang += r.spin * STEP;
    }
}

// Bump the ship against every rock. `seamless` measures the short way around the screen;
// without it, only the rock's picture inside the screen can be hit.
fn collide(seamless: bool) {
    for i in ROCKS {
        var r .= w.rocks[i];
        var dx = r.x - w.x;
        var dy = r.y - w.y;
        if seamless {
            dx = gap(w.x, r.x, W);
            dy = gap(w.y, r.y, H);
        }
        let d = hypot(dx, dy);
        if d < r.r + SHIP_R && d > 0.01 {
            let nx = dx / d;
            let ny = dy / d;
            r.vx = nx * 22.0 + r.vx * 0.3;
            r.vy = ny * 22.0 + r.vy * 0.3;
            w.vx = -nx * 30.0 + w.vx * 0.3;
            w.vy = -ny * 30.0 + w.vy * 0.3;
            r.x = wrap(r.x + nx * (r.r + SHIP_R - d), W);
            r.y = wrap(r.y + ny * (r.r + SHIP_R - d), H);
            r.flash = sim_time();
            w.flash = sim_time();
        }
    }
}

// ---- the picture ----
// The camera looks straight down from far away, so the edges of the picture are the edges of the
// world and the two halves of a wrapped object fit together.
fn space(time: f64) {
    for i in 170 {
        let r = 0.5 + 0.9 * scenic_seed(i + 700);
        let z = -60 - 200 * scenic_seed(i + 300);
        shape3(GEM, -20 + 200 * scenic_seed(i), -20 + 140 * scenic_seed(i + 250), z, r, r, r, if i % 5 == 0 { "#ffd7a0" } else { "#b6dafe" }, NEON);
    }
    shape3(BALL, 118, 30, -190, 46, 46, 46, "#4a3f96", PLANET, time * 0.02);
    push3(118, 30, -190, 0.4, 0.5, 0.25);
    hoop3(0, 0, 0, 33, 1.2, "#8f76c8");
    hoop3(0, 0, 0, 37, 0.8, "#6a58b0");
    pop3();
    shape3(BALL, 22, 82, -170, 20, 20, 20, "#e07b5a", PLANET, time * 0.05);
}

// A boulder made of lumps, so its outline is uneven.
fn draw_rock(i: i64, r: Rock, x: f64, y: f64, color: const u8[:]) {
    push3(x, y, 0, r.ang, r.ang * 0.4, 0);
    shape3(ROCK, 0, 0, 0, r.r * 1.9, r.r * 1.75, r.r * 1.7, color, GRAIN);
    for k in 6 {
        let a = k * 1.047 + scenic_seed(i * 9 + k);
        let d = r.r * 0.56;
        let q = r.r * (0.75 + 0.35 * scenic_seed(i * 5 + k + 30));
        shape3(ROCK, d * cos(a), d * sin(a), r.r * 0.25 * sin(k * 2.0), q, q, q, color, GRAIN, a);
    }
    // Ore in the cracks.
    for k in 3 { shape3(GEM, r.r * 0.55 * cos(k * 2.1 + i), r.r * 0.55 * sin(k * 2.1 + i), r.r * 0.72, r.r * 0.2, r.r * 0.2, r.r * 0.24, "#6be7ff", NEON); }
    pop3();
}

fn draw_ship(x: f64, y: f64, ang: f64, burn: bool, color: const u8[:], t: f64) {
    push3(x, y, 0, ang, 0, 0, SIZE);
    shape3(ROUND, 0, 0, 0, 7, 2.6, 2.2, "#eef2ff");
    shape3(CONE, 4.6, 0, 0, 2.5, 2.1, 3.4, color, 0, 0, 0, PI / 2);
    shape3(BALL, 1, 0, 1, 3, 1.8, 1.6, "#2b6fd0", METAL);
    for k in 2 {
        let s = k * 2 - 1;
        shape3(WEDGE, -1.6, s * 2.6, 0, 4, 3.4, 0.7, color, 0, 0);
        rod3(-3.6, s * 1.5, 0, -1, s * 1.5, 0, 0.75, "#59617f", METAL);
        rod3(-0.4, s * 4, 0, 2.6, s * 4, 0, 0.3, "#ffd447", METAL);
        if burn {
            let len = 3 + 1.4 * sin(t * 80 + k);
            shape3(CONE, -3.8 - len / 2, s * 1.5, 0, 1.6, 1.6, len, "#ff8a2e", NEON, 0, 0, -PI / 2);
            shape3(CONE, -3.8 - len / 4, s * 1.5, 0, 0.9, 0.9, len / 2, "#fff0a0", NEON, 0, 0, -PI / 2);
        }
    }
    pop3();
}

export "screen-wrap" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let seamless = toggle("seamless");
    let reveal = toggle("reveal");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()));
        collide(seamless);
    }

    scene3(time, 0, PI / 2, 1, "#0a0d2c", "#1d1450", 80, 50, 0, 900);
    space(time);

    let t = sim_time();
    for i in ROCKS {
        let r = w.rocks[i];
        let hot = t - r.flash < 0.25;
        for ox in -1..2 {
            for oy in -1..2 {
                if !seamless && (ox != 0 || oy != 0) { continue; }
                let x = r.x + ox * W;
                let y = r.y + oy * H;
                if x + r.r * 1.2 < 0 || x - r.r * 1.2 > W || y + r.r * 1.2 < 0 || y - r.r * 1.2 > H { continue; }
                let copy = reveal && (ox != 0 || oy != 0);
                draw_rock(i, r, x, y, if hot { "#ff5d6c" } else if copy { "#3fd9a8" } else { "#a9927f" });
            }
        }
    }
    for ox in -1..2 {
        for oy in -1..2 {
            if !seamless && (ox != 0 || oy != 0) { continue; }
            let x = w.x + ox * W;
            let y = w.y + oy * H;
            if x + 10 < 0 || x - 10 > W || y + 10 < 0 || y - 10 > H { continue; }
            let copy = reveal && (ox != 0 || oy != 0);
            let hot = t - w.flash < 0.25;
            draw_ship(x, y, w.ang, w.burn > 0, if hot { "#ff3b4e" } else if copy { "#2fe0a8" } else { "#ff7a3c" }, t);
        }
    }

    finish3();

    opacity(0.8);
    round_rect(3, 88, if seamless { 82.0 } else { 86.0 }, 9, 2.4, "#0d1130");
    opacity(1);
    label(if seamless { "drawn on both sides" } else { "teleports at the edge" }, 7, 90.4, if seamless { MINT } else { SUN }, 4.2);
}
