namespace orbit_prediction_lesson;
import stage;
import kit;
import std;
import math;

// A ship in orbit round a planet, with its future path drawn. The path is found by running the
// same physics ahead of time on a copy of the ship: step the copy until it has gone once round
// (or hit the planet), and draw where it was at every step. Burning changes the ship's speed,
// and the line redraws at once.

let LOOP = 8.2;
let CX = 80.0;          // the planet's centre on the stage
let CY = 50.0;
let PLANET = 9.0;       // its radius
let GM = 30000.0;       // gravity strength: acceleration is GM / distance squared
let BURN = 8.0;         // engine acceleration

let POINTS = 800;
var pred_x: f64[800] = [0.0; 800];
var pred_y: f64[800] = [0.0; 800];

// What the prediction found out.
struct Forecast { count: i64 = 0, crashed: bool = false, ap: i64 = 0, pe: i64 = 0 }
var forecast = Forecast {};

struct Ship { x: f64 = 0, y: f64 = 20, vx: f64 = 0, vy: f64 = 0 }
struct World { ship: Ship = Ship {}, burn: f64 = 0, crash: f64 = -99, trail_x: f64[40] = [0.0; 40], trail_y: f64[40] = [0.0; 40], tick: i64 = 0 }
var w = World {};

fn new_ship() -> Ship {
    // Start at the lowest point of an egg-shaped orbit, moving sideways.
    let rp = 20.0;
    let ra = 30.0;
    return Ship { 0, rp, sqrt(GM * 2 * ra / (rp * (rp + ra))), 0 };
}

// One step of the physics: gravity pulls toward the planet, then the engine pushes along the
// direction of travel. Speed is updated first and position second.
fn advance_ship(s: Ship&, dt: f64, push: f64) {
    let r = max(hypot(s.x, s.y), 0.001);
    let pull = -GM / (r * r * r);
    let speed = max(hypot(s.vx, s.vy), 0.001);
    s.vx += (pull * s.x + push * BURN * s.vx / speed) * dt;
    s.vy += (pull * s.y + push * BURN * s.vy / speed) * dt;
    s.x += s.vx * dt;
    s.y += s.vy * dt;
}

// The prediction. A copy of the ship goes once round with no burn, and every position is kept.
fn predict(dt: f64) {
    var s = w.ship;
    var turned = 0.0;
    forecast = Forecast {};
    var n = 0;
    var far = 0.0;
    var near = 1000000.0;
    pred_x[0] = s.x;
    pred_y[0] = s.y;
    n = 1;
    while n < POINTS && turned < 2 * PI {
        let ox = s.x;
        let oy = s.y;
        advance_ship(s, dt, 0.0);
        // How far round the planet it has gone: the angle between the old and new position.
        turned += abs(atan2(ox * s.y - oy * s.x, ox * s.x + oy * s.y));
        pred_x[n] = s.x;
        pred_y[n] = s.y;
        let r = hypot(s.x, s.y);
        if r > far { far = r; forecast.ap = n; }
        if r < near { near = r; forecast.pe = n; }
        n += 1;
        if r < PLANET {
            forecast.crashed = true;
            break;
        }
    }
    forecast.count = n;
}

// The same orbit worked out in one go, with no stepping. The speed and the energy give the
// farthest and nearest distances straight away. This is the idea Kerbal Space Program is built on.
fn closed_form(s: Ship) -> f64[2] {
    let r = hypot(s.x, s.y);
    let energy = (s.vx * s.vx + s.vy * s.vy) / 2 - GM / r;
    if energy >= 0 { return [r, 99.0]; }
    let major = -GM / (2 * energy);
    let spin = s.x * s.vy - s.y * s.vx;
    let ecc = sqrt(max(0.0, 1 + 2 * energy * spin * spin / (GM * GM)));
    return [major * (1 - ecc), major * (1 + ecc)];
}

fn step(ctrl: Pad) {
    // Up is a prograde burn (along the velocity), down is retrograde (against it).
    w.burn = if ctrl.y < 0 { 1.0 } else if ctrl.y > 0 { -1.0 } else { 0.0 };
    var s .= w.ship;
    advance_ship(s, STEP, w.burn);
    if hypot(s.x, s.y) < PLANET {
        w.crash = sim_time();
        w.ship = new_ship();
    }
    w.tick += 1;
    if w.tick % 6 == 0 {
        for i in 39 {
            w.trail_x[39 - i] = w.trail_x[38 - i];
            w.trail_y[39 - i] = w.trail_y[38 - i];
        }
        w.trail_x[0] = w.ship.x;
        w.trail_y[0] = w.ship.y;
    }
}

// Nobody playing: raise the far side, then drop the near side into the planet and see the crash
// coming on the line, then burn again to save it.
fn replay() -> Input {
    let t = sim_time();
    if t >= 0.2 && t < 0.5 { return Input { y: -1.0 }; }
    if t >= 2.9 && t < 3.9 { return Input { y: 1.0 }; }
    if t >= 4.1 && t < 4.7 { return Input { y: -1.0 }; }
    return Input {};
}

// ---- drawing ----

// A thin line, as a long thin quad.
fn seg(x0: f64, y0: f64, x1: f64, y1: f64, half: f64, col: const u8[:]) {
    let dx = x1 - x0;
    let dy = y1 - y0;
    let d = max(hypot(dx, dy), 0.001);
    let nx = -dy / d * half;
    let ny = dx / d * half;
    quad(x0 - nx, y0 - ny, x1 - nx, y1 - ny, x1 + nx, y1 + ny, x0 + nx, y0 + ny, col);
}

fn draw_planet() {
    ell(CX, CY, PLANET + 5, PLANET + 5, "#6fa8ff10");
    ell(CX, CY, PLANET + 2.5, PLANET + 2.5, "#6fa8ff22");
    ell(CX, CY, PLANET, PLANET, "#2f6fd0");
    ell(CX - 1.5, CY - 1.5, PLANET - 2, PLANET - 2, "#3f86e8");
    ell(CX - 3, CY - 1, 3.2, 2.4, "#3ed598");
    ell(CX + 2.5, CY + 2.5, 3.4, 2.1, "#3ed598");
    ell(CX + 3, CY - 4.5, 2, 1.2, "#3ed598");
    ell(CX - 3.5, CY + 4, 1.4, 1.1, "#f3f4ff");
}

fn draw_ship(s: Ship, burn: f64) {
    save();
    translate(CX + s.x, CY + s.y);
    rotate(atan2(s.vy, s.vx));
    if burn > 0 {
        // The flame comes out of the back for a prograde burn, and out of the nose for a retrograde one.
        quad(-3, -1, -3, 1, -8.5 - sin(sim_time() * 90) * 1.2, 0, -8.5, 0, "#ffb04a");
        quad(-3, -0.5, -3, 0.5, -5.5, 0, -5.5, 0, "#fff3b0");
    } else if burn < 0 {
        quad(3.4, -1, 3.4, 1, 8 + sin(sim_time() * 90) * 1.2, 0, 8, 0, "#ffb04a");
        quad(3.4, -0.5, 3.4, 0.5, 5.2, 0, 5.2, 0, "#fff3b0");
    }
    quad(-3, -1.5, 1.6, -1.5, 1.6, 1.5, -3, 1.5, "#e8eaf8");
    quad(1.6, -1.5, 3.6, 0, 3.6, 0, 1.6, 1.5, "#ff5d6c");
    quad(-3, -1.5, -4.2, -3, -4.2, -3, -1.6, -1.5, "#8d93b8");
    quad(-3, 1.5, -4.2, 3, -4.2, 3, -1.6, 1.5, "#8d93b8");
    restore();
}

export "orbit-prediction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let show = toggle("predict");
    let size = number_control("step", 25) / 1000;
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        w.ship = new_ship();
        for i in 40 {
            w.trail_x[i] = w.ship.x;
            w.trail_y[i] = w.ship.y;
        }
    }
    for i in steps {
        step(tick(replay()));
    }

    // Space.
    rect(0, 0, 160, 100, "#080a1e");
    for i in 70 {
        let hx = ((i * 7919 + 13) % 997) / 997.0;
        let hy = ((i * 104729 + 7) % 991) / 991.0;
        ell(hx * 160, hy * 100, 0.3 + (i % 3) * 0.12, 0.3 + (i % 3) * 0.12, if i % 6 == 0 { "#ffd98a" } else { "#cfd6ff" });
    }
    draw_planet();

    let s = w.ship;
    if show {
        predict(size);
        // The line, fading with distance ahead. A crash ends it at the planet.
        let n = forecast.count;
        let stride = max(1, n / 120);
        var k = 0;
        while k + stride < n {
            let t = k * 1.0 / n;
            opacity(0.95 - 0.55 * t);
            seg(CX + pred_x[k], CY + pred_y[k], CX + pred_x[k + stride], CY + pred_y[k + stride], 0.32, "#8ae2ff");
            k += stride;
        }
        opacity(1);
        // Join the last point back to the first, so a full orbit is a closed loop.
        if !forecast.crashed {
            opacity(0.4);
            seg(CX + pred_x[k], CY + pred_y[k], CX + pred_x[0], CY + pred_y[0], 0.32, "#8ae2ff");
            opacity(1);
        }
        // The farthest and nearest points, with a faint line through the planet.
        let ax = CX + pred_x[forecast.ap];
        let ay = CY + pred_y[forecast.ap];
        let px2 = CX + pred_x[forecast.pe];
        let py2 = CY + pred_y[forecast.pe];
        opacity(0.35);
        line(ax, ay, px2, py2, "#ffffff", 1.5, 2);
        opacity(1);
        ring(ax, ay, 2.2, "#6fa8ff");
        ring(px2, py2, 2.2, "#ffb04a");
        if forecast.crashed {
            let cx = CX + pred_x[n - 1];
            let cy = CY + pred_y[n - 1];
            cross(cx, cy, "#ff5d6c", 3.2);
            ring(cx, cy, 4.6, "#ff5d6c");
        }
    }

    // Where the ship has been.
    for i in 40 {
        opacity(0.4 * (1 - i / 40.0));
        ell(CX + w.trail_x[i], CY + w.trail_y[i], 0.7, 0.7, "#ffffff");
    }
    opacity(1);
    draw_ship(s, w.burn);

    // The crash flash.
    let since = sim_time() - w.crash;
    if since >= 0 && since < 0.5 {
        opacity(1 - since / 0.5);
        ring(CX, CY + PLANET, 3 + since * 30, "#ffb04a");
        opacity(1);
    }

    // Two bars: how far out the orbit goes and how near it comes, worked out in one go from the
    // ship's speed. A red tick marks the planet's surface: if the near bar is shorter, the ship hits it.
    let e = closed_form(s);
    rect(5, 85, 54, 12, "#00000066");
    rect(6, 86, min(52.0, e[1] * 52 / 50), 4, "#6fa8ff");
    rect(6, 91, max(0.0, min(52.0, e[0] * 52 / 50)), 4, "#ffb04a");
    rect(6 + PLANET * 52 / 50 - 0.4, 85, 0.8, 12, "#ff5d6c");
}
