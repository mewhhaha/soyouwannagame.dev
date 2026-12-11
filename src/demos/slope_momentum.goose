namespace slope_momentum_lesson;
import stage;
import kit;
import std;
import math;

let R = 6.0;            // ball radius
let ACC = 70.0;         // running acceleration
let DECEL = 210.0;      // braking when the stick points the other way
let FRICTION = 70.0;
let SLOPE = 75.0;       // how hard a 90 degree slope would pull, per second
let AIR_G = 300.0;
let JUMP = 130.0;

// The track: a hill, a flat valley, a ramp that ends in a lip, and a landing strip beyond it.
fn surface(x: f64) -> f64 {
    if x < 22 { return 26.0; }
    if x < 64 { return 26.0 + 54.0 * (0.5 - 0.5 * cos((x - 22) / 42.0 * 3.14159265)); }
    if x < 76 { return 80.0; }
    if x < 108 {
        let t = (x - 76) / 32.0;
        return 80.0 - 20.0 * t * t;
    }
    return 80.0;
}
// Rise over run, measured behind the ball so the lip's drop does not read as a wall.
fn gradient(x: f64) -> f64 { return clamp(surface(x) - surface(x - 1.0), -3.0, 3.0); }

struct World {
    x: f64 = 24,           // where the ball touches the track
    ground: f64 = 0,       // ground speed: how fast it moves along the track
    air: bool = false,
    cx: f64 = 0, cy: f64 = 0, vx: f64 = 0, vy: f64 = 0,   // used while flying
    roll: f64 = 0, age: f64 = 0,
    trail: f64[40] = [0.0; 40], trail_n: i64 = 0, trail_age: f64 = 0,
    land_x: f64 = -1, land_age: f64 = 9,
}
var w = World {};

// Where the ball's centre is while it rolls: one radius off the track, along its normal.
fn centre(x: f64) -> f64, f64 {
    let g = gradient(x);
    let len = sqrt(1.0 + g * g);
    return x + R * g / len, surface(x) - R / len;
}

fn replay(world: World) -> Input {
    return Input { x: if world.age > 0.4 { 1.0 } else { 0.0 } };
}

fn step(ctrl: Pad, on: bool, top: f64) {
    w.age += STEP;
    w.land_age += STEP;
    w.trail_age += STEP;
    if w.air {
        w.vy += AIR_G * STEP;
        w.cx += w.vx * STEP;
        w.cy += w.vy * STEP;
        w.roll += w.vx * STEP / R;
        if w.trail_n < 20 && w.trail_age >= w.trail_n * 0.035 {
            w.trail[w.trail_n * 2] = w.cx;
            w.trail[w.trail_n * 2 + 1] = w.cy;
            w.trail_n += 1;
        }
        if w.cy >= surface(w.cx) - R && w.vy > 0 {
            // Landing: keep the part of the speed that points along the ground.
            let g = gradient(w.cx);
            w.ground = (w.vx + w.vy * g) / sqrt(1.0 + g * g);
            w.x = w.cx;
            w.air = false;
            w.land_x = w.cx;
            w.land_age = 0;
        }
        return;
    }
    let g = gradient(w.x);
    let len = sqrt(1.0 + g * g);
    // Running: push toward the stick up to the top speed, never beyond it.
    // Braking is stronger, and with no stick friction slows the ball.
    if ctrl.x != 0 {
        if w.ground * ctrl.x < 0 {
            w.ground += ctrl.x * DECEL * STEP;
        } else if abs(w.ground) < top {
            w.ground = clamp(w.ground + ctrl.x * ACC * STEP, -top, top);
        }
    } else {
        w.ground -= min(abs(w.ground), FRICTION * STEP) * (if w.ground > 0 { 1.0 } else { -1.0 });
    }
    // The slope term: ground speed grows going down and shrinks going up, in proportion to
    // the sine of the slope angle. It is not capped by the top speed.
    if on { w.ground += SLOPE * g / len * STEP; }
    if ctrl.jump_pressed {
        w.air = true;
        w.cx, w.cy = centre(w.x);
        w.vx = (w.ground + JUMP * g) / len;
        w.vy = (w.ground * g - JUMP) / len;
        w.trail_n = 0;
        w.trail_age = 0;
        return;
    }
    let before = surface(w.x);
    w.x += w.ground / len * STEP;
    w.roll += w.ground * STEP / R;
    if w.x < 0 { w.x = 0; w.ground = 0; }
    if surface(w.x) - before > 4 {
        // The track fell away under the ball: it leaves along the slope it was on.
        w.air = true;
        w.cx, w.cy = centre(w.x - w.ground / len * STEP);
        w.vx = w.ground / len;
        w.vy = w.ground * g / len;
        w.trail_n = 0;
        w.trail_age = 0;
    }
}

// Iconic Green Hill Zone checkered ochre-and-brown soil terrain with lush emerald grass edge!
fn draw_terrain(time: f64) {
    let tile = 6.0;
    for ix in 80 {
        let x0 = (ix as f64) * 2.0;
        let x1 = x0 + 2.0;
        let sample_x1 = if x0 < 108.0 && x1 >= 108.0 { 107.99 } else { x1 };
        let a = surface(x0);
        let b = surface(sample_x1);

        // Solid deep umber soil base prevents any subpixel hairline seams between checker tiles.
        quad(x0, a, x1 + 0.25, b, x1 + 0.25, 100.0, x0, 100.0, "#6e310e");

        // Stamp only the bright ochre checker squares cleanly clipped beneath the curved slope!
        let col_idx = (floor(x0 / tile) as i64);
        let row_start = (floor(min(a, b) / tile) as i64);
        let row_end = (ceil(100.0 / tile) as i64);
        for row in row_start..row_end {
            if (col_idx + row) % 2 == 0 {
                let y0 = (row as f64) * tile;
                let y1 = min(100.0, y0 + tile);
                let tl = max(y0, a);
                let tr = max(y0, b);
                let bl = max(y1, a);
                let br = max(y1, b);
                if bl > tl || br > tr {
                    let shade = if y0 > 76.0 { "#ad5619" } else { "#cf7321" };
                    quad(x0, tl, x1 + 0.15, tr, x1 + 0.15, br, x0, bl, shade);
                }
            }
        }
    }

    // Crisp vertical shadow edge on the ramp drop-off wall at x = 108.
    line_w(108.0, 60.0, 108.0, 80.5, "#3d1a07", 1.3);

    // Lush emerald Green Hill grass crust & hanging zig-zag turf teeth along the slope!
    for ix in 80 {
        let x0 = (ix as f64) * 2.0;
        let x1 = x0 + 2.0;
        let sample_x1 = if x0 < 108.0 && x1 >= 108.0 { 107.99 } else { x1 };
        let a = surface(x0);
        let b = surface(sample_x1);

        // Deep forest shadow under the overhanging grass lip.
        quad(x0, a + 2.8, x1 + 0.15, b + 2.8, x1 + 0.15, b + 4.8, x0, a + 4.8, "#14591f");
        // Vibrant Green Hill emerald grass band.
        quad(x0, a - 0.3, x1 + 0.15, b - 0.3, x1 + 0.15, b + 3.1, x0, a + 3.1, "#22c43a");
        // Sunlit bright lime top highlight edge.
        quad(x0, a - 0.5, x1 + 0.15, b - 0.5, x1 + 0.15, b + 1.0, x0, a + 1.0, "#8cf542");

        // Zig-zag grass tooth every 2 strips.
        if ix % 2 == 0 {
            let mx = (x0 + x1) * 0.5;
            let my = (a + b) * 0.5;
            tri(x0 - 0.4, a + 2.8, x1 + 1.6, b + 2.8, mx + 0.5, my + 5.6, "#1da332");
        }
        // Tropical grass tufts swaying gently along the ridge.
        if ix % 5 == 1 && x0 != 108.0 {
            let sway = sin(time * 3.5 + x0 * 0.2) * 0.6;
            tri(x0 - 0.8, a, x0 + 0.8, a, x0 + sway, a - 2.6, "#3ce047");
        }
    }

    // Tiny iconic Green Hill sunflower blooming on the starting hilltop!
    let fx = 9.0;
    let fy = 26.0;
    line_w(fx, fy, fx, fy - 7.5, "#1d8c2c", 1.1);
    for p in 6 {
        let ang = p * 1.0472 + sin(time * 2.0) * 0.12;
        ell(fx + cos(ang) * 2.3, fy - 8.5 + sin(ang) * 2.3, 1.3, 1.3, "#ffdf33");
    }
    ell(fx, fy - 8.5, 1.6, 1.6, "#7a3b14");
    ell(fx - 0.4, fy - 8.9, 0.5, 0.5, "#ffe875");
}

fn draw_spinner(bx: f64, by: f64, speed: f64, top: f64) {
    let boosted = abs(speed) > top + 1.0;
    let spd_u = clamp(abs(speed) / 115.0, 0.0, 1.0);

    // Direction vector for the speed slipstream behind the spinning spinner.
    var dir_x = 1.0;
    var dir_y = 0.0;
    if w.air {
        let vlen = max(hypot(w.vx, w.vy), 0.1);
        dir_x = w.vx / vlen;
        dir_y = w.vy / vlen;
    } else {
        let g = gradient(w.x);
        let len = sqrt(1.0 + g * g);
        let sgn = if w.ground >= 0 { 1.0 } else { -1.0 };
        dir_x = sgn / len;
        dir_y = sgn * g / len;
    }

    // Contact shadow along the grass when rolling.
    if !w.air {
        opacity(0.38);
        ell(w.x, surface(w.x) + 0.8, 5.8, 1.5, "#0d3312");
        opacity(1.0);
    }

    // Sparkling golden & electric-cobalt speed trail when rolling fast or slope-boosted!
    if spd_u > 0.28 {
        additive(true);
        let t_len = 8.0 + 18.0 * spd_u;
        opacity(0.35 * spd_u);
        line_w(bx, by, bx - dir_x * t_len, by - dir_y * t_len, if boosted { "#ffd83b" } else { "#42a4ff" }, R * 1.45);
        opacity(0.55 * spd_u);
        line_w(bx, by, bx - dir_x * (t_len * 0.7), by - dir_y * (t_len * 0.7), if boosted { "#fff49e" } else { "#9ce0ff" }, R * 0.65);

        // Sparkling golden stars trailing behind the boosted spinner.
        for k in 6 {
            let phase = (w.age * 4.5 + k * 0.17) % 1.0;
            let dist = 4.5 + phase * (10.0 + 14.0 * spd_u);
            let side = sin(k * 2.4 + w.age * 9.0) * (R * 0.75);
            let sx = bx - dir_x * dist - dir_y * side;
            let sy = by - dir_y * dist + dir_x * side;
            let a = (1.0 - phase) * (if boosted { 0.95 } else { 0.45 });
            let sr = (1.0 - phase) * (if boosted { 1.7 } else { 1.1 });
            opacity(a);
            ell(sx, sy, sr, sr, if boosted { "#ffe44d" } else { "#85dcff" });
            if boosted && k % 2 == 0 {
                cross(sx, sy, "#ffffff", sr * 1.2);
            }
        }
        additive(false);
        opacity(1.0);
    }

    // Radiant cobalt-gold aura when slope momentum breaks the top running speed!
    if boosted {
        additive(true);
        opacity(0.42);
        radial_glow(bx, by, R * 2.1, "#ffe04d", "#1878ff00");
        additive(false);
        opacity(1.0);
    }

    // Swept fins make rotation visible even as the spinner slows.
    let fins = 7;
    for i in fins {
        let a = w.roll * 1.6 + (i as f64) * (2.0 * PI / (fins as f64));
        let tip_r = R + 1.6 + 1.3 * spd_u;
        let qx = bx + cos(a) * tip_r;
        let qy = by + sin(a) * tip_r;
        let lx = bx + cos(a - 0.34) * (R - 0.8);
        let ly = by + sin(a - 0.34) * (R - 0.8);
        let rx = bx + cos(a + 0.34) * (R - 0.8);
        let ry = by + sin(a + 0.34) * (R - 0.8);
        tri(lx, ly, rx, ry, qx, qy, if i % 2 == 0 { "#aa2533" } else { "#fc5354" });
    }

    // Paint the brass hub last.
    ell(bx, by, R + 0.4, R + 0.4, "#071a4d");
    ell(bx, by, R - 0.3, R - 0.3, "#f45024");
    ell(bx - 0.8, by - 1.0, R - 1.6, R - 1.8, "#ff9c21");

    // Swirling translucent cyan-white motion-blur spin arcs inside the spinner!
    let spin = w.roll * 1.6;
    arc_stroke(bx, by, R - 1.7, spin, spin + 1.8, "#ffe388", 1.3);
    arc_stroke(bx, by, R - 1.7, spin + PI, spin + PI + 1.5, if boosted { "#fff08a" } else { "#c9f0ff" }, 1.1);
    arc_stroke(bx, by, R - 3.3, spin + 0.9, spin + 2.8, "#ffffff", 0.85);

    // Glossy specular crescent & crisp dark outline.
    ell(bx - 1.8, by - 2.2, 1.5, 1.1, "#d9f4ff");
    ring_w(bx, by, R, "#081c52", 0.9);
}

export "slope-momentum" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("on");
    let top = number_control("top", 40);
    let steps, reset = advance(time, dt, 7.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), on, top);
        if w.x > 164 || w.cx > 170 { w = World {}; }
    }

    // Coastal backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#1c94ff", "#4de0ff");
    draw_image("bg/islands.webp", 0.0, 0.0, 160.0, 100.0);

    draw_terrain(time);

    // Sparkling golden-white dots tracing the last ramp flight!
    for i in 0..w.trail_n {
        let tx = w.trail[i * 2];
        let ty = w.trail[i * 2 + 1];
        opacity(0.45);
        ell(tx, ty, 2.2, 2.2, "#ffd83b");
        opacity(0.92);
        ell(tx, ty, 1.2, 1.2, "#ffffff");
    }
    opacity(1.0);

    // Crisp dashed landing mark where the flight touched down.
    if w.land_age < 1.5 {
        let fade = 1.0 - w.land_age / 1.5;
        let ly = surface(w.land_x);
        opacity(fade * 0.7);
        line_w(w.land_x, ly - 15.0, w.land_x, ly, "#0b1a3b", 2.0, 2.2, 2.0);
        opacity(fade);
        line_w(w.land_x, ly - 15.0, w.land_x, ly, "#ffe859", 1.0, 2.2, 2.0);
        opacity(1.0);
    }

    // Roll along the surface.
    var bx = w.cx;
    var by = w.cy;
    if !w.air { bx, by = centre(w.x); }
    let speed = if w.air { sqrt(w.vx * w.vx + w.vy * w.vy) } else { w.ground };
    draw_spinner(bx, by, speed, top);

    // The speed bar turns gold above running speed.
    let boosted = abs(speed) > top + 1.0;
    opacity(0.86);
    round_rect(22.0, 3.0, 106.0, 11.5, 2.6, "#0b142b");
    opacity(1.0);
    box(22.0, 3.0, 106.0, 11.5, if boosted { "#ffe03b" } else { "#3b88f5" });
    label("SPEED", 25.5, 6.2, "#ffe03b", 4.0);

    let bar_x = 50.0;
    let bar_w = 72.0;
    round_rect(bar_x, 6.0, bar_w, 5.4, 1.4, "#182442");
    let fill_w = clamp(abs(speed) / 140.0, 0.0, 1.0) * bar_w;
    if fill_w > 0.5 {
        if boosted {
            grad_rect(bar_x, 6.0, fill_w, 5.4, "#ffe84d", "#ff9e1a", true);
        } else {
            grad_rect(bar_x, 6.0, fill_w, 5.4, "#36d9ff", "#3ef09a", true);
        }
        rect(bar_x, 6.0, fill_w, 1.3, "#ffffff");
    }
    // Crisp white tick showing the top running speed cap that slope momentum breaks past!
    let tick_x = bar_x + top / 140.0 * bar_w;
    rect(tick_x - 0.6, 4.2, 1.3, 9.0, "#ffffff");

    signal_jump(clock.prev.jump);
}
