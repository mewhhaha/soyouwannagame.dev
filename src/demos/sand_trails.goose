namespace sand_trails_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 34.0;
let LOOP = 12.0;
let R = 4.5;            // radius of the furrow the traveller ploughs, in pixels

var pixels: u8[64000] = [0;64000];
var base: f64[16000] = [0.0;16000];   // the dunes: fixed, never edited
var dent: f64[16000] = [0.0;16000];   // the trail map: -1 is a full-depth furrow, positive is a pushed-up lip
var spare: f64[16000] = [0.0;16000];
var ready = false;

struct Walker {
    x: f64 = 80, y: f64 = 74, vx: f64 = 0, vy: f64 = 0, angle: f64 = 0,
    scarf_x: f64[10] = [80.0;10], scarf_y: f64[10] = [74.0;10], tick: i64 = 0,
}
var w = Walker {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;

fn hash2(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// The dunes: a few slow sine waves that bend each other, plus fine wind ripples on top.
fn dune(x: f64, y: f64) -> f64 {
    let broad = 3.0 * sin(x * 0.04 + 1.3 * sin(y * 0.03) + 0.5) + 1.8 * sin(y * 0.05 + x * 0.02 + 2.0);
    let ripple = 0.07 * sin(x * 0.5 + y * 0.22 + 6 * sin(y * 0.05 + x * 0.025));
    return broad + ripple;
}

fn clear_sand() {
    for y in 100 {
        for x in 160 {
            base[y * 160 + x] = dune(x, y);
            dent[y * 160 + x] = 0.0;
        }
    }
    w = Walker {};
    ready = true;
}

// Press the traveller's robe into the map: a soft round dent in the middle, and a small lip of
// displaced sand just outside it. Deeper marks are never made shallower by a later stamp.
fn stamp(cx: f64, cy: f64) {
    let x0 = max(floor(cx - R * 1.6) as i64, 1);
    let x1 = min(ceil(cx + R * 1.6) as i64, 158);
    let y0 = max(floor(cy - R * 1.6) as i64, 1);
    let y1 = min(ceil(cy + R * 1.6) as i64, 98);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let d = hypot(x - cx, y - cy) / R;
            let i = y * 160 + x;
            if d < 1 {
                let s = 1 - d * d;
                dent[i] = min(dent[i], -s * s);
            } else if d < 1.6 {
                let lip = 0.28 * sin(PI * (d - 1) / 0.6);
                if dent[i] >= 0 { dent[i] = max(dent[i], lip); }
            }
        }
    }
}

// Nobody pointing or playing: walk a loop across the dunes. Pointing steers toward the pointer instead.
fn replay() -> Input {
    if aiming && !playing() {
        let dx = aim_x - w.x;
        let dy = aim_y - w.y;
        let d = hypot(dx, dy);
        if d > 3 { return Input { x: dx / d, y: dy / d }; }
        return Input {};
    }
    // A slow Lissajous curve across the dunes; the traveller walks toward wherever it is now.
    let t = sim_time();
    let dx = 80 + 58 * sin(0.42 * t) - w.x;
    let dy = 50 + 28 * sin(0.63 * t + 1) - w.y;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 3, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn step(ctrl: Pad) {
    w.vx = approach(w.vx, ctrl.x * RUN, 400 * STEP);
    w.vy = approach(w.vy, ctrl.y * RUN, 400 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 8.0, 152.0);
    w.y = clamp(w.y + w.vy * STEP, 10.0, 90.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 3 {
        w.angle = atan2(w.vy, w.vx);
        stamp(w.x, w.y);
    }
    w.tick += 1;
    if w.tick % 6 == 0 {
        for i in 9 {
            w.scarf_x[9 - i] = w.scarf_x[8 - i];
            w.scarf_y[9 - i] = w.scarf_y[8 - i];
        }
        w.scarf_x[0] = w.x;
        w.scarf_y[0] = w.y;
    }
}

// Sand slumps: every cell drifts toward its neighbours' average (the furrow's edges soften) and
// toward flat (it fills in). `fill` sets how fast.
fn settle(dt: f64, fill: f64) {
    let rate = clamp(fill * dt, 0.0, 0.5);
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let l = dent[y * 160 + max(x - 1, 0)];
            let r = dent[y * 160 + min(x + 1, 159)];
            let u = dent[max(y - 1, 0) * 160 + x];
            let d = dent[min(y + 1, 99) * 160 + x];
            let mid = dent[i];
            let soft = mid + 0.9 * rate * ((l + r + u + d) * 0.25 - mid);
            spare[i] = soft * (1 - 1.1 * rate);
        }
    }
    for i in 16000 { dent[i] = spare[i]; }
}

fn height(x: i64, y: i64, depth: f64) -> f64 {
    let i = clamp(y, 0, 99) * 160 + clamp(x, 0, 159);
    return base[i] + dent[i] * depth;
}

fn shade(time: f64, depth: f64, light: f64, glitter: bool) {
    let lx = cos(light) * 0.75;
    let ly = sin(light) * 0.75;
    let lz = 0.55;
    let ln = sqrt(lx * lx + ly * ly + lz * lz);
    for y in 100 {
        for x in 160 {
            // The slope is how fast the height changes: compare the cells either side.
            let sx = (height(x + 1, y, depth) - height(x - 1, y, depth)) * 0.5;
            let sy = (height(x, y + 1, depth) - height(x, y - 1, depth)) * 0.5;
            let nl = sqrt(sx * sx + sy * sy + 1);
            let lit = clamp((-sx * lx - sy * ly + lz) / (nl * ln), 0.0, 1.0);
            let t = clamp((lit - 0.42) * 3.0, 0.0, 1.0);
            // Three tones along the way from shadow to light, like Journey's gold-and-ember sand.
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if t < 0.5 {
                let u = t * 2;
                r = mix_value(112, 224, u);
                g = mix_value(46, 128, u);
                b = mix_value(52, 70, u);
            } else {
                let u = t * 2 - 1;
                r = mix_value(224, 255, u);
                g = mix_value(128, 224, u);
                b = mix_value(70, 150, u);
            }
            // Deep in the furrow, less sky reaches the sand.
            let pit = clamp(-dent[y * 160 + x], 0.0, 1.0);
            let dark = 1 - 0.28 * pit * min(depth, 2.0);
            var spark = 0.0;
            if glitter && lit > 0.7 {
                let phase = hash2(x * 3.7, y * 9.1);
                let blink = hash2(x + 31.0 * floor(time * 4 + phase * 8), y);
                if phase > 0.965 && blink > 0.5 { spark = 300 * (lit - 0.6); }
            }
            put_rgb(pixels[..], x, y, r * dark + spark, g * dark + spark, b * dark + spark * 0.8);
        }
    }
}

// The traveller from above: a red robe, a pale hood and a gold scarf trailing in their own tracks.
fn draw_traveller(time: f64) {
    let moving = hypot(w.vx, w.vy) > 3;
    ell(w.x + 1, w.y + 2, 5, 3.4, "#6a2a2a");
    for i in 9 {
        let flutter = if moving { 1.2 * sin(time * 9 + i) } else { 0.0 };
        let fade = 1 - i / 10.0;
        let ax = w.scarf_x[i] + flutter * 0.5;
        let ay = w.scarf_y[i] + flutter;
        let bx = w.scarf_x[i + 1] + flutter * 0.5;
        let by = w.scarf_y[i + 1] + flutter;
        let half = 1.7 * fade;
        quad(ax, ay - half, bx, by - half, bx, by + half, ax, ay + half, if i % 2 == 0 { "#ffd98a" } else { "#f3b95c" });
    }
    save();
    translate(w.x, w.y);
    rotate(w.angle);
    ell(0, 0, 5.4, 3.8, "#c23a35");
    ell(-1.2, 0, 3.6, 2.7, "#a82c2e");
    ell(2.2, 0, 2.3, 2.3, "#f0dbb4");
    restore();
}

export "sand-trails" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let depth = number_control("depth", 1.5);
    let fill = number_control("fill", 0.15);
    let light = number_control("light", 5.3);
    let glitter = toggle("glitter");
    aiming = hover;
    aim_x = px;
    aim_y = py;

    let steps, reset = advance(time, dt, LOOP);
    if reset || !ready { clear_sand(); }
    for i in steps {
        step(tick(replay()));
    }
    settle(clamp(dt, 0.0, 0.05), fill);
    shade(time, depth, light, glitter);
    pixel_buffer(pixels[..], 160, 100);
    draw_traveller(time);
}
