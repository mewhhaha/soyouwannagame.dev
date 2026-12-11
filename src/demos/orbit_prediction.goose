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

// ---- KSP Map View drawing ----

// Deep-space KSP Map View background with galactic dust haze & twinkling starfield.
fn draw_space(time: f64) {
    grad_rect(0, 0, 160, 100, "#040714", "#090f26");
    // Faint deep-space nebula band across the map view
    additive(true);
    radial_glow(28.0, 22.0, 44.0, "rgba(44,86,168,0.14)", "rgba(20,40,90,0.0)");
    radial_glow(134.0, 78.0, 48.0, "rgba(72,46,142,0.13)", "rgba(30,20,70,0.0)");
    additive(false);

    // Subtle KSP Map View concentric orbital range rings centered on Kerbin
    ring_w(CX, CY, 25.0, "rgba(105,190,255,0.09)", 0.45, 2.0, 3.0);
    ring_w(CX, CY, 42.0, "rgba(105,190,255,0.07)", 0.45, 2.0, 4.0);

    // Crisp multi-scale twinkling starfield
    for i in 90 {
        let hx = ((i * 7919 + 13) % 997) / 997.0;
        let hy = ((i * 104729 + 7) % 991) / 991.0;
        let twinkle = 0.55 + 0.45 * sin(time * (1.8 + (i % 5) * 0.65) + i * 1.7);
        let rad = 0.24 + (i % 4) * 0.11;
        let col = if i % 9 == 0 { "#ffe09c" } else if i % 7 == 0 { "#9cd6ff" } else { "#e6ecff" };
        opacity(twinkle * 0.9);
        ell(hx * 160.0, hy * 100.0, rad, rad, col);
        if i % 17 == 0 && twinkle > 0.85 {
            cross(hx * 160.0, hy * 100.0, col, 1.3);
        }
    }
    opacity(1.0);
}

// Luminous 3D-shaded Kerbin planet with continents, clouds, night terminator & bright cyan atmosphere!
fn draw_kerbin(time: f64) {
    // Bright cyan Rayleigh atmospheric glow halo
    additive(true);
    radial_glow(CX, CY, PLANET + 8.0, "rgba(70,214,255,0.34)", "rgba(40,140,255,0.0)");
    radial_glow(CX - 2.0, CY - 2.0, PLANET + 3.2, "rgba(140,238,255,0.42)", "rgba(70,200,255,0.0)");
    additive(false);

    // Ocean base sphere with 3D sunlit hemisphere shading
    ell(CX, CY, PLANET, PLANET, "#113d8c");
    ell(CX - 1.2, CY - 1.3, PLANET - 1.0, PLANET - 1.0, "#1d62c9");
    ell(CX - 2.3, CY - 2.3, PLANET - 2.9, PLANET - 2.9, "#3694f2");

    // Lush emerald Kerbin continents & desert highland accents
    ell(CX - 3.0, CY - 1.4, 3.3, 2.3, "#2ab873");
    ell(CX - 3.6, CY - 1.9, 2.1, 1.3, "#49db8a");
    ell(CX + 2.2, CY + 2.2, 3.2, 2.0, "#249964");
    ell(CX + 1.5, CY + 1.6, 1.6, 1.0, "#c7ba78");
    ell(CX + 2.8, CY - 4.3, 2.2, 1.2, "#35c47c");
    // Polar ice cap
    ell(CX - 0.8, CY - 7.3, 3.0, 1.1, "#e8f6ff");
    ell(CX + 0.8, CY + 7.4, 2.4, 0.9, "#a5c8eb");

    // Drifting translucent cloud wisps over Kerbin
    let drift = sin(time * 0.25) * 1.1;
    opacity(0.68);
    ell(CX - 1.8 + drift, CY - 3.8, 3.0, 0.9, "#f5fbff");
    ell(CX + 2.0 - drift * 0.7, CY + 0.5, 2.6, 0.85, "#e6f5ff");
    ell(CX - 3.2 + drift * 0.5, CY + 3.4, 2.2, 0.8, "#d9eeff");
    opacity(1.0);

    // Subtle dark crescent shadow along the bottom-right night terminator
    opacity(0.45);
    arc_fill(CX, CY, PLANET, -0.35, 1.85, "#060e26");
    opacity(1.0);

    // Crisp luminous cyan atmospheric rim highlight on the sunlit limb
    arc_stroke(CX, CY, PLANET + 0.15, 2.35, 5.25, "#9cf2ff", 0.95);
    ring_w(CX, CY, PLANET + 0.25, "rgba(92,224,255,0.38)", 0.55);
}

// Detailed orbiting KSP spacecraft with solar wing arrays & glowing orange maneuver burn plume!
fn draw_spacecraft(s: Ship, burn: f64, time: f64) {
    let sx = CX + s.x;
    let sy = CY + s.y;
    save();
    translate(sx, sy);
    rotate(atan2(s.vy, s.vx));

    // Glowing orange-gold maneuver burn plume!
    if burn != 0.0 {
        let dir = if burn > 0.0 { -1.0 } else { 1.0 };
        let base_x = if burn > 0.0 { -3.4 } else { 3.8 };
        let flick = sin(time * 85.0) * 1.3;
        let tip = base_x + dir * (7.2 + flick);
        let core = base_x + dir * (4.4 + flick * 0.5);
        additive(true);
        radial_glow(base_x + dir * 2.5, 0.0, 6.2, "rgba(255,168,54,0.78)", "rgba(255,80,20,0.0)");
        tri(base_x, -1.6, base_x, 1.6, tip, 0.0, "#ff7e29");
        tri(base_x, -1.0, base_x, 1.0, core, 0.0, "#ffe57a");
        tri(base_x, -0.5, base_x, 0.5, base_x + dir * 2.6, 0.0, WHITE);
        additive(false);
    }

    // Twin KSP deployable blue solar wing arrays!
    line_w(-0.8, -6.4, -0.8, 6.4, "#9ea9c2", 0.7);
    rect(-2.2, -6.5, 2.8, 4.2, "#0c1e42");
    rect(-1.9, -6.2, 2.2, 3.6, "#1f66d1");
    line_w(-1.9, -4.4, 0.3, -4.4, "#7dd4ff", 0.4);
    line_w(-0.8, -6.2, -0.8, -2.6, "#7dd4ff", 0.4);

    rect(-2.2, 2.3, 2.8, 4.2, "#0c1e42");
    rect(-1.9, 2.6, 2.2, 3.6, "#1f66d1");
    line_w(-1.9, 4.4, 0.3, 4.4, "#7dd4ff", 0.4);
    line_w(-0.8, 2.6, -0.8, 6.2, "#7dd4ff", 0.4);

    // Thruster nozzle bell
    tri(-3.2, -1.3, -3.2, 1.3, -4.6, 0.0, "#5e677d");
    rect(-3.6, -1.0, 1.0, 2.0, "#3b4254");

    // Cylindrical white-silver service module with gold thermal foil band
    round_rect(-3.1, -1.8, 4.8, 3.6, 0.6, "#161b2e");
    round_rect(-2.8, -1.5, 4.2, 3.0, 0.5, "#e6ecf7");
    rect(-2.5, -1.5, 3.8, 1.0, "#ffffff");
    rect(-0.5, -1.5, 1.0, 3.0, "#f2b830");

    // Tapered Mk1 command pod nose cone & warm porthole window
    quad(1.4, -1.6, 3.9, -0.6, 3.9, 0.6, 1.4, 1.6, "#464f66");
    quad(1.5, -1.2, 3.6, -0.45, 3.6, 0.45, 1.5, 1.2, "#ff5d6c");
    ell(2.3, 0.0, 0.55, 0.55, "#b8f2ff");

    restore();
}

// Iconic KSP diamond Ap / Pe node marker with pill-backed label offset cleanly outward.
fn draw_apsis_marker(x: f64, y: f64, tag: const u8[:], col: const u8[:]) {
    // Glowing diamond icon
    additive(true);
    radial_glow(x, y, 4.5, col, "rgba(0,0,0,0.0)");
    additive(false);
    quad(x, y - 2.6, x + 2.4, y, x, y + 2.6, x - 2.4, y, "#070b1a");
    quad(x, y - 1.9, x + 1.7, y, x, y + 1.9, x - 1.7, y, col);
    ell(x, y, 0.65, 0.65, WHITE);

    // Place pill label radially outward from Kerbin, clamped cleanly inside the viewport
    let dx = x - CX;
    let dy = y - CY;
    let d = max(hypot(dx, dy), 0.001);
    let lx = clamp(x + dx / d * 9.5, 11.0, 149.0);
    let ly = clamp(y + dy / d * 8.0, 7.0, 91.0);
    round_rect(lx - 6.8, ly - 3.6, 13.6, 6.4, 1.6, "rgba(7,11,26,0.86)");
    line_w(lx - 5.2, ly - 3.3, lx + 5.2, ly - 3.3, col, 0.55);
    label(tag, lx, ly - 2.1, col, 3.9, 1.0);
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

    let sim_t = sim_time();
    draw_space(time);
    draw_kerbin(time);

    let s = w.ship;
    if show {
        predict(size);
        // Smooth luminous cyan KSP patched-conic ellipse fading along orbit ahead
        let n = forecast.count;
        let stride = max(1, n / 130);
        var k = 0;
        while k + stride < n {
            let u = k * 1.0 / n;
            let x0 = CX + pred_x[k];
            let y0 = CY + pred_y[k];
            let x1 = CX + pred_x[k + stride];
            let y1 = CY + pred_y[k + stride];
            let near_crash = forecast.crashed && u > 0.72;
            let core_col = if near_crash { "#ff707d" } else { "#7ee8ff" };
            let glow_col = if near_crash { "rgba(255,90,104,0.34)" } else { "rgba(68,214,255,0.28)" };
            opacity(0.95 - 0.52 * u);
            additive(true);
            line_w(x0, y0, x1, y1, glow_col, 1.9);
            additive(false);
            line_w(x0, y0, x1, y1, core_col, 0.78);
            k += stride;
        }
        opacity(1.0);
        // Join the last point back to the first, so a full orbit is a closed loop.
        if !forecast.crashed {
            opacity(0.45);
            line_w(CX + pred_x[k], CY + pred_y[k], CX + pred_x[0], CY + pred_y[0], "#7ee8ff", 0.75);
            opacity(1.0);
        }

        // Faint dashed line of apsides through Kerbin + crisp Ap & Pe diamond markers
        let ax = CX + pred_x[forecast.ap];
        let ay = CY + pred_y[forecast.ap];
        let px2 = CX + pred_x[forecast.pe];
        let py2 = CY + pred_y[forecast.pe];
        opacity(0.28);
        line_w(ax, ay, px2, py2, "#cceeff", 0.5, 1.8, 2.2);
        opacity(1.0);

        draw_apsis_marker(ax, ay, "Ap", "#5ee3ff");
        if !forecast.crashed {
            draw_apsis_marker(px2, py2, "Pe", "#ffb84d");
        } else {
            let cx = CX + pred_x[n - 1];
            let cy = CY + pred_y[n - 1];
            additive(true);
            radial_glow(cx, cy, 8.0, "rgba(255,80,96,0.68)", "rgba(255,50,60,0.0)");
            additive(false);
            ring_w(cx, cy, 4.4, "#ff5d6c", 0.95);
            cross(cx, cy, "#ff8c96", 3.0);
            round_rect(clamp(cx - 14.0, 4.0, 128.0), clamp(cy - 12.5, 4.0, 88.0), 28.0, 6.2, 1.5, "rgba(32,6,12,0.88)");
            label("IMPACT", clamp(cx, 18.0, 142.0), clamp(cy - 11.2, 5.3, 89.3), "#ff6b78", 3.6, 1.0);
        }
    }

    // Fading past-orbit ribbon behind spacecraft
    for i in 39 {
        let a = 0.42 * (1.0 - (i as f64) / 40.0);
        opacity(a);
        line_w(CX + w.trail_x[i], CY + w.trail_y[i], CX + w.trail_x[i + 1], CY + w.trail_y[i + 1], "#d9f4ff", 0.75);
    }
    opacity(1.0);
    draw_spacecraft(s, w.burn, sim_t);

    // Crash shockwave flash
    let since = sim_t - w.crash;
    if since >= 0 && since < 0.5 {
        let u = since / 0.5;
        additive(true);
        opacity(1.0 - u);
        radial_glow(CX, CY + PLANET, 6.0 + u * 16.0, "rgba(255,190,90,0.8)", "rgba(255,80,40,0.0)");
        ring_w(CX, CY + PLANET, 3.0 + since * 30.0, "#ffb04a", 1.1);
        additive(false);
        opacity(1.0);
    }

    // ---- Sleek KSP telemetry HUD (bottom-left Ap/Pe bars + top burn/status pills) ----
    let e = closed_form(s);
    let suborbital = e[0] < PLANET;

    // Top-left burn indicator when firing thrusters
    if w.burn != 0.0 {
        let pro = w.burn > 0.0;
        let bcol = if pro { "#70f0a0" } else { "#ff9a4d" };
        round_rect(3.5, 3.2, 54.0, 7.6, 2.0, "rgba(8,12,26,0.86)");
        line_w(5.5, 3.6, 55.5, 3.6, bcol, 0.6);
        label(if pro { "PROGRADE BURN" } else { "RETROGRADE BURN" }, 30.5, 5.2, bcol, 3.6, 1.0);
    }

    // Top-right orbit status badge
    round_rect(112.0, 3.2, 44.5, 7.6, 2.0, "rgba(8,12,26,0.86)");
    let scol = if suborbital { "#ff6b78" } else { "#5ee3ff" };
    line_w(114.0, 3.6, 154.5, 3.6, scol, 0.6);
    label(if suborbital { "SUBORBITAL" } else { "STABLE ORBIT" }, 134.2, 5.2, scol, 3.5, 1.0);

    // Bottom-left Ap / Pe closed-form distance telemetry bars
    round_rect(3.5, 81.5, 68.0, 15.6, 2.2, "rgba(7,11,26,0.86)");
    line_w(5.5, 81.9, 69.5, 81.9, "rgba(94,227,255,0.45)", 0.55);

    let bx = 16.5;
    let bw = 51.5;
    label("Ap", 6.2, 84.3, "#5ee3ff", 3.8);
    round_rect(bx, 84.3, bw, 4.0, 1.0, "#141c38");
    grad_rect(bx, 84.5, min(bw, e[1] * bw / 50.0), 3.6, "#7ef0ff", "#2e96e8", true);

    label("Pe", 6.2, 90.4, "#ffb84d", 3.8);
    round_rect(bx, 90.4, bw, 4.0, 1.0, "#141c38");
    grad_rect(bx, 90.6, max(0.0, min(bw, e[0] * bw / 50.0)), 3.6, "#ffd466", "#f07c2e", true);

    // Crisp crimson planet surface threshold marker across both bars
    let surf_x = bx + PLANET * bw / 50.0;
    line_w(surf_x, 83.2, surf_x, 95.6, "#ff5d6c", 0.95);
}
