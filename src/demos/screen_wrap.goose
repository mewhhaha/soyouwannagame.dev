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
    x: f64 = 20, y: f64 = 56, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0,
    burn: f64 = 0, flash: f64 = -9,
    rocks: Rock[5] = [
        Rock { x: 6, y: 34, vx: -1.2, vy: 1.5, r: 13, ang: 0.3, spin: 0.25 },
        Rock { x: 155, y: 93, vx: 1.2, vy: 1, r: 12, ang: 1.0, spin: -0.25 },
        Rock { x: 80, y: 3, vx: -2.5, vy: -1.5, r: 10, ang: 2.0, spin: 0.35 },
        Rock { x: 108, y: 58, vx: -6, vy: 3, r: 7, ang: 0.0, spin: -0.4 },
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
    if t < 3.5 { return Input {}; }
    if t < 4.5 { return Input { x: 1 }; }
    if t < 5.4 { return Input { y: -1 }; }
    if t < 7.3 { return Input {}; }
    if t < 8.0 { return Input { x: -1 }; }
    if t < 9.0 { return Input { y: -1 }; }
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

// ---- drawing ----

let FONT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .:-/";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 4714, 23469, 18727, 24557, 27501, 11114, 27556, 11123, 27565, 14478, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694, 0, 2, 1040, 448, 4772];

fn glyph(code: u8, x: f64, y: f64, color: const u8[:]) {
    for k in 0..FONT_CHARS.len {
        if FONT_CHARS[k] == code {
            for dot in 15 {
                if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + dot % 3, y + dot / 3, 1, 1, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, color); }
}

// A one-unit line is thick on this stage, so draw hairlines at half scale.
fn hairline(x1: f64, y1: f64, x2: f64, y2: f64, color: const u8[:]) {
    save();
    scale(0.5, 0.5);
    line(x1 * 2, y1 * 2, x2 * 2, y2 * 2, color, 0.0, 0.0);
    restore();
}

// The jagged outline of a rock: nine points whose distance from the centre wobbles.
let BUMPS = [1.0, 0.8, 1.0, 0.75, 0.95, 1.0, 0.8, 0.95, 0.85];

fn draw_rock(r: Rock, x: f64, y: f64, color: const u8[:], fill: const u8[:]) {
    for k in 9 {
        let a0 = r.ang + k * 6.2831853 / 9;
        let a1 = r.ang + (k + 1) * 6.2831853 / 9;
        let r0 = r.r * BUMPS[k];
        let r1 = r.r * BUMPS[(k + 1) % 9];
        let x0 = x + cos(a0) * r0;
        let y0 = y + sin(a0) * r0;
        let x1 = x + cos(a1) * r1;
        let y1 = y + sin(a1) * r1;
        quad(x, y, x0, y0, x1, y1, x1, y1, fill);
        hairline(x0, y0, x1, y1, color);
    }
}

fn draw_ship(x: f64, y: f64, ang: f64, burn: bool, color: const u8[:]) {
    let c = cos(ang);
    let s = sin(ang);
    // Nose, two wing tips and a notch at the back.
    let nx = x + c * 5.0 * SIZE;
    let ny = y + s * 5.0 * SIZE;
    let lx = x - c * 3.5 * SIZE - s * 3.0 * SIZE;
    let ly = y - s * 3.5 * SIZE + c * 3.0 * SIZE;
    let rx = x - c * 3.5 * SIZE + s * 3.0 * SIZE;
    let ry = y - s * 3.5 * SIZE - c * 3.0 * SIZE;
    let bx = x - c * 2.0 * SIZE;
    let by = y - s * 2.0 * SIZE;
    quad(nx, ny, lx, ly, bx, by, rx, ry, "#26305f");
    hairline(nx, ny, lx, ly, color);
    hairline(lx, ly, bx, by, color);
    hairline(bx, by, rx, ry, color);
    hairline(rx, ry, nx, ny, color);
    if burn {
        let len = 3.0 + 2.0 * sin(sim_time() * 80.0);
        hairline(bx - s * 1.2, by + c * 1.2, x - c * (2.0 + len), y - s * (2.0 + len), SUN);
        hairline(bx + s * 1.2, by - c * 1.2, x - c * (2.0 + len), y - s * (2.0 + len), SUN);
    }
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

    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");

    let t = sim_time();
    for i in ROCKS {
        let r = w.rocks[i];
        let hot = t - r.flash < 0.25;
        for ox in -1..2 {
            for oy in -1..2 {
                if !seamless && (ox != 0 || oy != 0) { continue; }
                let x = r.x + ox * W;
                let y = r.y + oy * H;
                if x + r.r < 0 || x - r.r > W || y + r.r < 0 || y - r.r > H { continue; }
                let copy = reveal && (ox != 0 || oy != 0);
                draw_rock(r, x, y, if hot { RED } else if copy { MINT } else { "#cfd4f5" }, "#161b44");
            }
        }
    }
    for ox in -1..2 {
        for oy in -1..2 {
            if !seamless && (ox != 0 || oy != 0) { continue; }
            let x = w.x + ox * W;
            let y = w.y + oy * H;
            if x + 8 < 0 || x - 8 > W || y + 8 < 0 || y - 8 > H { continue; }
            let copy = reveal && (ox != 0 || oy != 0);
            let hot = t - w.flash < 0.25;
            draw_ship(x, y, w.ang, w.burn > 0, if hot { RED } else if copy { MINT } else { GOLD });
        }
    }

    write(if seamless { "DRAWN ON BOTH SIDES" } else { "TELEPORTS AT THE EDGE" }, 4, 94, if seamless { MINT } else { SUN });
}
