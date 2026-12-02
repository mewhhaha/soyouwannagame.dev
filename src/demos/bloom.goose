namespace bloom_lesson;
import stage;
import std;
import math;

var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];
// The glow is worked out at half size, 80 × 50, with three numbers (red, green, blue) per pixel.
var glow: f64[12000] = [0.0;12000];
var temp: f64[12000] = [0.0;12000];

let LOOP = 6.0;

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

// ---------- the neon scene ----------

// x, y and heading of the ship, which loops in a figure of eight.
fn ship_at(t: f64) -> f64[3] {
    let a = t * PI / 3;
    return [80 + 34 * sin(a), 52 + 20 * sin(2 * a), atan2(40 * cos(2 * a), 34 * cos(a))];
}
fn enemy_at(i: i64, t: f64) -> f64[2] {
    let seed = i * 9.7 + 0.5;
    return [80 + 66 * sin(t * (0.3 + 0.1 * noise(seed)) + 6 * noise(seed + 1)),
            50 + 38 * sin(t * (0.4 + 0.1 * noise(seed + 2)) + 6 * noise(seed + 3))];
}
// Enemies 0, 1 and 2 blow up in turn, two seconds apart. This is how long ago enemy e did.
fn since_blast(e: i64, t: f64) -> f64 { (t + e * 2) % LOOP }
fn blast_at(e: i64, t: f64) -> f64[2] { enemy_at(e, t - since_blast(e, t)) }
fn hole_at(t: f64) -> f64[2] { [118 + 14 * sin(t * PI / 3), 34 + 8 * cos(t * PI / 3)] }

// The black hole sucks the grid in; each explosion pushes it out in a ripple.
fn warp(x: f64, y: f64, time: f64) -> f64[2] {
    let hole = hole_at(time);
    let pull = 9 * exp(-((hole[0] - x) * (hole[0] - x) + (hole[1] - y) * (hole[1] - y)) / 260);
    let reach = max(1.0, hypot(hole[0] - x, hole[1] - y));
    var out = [x + (hole[0] - x) * pull / reach, y + (hole[1] - y) * pull / reach];
    for e in 3 {
        let age = since_blast(e, time) / 2;
        let c = blast_at(e, time);
        let d = max(1.0, hypot(x - c[0], y - c[1]));
        let push = 7 * max(0.0, 1 - age) * exp(-(d - age * 80) * (d - age * 80) / 80);
        out = [out[0] + (x - c[0]) / d * push, out[1] + (y - c[1]) / d * push];
    }
    return out;
}

// A dim blue grid, every fourth line a little brighter. Each crossing is moved by warp().
fn draw_grid(time: f64) {
    for j in 11 {
        for i in 17 {
            let a = warp(i * 10.0 + 0.5, j * 10.0 + 0.5, time);
            let right = warp(i * 10.0 + 10.5, j * 10.0 + 0.5, time);
            let down = warp(i * 10.0 + 0.5, j * 10.0 + 10.5, time);
            if i < 16 { line(a[0], a[1], right[0], right[1], if j % 4 == 2 { "#25368c" } else { "#131b4c" }); }
            if j < 10 { line(a[0], a[1], down[0], down[1], if i % 4 == 2 { "#25368c" } else { "#131b4c" }); }
        }
    }
}

// A closed loop of lines through (x, y) pairs, turned by angle and placed at (cx, cy).
fn outline(points: const f64[:], cx: f64, cy: f64, angle: f64, size: f64, color: const u8[:]) {
    let c = cos(angle) * size;
    let s = sin(angle) * size;
    let n = points.len / 2;
    for i in n {
        let j = (i + 1) % n;
        line(cx + points[2 * i] * c - points[2 * i + 1] * s, cy + points[2 * i] * s + points[2 * i + 1] * c,
             cx + points[2 * j] * c - points[2 * j + 1] * s, cy + points[2 * j] * s + points[2 * j + 1] * c, color);
    }
}

let CLAW = [5.0, -3.0, -3.0, -5.0, -5.0, 0.0, -3.0, 5.0, 5.0, 3.0, 0.0, 1.5, -2.0, 0.0, 0.0, -1.5];
let DIAMOND = [0.0, -5.0, 3.5, 0.0, 0.0, 5.0, -3.5, 0.0];
let SQUARE = [-3.5, -3.5, 3.5, -3.5, 3.5, 3.5, -3.5, 3.5];
let PINWHEEL = [0.0, 0.0, 5.0, -5.0, 5.0, 0.0, 0.0, 0.0, 5.0, 5.0, 0.0, 5.0, 0.0, 0.0, -5.0, 5.0,
                -5.0, 0.0, 0.0, 0.0, -5.0, -5.0, 0.0, -5.0];

fn draw_enemies(time: f64) {
    for i in 7 {
        if i < 3 && since_blast(i, time) < 1.5 { continue; }
        let p = enemy_at(i, time);
        match i % 3 {
            0 => outline(DIAMOND[..], p[0], p[1], 0, 1 + 0.12 * sin(time * 9 + i), "#5ff6ff"),
            1 => outline(PINWHEEL[..], p[0], p[1], time * 3 + i, 0.8, "#c99bff"),
            _ => {
                outline(SQUARE[..], p[0], p[1], time * 1.3 + i, 1, "#8dff6a");
                outline(SQUARE[..], p[0], p[1], -time * 1.3 - i, 0.45, "#8dff6a");
            },
        }
    }
}

// Each explosion flashes a ring, then throws sparks in the enemy's colour that slow down and fade.
fn draw_sparks(time: f64) {
    additive(true);
    for e in 3 {
        let seconds = since_blast(e, time);
        let c = blast_at(e, time);
        opacity(clamp(1 - seconds * 3, 0.0, 1.0));
        ring(c[0], c[1], 3 + seconds * 60, "#fff6d8");
        opacity(clamp(1.5 - seconds, 0.0, 1.0));
        for i in 40 {
            let a = 2 * PI * noise(i + e * 40.0);
            let speed = 50 + 90 * noise(i * 1.7 + e);
            let reach = speed * (1 - exp(-2.5 * seconds)) / 2.5;
            let tail = 1.5 + speed * exp(-2.5 * seconds) * 0.08;
            let x = c[0] + cos(a) * reach;
            let y = c[1] + sin(a) * reach;
            line(x, y, x - cos(a) * tail, y - sin(a) * tail,
                 if i % 3 == 0 { "#fff6d8" } else if e == 0 { "#5ff6ff" } else if e == 1 { "#c99bff" } else { "#8dff6a" });
        }
    }
    additive(false);
    opacity(1);
}

fn paint_scene(time: f64) {
    buffer_start(160, 100, 1);
    rect(0, 0, 160, 100, "#04040c");
    draw_grid(time);
    let hole = hole_at(time);
    ring(hole[0], hole[1], 4.5 + 0.6 * sin(time * 8), "#ff5a4e");
    ring(hole[0], hole[1], 2.5, "#ffb08a");
    draw_sparks(time);
    draw_enemies(time);
    // Bullets stream from the ship's nose.
    for k in 10 {
        let fired = floor(time / 0.12) * 0.12 - k * 0.12;
        let from = ship_at(fired);
        let a = from[2] + 0.18 * sin(fired * 11);
        let x = from[0] + cos(a) * (time - fired) * 150;
        let y = from[1] + sin(a) * (time - fired) * 150;
        line(x, y, x - cos(a) * 3, y - sin(a) * 3, "#fff27a");
    }
    let ship = ship_at(time);
    outline(CLAW[..], ship[0], ship[1], ship[2], 1, "#ffffff");
    buffer_end();
    read_buffer(scene[..]);
}

// ---------- the bloom ----------

// 1. Bright pass: keep only pixels whose luminance clears the threshold (the rest count as black),
// averaging each 2 × 2 block into one pixel of the half-size glow image.
fn bright_pass(threshold: f64) {
    for y in 50 {
        for x in 80 {
            let g = (y * 80 + x) * 3;
            for c in 3 { glow[g + c] = 0; }
            for k in 4 {
                let i = ((2 * y + k / 2) * 160 + 2 * x + k % 2) * 4;
                let luminance = (0.2126 * scene[i] + 0.7152 * scene[i + 1] + 0.0722 * scene[i + 2]) / 255;
                // A short ramp instead of a hard cut, so thin lines don't flicker as they move.
                let keep = clamp((luminance - threshold) / 0.08 + 0.5, 0.0, 1.0) / 4;
                for c in 3 { glow[g + c] += scene[i + c] * keep; }
            }
        }
    }
}

// 2. Separable Gaussian blur: blur along x into temp, then along y back into glow.
// Two 19-tap passes cost far less than one 19 × 19 pass and give the same result.
// The weights fall off as exp(-k² / 18) from the centre tap and add up to 1.
let WEIGHTS = [0.1332, 0.1260, 0.1066, 0.0808, 0.0548, 0.0332, 0.0180, 0.0088, 0.0038, 0.0015];
fn blur(src: f64[:], dst: f64[:], step_x: i64, step_y: i64) {
    for y in 50 {
        for x in 80 {
            for c in 3 {
                var sum = 0.0;
                for k in -9..10 {
                    let sx = clamp(x + k * step_x, 0, 79);
                    let sy = clamp(y + k * step_y, 0, 49);
                    sum += src[(sy * 80 + sx) * 3 + c] * WEIGHTS[abs(k)];
                }
                dst[(y * 80 + x) * 3 + c] = sum;
            }
        }
    }
}

export "bloom" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let threshold = number_control("threshold", 0.6);
    let strength = number_control("glow", 1);
    paint_scene(time);
    bright_pass(threshold);
    blur(glow[..], temp[..], 1, 0);
    blur(temp[..], glow[..], 0, 1);
    // 3. Add the blurred light back on top of the original. The lines stand for light brighter
    // than a screen can show, so the glow is boosted before it is added.
    for y in 100 {
        for x in 160 {
            let i = (y * 160 + x) * 4;
            let g = ((y / 2) * 80 + x / 2) * 3;
            put_rgb(pixels[..], x, y, scene[i] + 8 * strength * glow[g],
                scene[i + 1] + 8 * strength * glow[g + 1], scene[i + 2] + 8 * strength * glow[g + 2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
