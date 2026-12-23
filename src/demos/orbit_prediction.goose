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

fn planet(t: f64) {
    shape3(BALL, CX, CY, 0, 2 * PLANET, 2 * PLANET, 2 * PLANET, "#2f8df0", PLANET);
    // Land rides on the turning surface, just proud of the sea.
    for i in 13 {
        let up = 1.9 * scenic_seed(i) - 0.95;
        let a = i * 2.4 + t * 0.25;
        let r = PLANET * 0.93;
        let flat = cos(up);
        shape3(ROCK, CX + r * flat * cos(a), CY + r * flat * sin(a), r * sin(up), 5 + 3 * scenic_seed(i + 3), 5, 5, if i % 4 == 0 { "#e2cf8c" } else { "#4fc46c" }, GRAIN, a);
    }
    for s in 2 { shape3(ROCK, CX, CY, s * 2 * PLANET * 0.93 - PLANET * 0.93, 7, 7, 3, "#ffffff"); }
    for i in 9 {
        // Clouds a little higher, drifting faster.
        let up = 1.6 * scenic_seed(i + 20) - 0.6;
        let a = i * 1.9 + t * 0.42;
        let r = PLANET * 1.1;
        shape3(ROCK, CX + r * cos(up) * cos(a), CY + r * cos(up) * sin(a), r * sin(up), 5, 3, 1.4, "#ffffff", 0, a + PI / 2);
    }
}

fn sky(t: f64) {
    stars3(t);
    // A far moon, a ringed giant and some rubble, all well below the plane of the orbit.
    shape3(BALL, 150, 6, -70, 26, 26, 26, "#d59a6a", PLANET);
    for i in 3 { hoop3(150, 6, -70, 19 + i * 2.6, 0.7, if i == 1 { "#8d6a55" } else { "#c7a27c" }); }
    shape3(BALL, 6, 96, -50, 17, 17, 17, "#9aa0bb", GRAIN);
    for i in 5 { shape3(DRUM, 3 + i * 3.0, 93 + (i % 2) * 5, -42.5, 3, 3, 1, "#7d829e"); }
}

fn rocket(s: Ship, t: f64) {
    push3(CX + s.x, CY + s.y, 0, atan2(s.vy, s.vx), 0, 0, 1.15);
    rod3(-3.4, 0, 0, 3.2, 0, 0, 1.9, "#f4f7ff");
    shape3(CONE, 5.2, 0, 0, 3.8, 3.8, 4.4, "#ff5468", 0, 0, 0, PI / 2);
    rod3(-0.6, 0, 0, 0.8, 0, 0, 2.0, "#ffc23d");
    shape3(BALL, 2, 0, 1.6, 1.6, 1.6, 1.2, "#7fe6ff", NEON);
    rod3(-4.6, 0, 0, -3.4, 0, 0, 1.5, "#4d5677", METAL);
    for k in 2 {
        let y = k * 12 - 6.0;
        rod3(-1, 0, 0, -1, y * 0.5, 0, 0.35, "#aeb8d6", METAL);
        shape3(BLOCK, -1, y, 0, 3.6, 7, 0.5, "#2f6be0", METAL);
        for n in 3 { shape3(BLOCK, -1, y - 2.2 + n * 2.2, 0.3, 3.6, 0.3, 0.3, "#a9d2ff"); }
    }
    if w.burn != 0 {
        // Behind the ship to speed up, ahead of it to slow down.
        let side = if w.burn > 0 { -1.0 } else { 1.0 };
        let base = if w.burn > 0 { -5.0 } else { 7.6 };
        for k in 6 {
            let u = (t * 7 + k / 6.0) % 1.0;
            let size = 4.4 * (1 - u);
            shape3(ROCK, base + side * 13 * u, 0.9 * sin(k * 9.0 + t * 30) * u, 0, size, size * 0.8, size * 0.8, if u < 0.35 { "#fff3b0" } else { "#ff8a35" }, NEON, k);
        }
    }
    pop3();
}

// A marker on the line, with its name on a plate.
fn pin(x: f64, y: f64, c: const u8[:]) {
    hoop3(x, y, 0, 2.6, 0.4, c, NEON);
    shape3(GEM, x, y, 0, 3.2, 3.2, 3.2, c, NEON, sim_time());
}
fn flag(x: f64, y: f64, name: const u8[:], c: const u8[:]) {
    // Outside the line, so it never covers the planet.
    let far = 1 + 13 / max(1.0, hypot(x - CX, y - CY));
    let u = clamp(screen3(0, CX + (x - CX) * far, CY + (y - CY) * far, 0), 14.0, 146.0);
    let v = clamp(screen3(1, CX + (x - CX) * far, CY + (y - CY) * far, 0), 8.0, 92.0);
    let wide = name.len * 2.9 + 5;
    round_rect(u - wide / 2, v - 3.3, wide, 6.6, 1.8, "rgba(12,14,44,0.92)");
    label(name, u, v - 2.1, c, 4.4, 1);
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
    for i in steps { step(tick(replay())); }

    let t = sim_time();
    let s = w.ship;
    scene3(time, 0, 0.94, 0.98, "#0a0c2c", "#1d1650", 80, 50, 0, 420);
    sky(time);
    planet(time);
    // Range rings under the orbit, to judge its shape against.
    for k in 2 {
        let r = 25 + k * 17.0;
        for i in 40 { if i % 2 == 0 { rod3(CX + r * cos(i * PI / 20), CY + r * sin(i * PI / 20), -1, CX + r * cos((i + 1) * PI / 20), CY + r * sin((i + 1) * PI / 20), -1, 0.14, "#5a66b8"); } }
    }
    for i in 39 {
        let fade = 1 - i / 40.0;
        rod3(CX + w.trail_x[i], CY + w.trail_y[i], 0, CX + w.trail_x[i + 1], CY + w.trail_y[i + 1], 0, 0.75 * fade, "#ffffff", NEON);
    }
    if show {
        predict(size);
        let n = forecast.count;
        let stride = max(1, n / 110);
        var k = 0;
        while k + stride < n {
            let u = k * 1.0 / n;
            let doomed = forecast.crashed && u > 0.6;
            rod3(CX + pred_x[k], CY + pred_y[k], 0, CX + pred_x[k + stride], CY + pred_y[k + stride], 0, 0.72 - 0.3 * u, if doomed { "#ff5468" } else { "#5fe2ff" }, NEON);
            k += stride;
        }
        if forecast.crashed {
            // Where it will come down.
            let x = CX + pred_x[n - 1];
            let y = CY + pred_y[n - 1];
            for q in 2 { rod3(x - 4, y - 4 + q * 8, 5, x + 4, y + 4 - q * 8, 5, 0.8, "#ff5468", NEON); }
            hoop3(x, y, 5, 6 + sin(time * 9), 0.4, "#ff5468", NEON);
        } else {
            pin(CX + pred_x[forecast.pe], CY + pred_y[forecast.pe], "#ffb84d");
        }
        pin(CX + pred_x[forecast.ap], CY + pred_y[forecast.ap], "#5fe2ff");
    }
    rocket(s, t);
    let since = t - w.crash;
    if since >= 0 && since < 0.8 {
        let u = since / 0.8;
        for k in 14 {
            let a = k * 0.45;
            let d = 6 * (1 - u);
            shape3(ROCK, CX + cos(a) * (PLANET + 20 * u), CY + sin(a) * (PLANET + 20 * u), 6 + 14 * u, d, d, d, if k % 2 == 0 { "#ffd45c" } else { "#ff6a3c" }, NEON, a);
        }
    }
    finish3();
    if show {
        flag(CX + pred_x[forecast.ap], CY + pred_y[forecast.ap], "HIGH", "#8eeaff");
        if forecast.crashed { flag(CX + pred_x[forecast.count - 1], CY + pred_y[forecast.count - 1], "CRASH", "#ff8a96"); }
        else { flag(CX + pred_x[forecast.pe], CY + pred_y[forecast.pe], "LOW", "#ffcf85"); }
    }

    // The same two distances from the closed form. The red mark is the ground.
    let e = closed_form(s);
    round_rect(3, 83, 72, 14, 2.6, "rgba(12,14,44,0.92)");
    let names = ["HIGH", "LOW"];
    let inks = ["#5fe2ff", "#ffb84d"];
    for i in 2 {
        let y = 85.4 + i * 5.6;
        label(names[i], 6.5, y, inks[i], 4);
        round_rect(20, y + 0.2, 51, 3.6, 1.2, "#242a5e");
        let full = clamp((if i == 0 { e[1] } else { e[0] }) / 50, 0.0, 1.0) * 51;
        if full > 2 { round_rect(20, y + 0.2, full, 3.6, 1.2, inks[i]); }
    }
    rect(20 + PLANET * 51 / 50, 84.6, 0.9, 11, "#ff5468");
    if w.burn != 0 {
        let c = if w.burn > 0 { "#8dffb4" } else { "#ffb070" };
        round_rect(3, 3, 50, 9, 2.4, "rgba(12,14,44,0.92)");
        label(if w.burn > 0 { "SPEEDING UP" } else { "SLOWING DOWN" }, 28, 5.3, c, 4.4, 1);
    }
}
