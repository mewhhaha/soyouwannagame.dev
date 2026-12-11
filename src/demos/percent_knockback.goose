namespace percent_knockback_lesson;
import stage;
import kit;
import std;
import math;

// There is no health bar. Every hit adds to a percentage, and the percentage decides how hard
// the next hit launches the fighter. You lose by being launched off the stage.
// The gold dots show where the next hit would send the fighter. Past arcs stay on screen.

let RUN = 95.0;
let JUMP = 140.0;
let GRAVITY = 420.0;
let FALL = 300.0;        // gravity while flying
let HIT = 14.0;          // percent added per hit
let ANGLE = 0.66;        // launch angle, radians above the floor
let LEFT = 14.0;         // the platform
let RIGHT = 146.0;
let TOP = 70.0;
let LOOP = 11.0;

let LEVEL = [Solid { 14, 70, 132, 14 }, Solid { 13, 40, 1, 40 }, Solid { 146, 40, 1, 40 }];
let DIGITS = [31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695, 21157];

struct Dot { x: f64 = 0, y: f64 = 0, p: f64 = 0 }

struct World {
    a: Body = Body { x: 56, y: 70, w: 10, h: 22 },
    bx: f64 = 80, by: f64 = 70, bvx: f64 = 0, bvy: f64 = 0,
    air: bool = false,
    spin: f64 = 0,
    grace: f64 = 0.5,      // seconds before it can be hit again after landing
    p: f64 = 0,            // percent built up by hits
    stocks: i64 = 3,
    gone: f64 = 0,         // seconds left out of the game after a knockout
    kox: f64 = 0, koy: f64 = 0, ko_age: f64 = 9,
    freeze: f64 = 0,
    flash: f64 = 9,
    cd: f64 = 0,
    swing: f64 = 9,
    gap: f64 = 0,
    dots: Dot[400] = [Dot {}; 400],
    count: i64 = 0,
    t: f64 = 0,
}
var w = World {};

// How fast a hit launches the fighter. With scaling on, the percentage is what makes it fly.
fn launch_speed(percent: f64, scaled: bool) -> f64 {
    if scaled { return 70 + 1.1 * percent; }
    return 125.0;
}

fn out_of_bounds(x: f64, y: f64) -> bool { return x < -8 || x > 168 || y > 108 || y < -24; }

// Walk to whichever side of the fighter keeps it near the middle of the platform, then hit.
fn replay() -> Input {
    let h = w.a;
    if w.gone > 0 { return Input { x: if h.x < 56 { 1.0 } else if h.x > 60 { -1.0 } else { 0.0 } }; }
    let side = if w.bx > 80 { 20.0 } else { -20.0 };
    let target = clamp(w.bx + side, 24.0, 136.0);
    var x = 0.0;
    if h.x < target - 2 { x = 1; } else if h.x > target + 2 { x = -1; }
    let ready = !w.air && w.grace <= 0 && w.cd <= 0 && abs(h.x - target) < 4;
    return Input { x: x, action: ready };
}

fn step(ctrl: Pad, scaled: bool, base: f64) {
    if w.freeze > 0 {
        w.freeze -= STEP;
        return;
    }
    var h .= w.a;
    w.t += STEP;
    w.cd = max(0.0, w.cd - STEP);
    w.swing += STEP;
    w.flash += STEP;
    w.ko_age += STEP;

    h.vx = approach(h.vx, ctrl.x * RUN, 1200 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    if h.y > 100 { h.x = 56; h.y = 70; h.vy = 0; }

    if w.gone > 0 {
        w.gone -= STEP;
        if w.gone <= 0 {
            if w.stocks <= 0 { w = World {}; return; }
            w.bx = 80; w.by = -12; w.bvx = 0; w.bvy = 0; w.air = true; w.spin = 0;
            w.p = 0; w.grace = 0.5; w.count = 0;
        }
    } else {
        // The fighter being hit: flies on a parabola, lands on the platform, or leaves the stage.
        if w.air {
            w.bvy += FALL * STEP;
            w.bx += w.bvx * STEP;
            w.by += w.bvy * STEP;
            w.spin += (if w.bvx > 0 { 1.0 } else { -1.0 }) * 9 * STEP;
            w.gap -= STEP;
            if w.gap <= 0 && w.count < 400 {
                w.dots[w.count] = Dot { w.bx, w.by - 11, w.p + base };
                w.count += 1;
                w.gap = 0.045;
            }
            if w.bvy > 0 && w.by >= TOP && w.by < TOP + 8 && w.bx > LEFT - 3 && w.bx < RIGHT + 3 {
                w.by = TOP; w.bvx = 0; w.bvy = 0; w.air = false; w.spin = 0; w.grace = 0.35;
            }
            if out_of_bounds(w.bx, w.by) {
                w.kox = clamp(w.bx, 0.0, 160.0);
                w.koy = clamp(w.by, 0.0, 100.0);
                w.ko_age = 0;
                w.gone = 1.0;
                w.stocks -= 1;
                w.air = false;
            }
        } else {
            w.grace = max(0.0, w.grace - STEP);
        }
        if ctrl.action_pressed && w.cd <= 0 {
            w.cd = 0.4;
            w.swing = 0;
            if !playing() { h.facing = if w.bx > h.x { 1.0 } else { -1.0 }; }
            let near = abs(w.bx - h.x) < 30 && (w.bx - h.x) * h.facing > 0 && abs(w.by - h.y) < 24;
            if near && !w.air && w.grace <= 0 {
                // The hit: add to the percentage first, then launch by the new percentage.
                w.p += HIT;
                let v = launch_speed(w.p + base, scaled);
                w.bvx = h.facing * v * cos(ANGLE);
                w.bvy = -v * sin(ANGLE);
                w.air = true;
                w.by -= 1;
                w.flash = 0;
                w.freeze = 0.07;
                w.count = 0;
            }
        }
    }
}

fn slash(h: Body, age: f64) {
    guard age >= 0 && age < 0.12 else { return; }
    let f = h.facing;
    let sweep = age / 0.12;
    for i in 6 {
        let u0 = i / 6.0;
        let u1 = (i + 1) / 6.0;
        let a0 = -1.2 + 2.2 * mix_value(max(0.0, sweep * 1.6 - 0.6), min(1.0, sweep * 1.6), u0);
        let a1 = -1.2 + 2.2 * mix_value(max(0.0, sweep * 1.6 - 0.6), min(1.0, sweep * 1.6), u1);
        let cx = h.x + 3 * f;
        let cy = h.y - 14;
        quad(cx + cos(a0) * 24 * f, cy + sin(a0) * 16, cx + cos(a1) * 24 * f, cy + sin(a1) * 16,
             cx + cos(a1) * 17 * f, cy + sin(a1) * 11, cx + cos(a0) * 17 * f, cy + sin(a0) * 11,
             if u0 < 0.5 { SKY } else { WHITE });
    }
}

// A number made of squares, in a 3 x 5 pixel font. `%` is the last glyph.
fn glyph(x: f64, y: f64, g: i64, size: f64, c: const u8[:]) {
    let bits = DIGITS[g];
    for row in 5 {
        for col in 3 {
            let on = (bits / (1 << (14 - (row * 3 + col)))) % 2 == 1;
            if on { rect(x + col * size, y + row * size, size, size, c); }
        }
    }
}

fn percent(x: f64, y: f64, value: i64, size: f64, c: const u8[:]) {
    var at = x;
    if value >= 100 { glyph(at, y, value / 100 % 10, size, c); at += size * 4; }
    if value >= 10 { glyph(at, y, value / 10 % 10, size, c); at += size * 4; }
    glyph(at, y, value % 10, size, c);
    at += size * 4;
    glyph(at, y, 10, size, c);
}

export "percent-knockback" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let scaled = toggle("scale");
    let base = number_control("percent", 0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), scaled, base);
    }

    draw_image("bg/monolith.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    ledge(14, 70, 132, 14, "steel");
    let h = w.a;
    let total = w.p + base;

    // Past launches, tinted by the percentage they were hit at.
    for k in 400 {
        if k < w.count {
            let d = w.dots[k];
            let c = if d.p < 45 { MINT } else if d.p < 85 { GOLD } else { PINK };
            opacity(0.8);
            rect(d.x - 0.7, d.y - 0.7, 1.6, 1.6, c);
            opacity(1);
        }
    }

    // Where the next hit would send it, from the side the knight is on.
    if w.gone <= 0 && !w.air {
        // The side it will be hit from: the knight's, or the one that keeps it near the middle.
        let dir = if playing() { if w.bx > h.x { 1.0 } else { -1.0 } } else if w.bx > 80 { -1.0 } else { 1.0 };
        let v = launch_speed(total + HIT, scaled);
        let ko = will_ko(w.bx, total + HIT, scaled, dir);
        var landed = false;
        var out = false;
        var qx = w.bx;
        var qy = TOP;
        var vx = dir * v * cos(ANGLE);
        var vy = -v * sin(ANGLE);
        for k in 90 {
            if !landed && !out {
                for sub in 2 {
                    vy += FALL * 0.016;
                    qx += vx * 0.016;
                    qy += vy * 0.016;
                }
                if vy > 0 && qy >= TOP && qx > LEFT - 3 && qx < RIGHT + 3 { landed = true; }
                if out_of_bounds(qx, qy) { out = true; }
                if !out {
                    opacity(0.45);
                    rect(qx - 1.6, qy - 12.6, 3.2, 3.2, INK);
                    opacity(1);
                    rect(qx - 1, qy - 12, 2, 2, if ko { RED } else { WHITE });
                }
            }
        }
    }

    let flying = w.air;
    if w.gone <= 0 {
        opacity(0.35);
        ell(w.bx, TOP, 7, 1.5, "#000000");
        opacity(1);
        let bpose = if flying { DESCEND } else if w.flash < 0.3 { LAND } else { STAND };
        let cx = w.bx;
        let cy = w.by - 12;
        let whiten = w.flash < 0.12;
        sprite(bpose, cx, cy, 2, 2, if whiten { "white" } else { "base" }, "pilot", w.spin, 6, 6, false);
    }
    opacity(0.35);
    ell(h.x, TOP, 7, 1.5, "#000000");
    opacity(1);
    let hpose = if w.swing < 0.2 { REACH } else if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    actor(h.x, h.y, hpose, 2, "base", "courier-tail", h.facing < 0);
    slash(h, w.swing);

    // Knockout: a burst at the edge of the screen where it left.
    if w.ko_age < 0.7 {
        let u = w.ko_age / 0.7;
        additive(true);
        opacity(1 - u);
        glow(w.kox, w.koy, 14 + 22 * u, 255, 230, 160);
        for r in 10 {
            let a = r * PI / 5;
            let l0 = 6 + 26 * u;
            line(w.kox + cos(a) * l0, w.koy + sin(a) * l0, w.kox + cos(a) * (l0 + 10), w.koy + sin(a) * (l0 + 10), WHITE);
        }
        additive(false);
        opacity(1);
    }

    // The percentage: white while low, then yellow, orange and red as it climbs.
    opacity(0.7);
    rect(4, 86, 70, 12, "#05060f");
    opacity(1);
    let shown = floor(total) as i64;
    let c = if total < 45 { WHITE } else if total < 85 { SUN } else if total < 120 { "#ff9d3d" } else { RED };
    percent(8, 89, shown, 1.6, c);
    for i in 3 {
        ell(60 + i * 4.5, 92, 1.6, 1.6, if i < w.stocks { MINT } else { "#2a2f4a" });
    }
    signal_jump(clock.prev.jump);
}

// Would a hit at this percentage and direction carry it out of the game, not back onto the platform?
fn will_ko(x0: f64, percent: f64, scaled: bool, dir: f64) -> bool {
    let v = launch_speed(percent, scaled);
    var qx = x0;
    var qy = TOP;
    var vx = dir * v * cos(ANGLE);
    var vy = -v * sin(ANGLE);
    for k in 220 {
        vy += FALL * 0.016;
        qx += vx * 0.016;
        qy += vy * 0.016;
        if vy > 0 && qy >= TOP && qx > LEFT - 3 && qx < RIGHT + 3 { return false; }
        if out_of_bounds(qx, qy) { return true; }
    }
    return false;
}
