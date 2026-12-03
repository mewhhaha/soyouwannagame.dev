namespace polarity_lesson;
import stage;
import kit;
import std;
import math;

// Two bullet colours and a ship that is one of them. A bullet the ship's own colour is
// harmless: it is absorbed and fills the charge meter. The other colour kills. One button
// flips the ship's colour, so every bullet becomes a choice between soaking it up and dodging it.

let LOOP = 30.0;
let SPEED = 52.0;          // ship speed, units per second
let BODY = 3.6;            // a bullet this close to the ship, in its own colour, is absorbed
let CORE = 2.0;            // a bullet this close, in the other colour, kills
let SLOTS = 240;
let FILL = 0.1;            // charge gained per absorbed bullet
let COLOUR = ["#3d8bff", "#ff8a2b"];
let LIGHT = ["#cfe4ff", "#ffe2c2"];
let EMIT_X = [34.0, 126.0];

struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }
struct Shot { x: f64 = 0, y: f64 = 0, a: f64 = 0, target: i64 = 0, alive: bool = false }

struct World {
    x: f64 = 80, y: f64 = 84,
    pol: i64 = 0,                  // which colour the ship is
    switched: f64 = -9,            // when the button was last pressed
    charge: f64 = 0,
    invul: f64 = 0, died: f64 = -9, deaths: i64 = 0,
    bx: f64[240] = [0.0; 240], by: f64[240] = [0.0; 240],
    bvx: f64[240] = [0.0; 240], bvy: f64[240] = [0.0; 240],
    bc: i64[240] = [0; 240], ba: bool[240] = [false; 240],
    next: f64[2] = [0.6, 1.2],     // when each emitter fires next
    bursts: i64[2] = [0, 0],
    sparks: Spark[24] = [Spark {}; 24], spark_head: i64 = 0,
    shots: Shot[10] = [Shot {}; 10],
    flash: f64[2] = [-9.0; 2],     // when each emitter was last hit
}
var w = World {};

fn spawn(x: f64, y: f64, angle: f64, speed: f64, col: i64) {
    for i in SLOTS {
        if !w.ba[i] {
            w.bx[i] = x;
            w.by[i] = y;
            w.bvx[i] = cos(angle) * speed;
            w.bvy[i] = sin(angle) * speed;
            w.bc[i] = col;
            w.ba[i] = true;
            return;
        }
    }
}

fn emitter_x(e: i64) -> f64 { return EMIT_X[e] + 14.0 * sin(sim_time() * 0.45 + e * 2.0); }
fn emitter_y() -> f64 { return 10.0; }

// Each emitter fires a fan aimed at the ship, with the two colours alternating across it.
// Every fourth burst is a slow ring instead.
fn fire(e: i64, rate: f64) {
    let ex = emitter_x(e);
    let ey = emitter_y();
    let n = w.bursts[e];
    if n % 4 == 3 {
        for k in 16 {
            spawn(ex, ey, k * 6.2831853 / 16 + 0.2, 26.0, (k + n) % 2);
        }
    } else {
        let base = atan2(w.y - ey, w.x - ex);
        for k in 7 {
            spawn(ex, ey, base + (k - 3) * 0.13, 38.0, (k + n) % 2);
        }
    }
    w.bursts[e] = n + 1;
    w.next[e] = sim_time() + 1.7 / rate;
}

// With nobody playing: weave across the bottom, and flip the colour to match the bullet
// that will reach the ship first.
fn autopilot_pol() {
    var soonest = 0.45;
    var want = w.pol;
    for i in SLOTS {
        if !w.ba[i] { continue; }
        let rx = w.bx[i] - w.x;
        let ry = w.by[i] - w.y;
        let v2 = w.bvx[i] * w.bvx[i] + w.bvy[i] * w.bvy[i];
        let tca = -(rx * w.bvx[i] + ry * w.bvy[i]) / v2;
        if tca < 0 || tca > soonest { continue; }
        let cx = rx + w.bvx[i] * tca;
        let cy = ry + w.bvy[i] * tca;
        if hypot(cx, cy) < BODY {
            soonest = tca;
            want = w.bc[i];
        }
    }
    if want != w.pol && sim_time() - w.switched > 0.12 {
        w.pol = want;
        w.switched = sim_time();
    }
}

fn kill() {
    w.died = sim_time();
    w.deaths += 1;
    w.invul = 1.0;
    w.charge = 0;
    // Clear the bullets right around the ship so it does not die again at once.
    for i in SLOTS {
        if w.ba[i] && hypot(w.bx[i] - w.x, w.by[i] - w.y) < 16.0 { w.ba[i] = false; }
    }
}

fn step(ctrl: Pad, polar: bool, rate: f64) {
    let t = sim_time();
    if playing() {
        w.x += ctrl.x * SPEED * STEP;
        w.y += ctrl.y * SPEED * STEP;
        if ctrl.action_pressed || ctrl.jump_pressed {
            w.pol = 1 - w.pol;
            w.switched = t;
        }
    } else {
        let tx = 80 + 46 * sin(t * 0.55);
        let ty = 78 + 6 * sin(t * 0.9);
        w.x += clamp(tx - w.x, -SPEED * STEP * 0.7, SPEED * STEP * 0.7);
        w.y += clamp(ty - w.y, -SPEED * STEP * 0.7, SPEED * STEP * 0.7);
        autopilot_pol();
    }
    w.x = clamp(w.x, 4, 156);
    w.y = clamp(w.y, 24, 88);
    w.invul = max(0.0, w.invul - STEP);

    for e in 2 {
        if t >= w.next[e] { fire(e, rate); }
    }

    for i in SLOTS {
        if !w.ba[i] { continue; }
        w.bx[i] = w.bx[i] + w.bvx[i] * STEP;
        w.by[i] = w.by[i] + w.bvy[i] * STEP;
        if w.bx[i] < -4 || w.bx[i] > 164 || w.by[i] < -4 || w.by[i] > 104 {
            w.ba[i] = false;
            continue;
        }
        let d = hypot(w.bx[i] - w.x, w.by[i] - w.y);
        if polar && w.bc[i] == w.pol && d < BODY {
            // Same colour: soak it up.
            w.ba[i] = false;
            w.charge = min(1.0, w.charge + FILL);
            w.sparks[w.spark_head] = Spark { w.bx[i], w.by[i], t };
            w.spark_head = (w.spark_head + 1) % 24;
        } else if d < CORE && w.invul <= 0 {
            w.ba[i] = false;
            kill();
        }
    }

    // A full meter fires homing shots at the two emitters.
    if polar && w.charge >= 1.0 {
        w.charge = 0;
        for k in 10 {
            w.shots[k] = Shot { w.x, w.y, -1.5708 + (k - 4.5) * 0.35, k % 2, true };
        }
    }
    for k in 10 {
        if !w.shots[k].alive { continue; }
        let tx = emitter_x(w.shots[k].target);
        let ty = emitter_y();
        let want = atan2(ty - w.shots[k].y, tx - w.shots[k].x);
        w.shots[k].a = w.shots[k].a + clamp(angle_delta(w.shots[k].a, want), -9.0 * STEP, 9.0 * STEP);
        w.shots[k].x = w.shots[k].x + cos(w.shots[k].a) * 95.0 * STEP;
        w.shots[k].y = w.shots[k].y + sin(w.shots[k].a) * 95.0 * STEP;
        if hypot(tx - w.shots[k].x, ty - w.shots[k].y) < 4.0 {
            w.shots[k].alive = false;
            w.flash[w.shots[k].target] = t;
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

fn hairline(x1: f64, y1: f64, x2: f64, y2: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0) {
    save();
    scale(0.5, 0.5);
    line(x1 * 2, y1 * 2, x2 * 2, y2 * 2, color, dash, gap);
    restore();
}

fn draw_bullet(x: f64, y: f64, col: i64) {
    ell(x, y, 1.7, 1.7, COLOUR[col]);
    ell(x, y, 0.8, 0.8, LIGHT[col]);
}

export "polarity" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let polar = toggle("polar");
    let rate = number_control("rate", 1.5);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), polar, rate);
    }
    let t = sim_time();

    rect(0, 0, 160, 100, "#070920");
    // Slow stars, drifting down.
    for i in 30 {
        let sx = (i * 53 + 11) % 160;
        let sy = (i * 37 + t * (6 + i % 5 * 3)) % 100;
        rect(sx, sy, 1, 1, "#262c5e");
    }

    // The emitters, lit when a homing shot lands.
    for e in 2 {
        let x = emitter_x(e);
        let y = emitter_y();
        let hit = t - w.flash[e] < 0.2;
        quad(x - 6, y - 2, x, y - 5, x + 6, y - 2, x, y + 4, if hit { WHITE } else { "#3a4080" });
        ell(x, y - 1, 1.6, 1.6, if hit { RED } else { "#8d93b8" });
    }

    for k in 10 {
        let s = w.shots[k];
        if s.alive {
            hairline(s.x, s.y, s.x - cos(s.a) * 7, s.y - sin(s.a) * 7, WHITE);
            ell(s.x, s.y, 1.2, 1.2, LIGHT[w.pol]);
        }
    }

    for i in SLOTS {
        if w.ba[i] { draw_bullet(w.bx[i], w.by[i], w.bc[i]); }
    }

    // Absorbed bullets fly into the ship.
    for k in 24 {
        let age = t - w.sparks[k].born;
        if age >= 0 && age < 0.2 {
            let f = age / 0.2;
            let sx = w.sparks[k].x + (w.x - w.sparks[k].x) * f;
            let sy = w.sparks[k].y + (w.y - w.sparks[k].y) * f;
            opacity(1 - f);
            ell(sx, sy, 1.4 * (1 - f) + 0.4, 1.4 * (1 - f) + 0.4, WHITE);
            opacity(1);
        }
    }

    // The ship: an arrowhead in its current colour, with the small solid core that can be hit.
    let blink = w.invul > 0 && ((t * 12) as i64) % 2 == 0;
    if !blink {
        ring(w.x, w.y, BODY, COLOUR[w.pol], 1.2, 1.6);
        quad(w.x, w.y - 4.5, w.x - 3.2, w.y + 3, w.x, w.y + 1.6, w.x + 3.2, w.y + 3, COLOUR[w.pol]);
        hairline(w.x, w.y - 4.5, w.x - 3.2, w.y + 3, WHITE);
        hairline(w.x, w.y - 4.5, w.x + 3.2, w.y + 3, WHITE);
        ell(w.x, w.y, 0.9, 0.9, WHITE);
    }
    let since = t - w.died;
    if since < 0.4 {
        opacity(1 - since / 0.4);
        ring(w.x, w.y, since * 40, WHITE);
        opacity(1);
    }

    write("HITS", 4, 3, "#8d93b8");
    var shown = w.deaths;
    var digits = 1;
    if shown >= 10 { digits = 2; }
    for d in digits {
        glyph("0123456789"[shown % 10], 20 + (digits - 1 - d) * 4, 3, WHITE);
        shown = shown / 10;
    }
    // Charge meter: ten segments, on a strip that hides bullets leaving the screen.
    rect(0, 91, 160, 9, "#070920");
    write("CHARGE", 4, 93, "#8d93b8");
    for k in 10 {
        let on = w.charge >= (k + 1) * FILL - 0.001;
        rect(30 + k * 4, 93, 3, 5, if on { LIGHT[w.pol] } else { "#1c2150" });
    }
    write(if polar { "SAME COLOUR: ABSORB" } else { "ALL BULLETS KILL" }, 76, 93, if polar { MINT } else { SUN });
}
