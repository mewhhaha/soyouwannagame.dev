namespace wind_trails_lesson;
import stage;
import std;
import math;

let RIBBONS = 5;
let POINTS = 130;       // samples along one ribbon; each pair of neighbours becomes a quad
let PERIOD = 7.0;      // seconds a ribbon takes to cross the screen
let SPAN = 240.0;      // the path runs from x = -40 to x = 200

fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}

// The wind itself: the same slow gust the ribbons ride on, used again to lean the plants.
fn gust(x: f64, t: f64) -> f64 {
    let g = 0.5 + 0.5 * sin(x * 0.04 - t * 1.6);
    return g * g;
}

// Where a ribbon is when it has travelled a fraction `s` of its path. A gentle wave carries it
// across, and at `loop_at` it swings through one full loop. The loop is a cycloid: the circle's
// speed beats the forward speed, so the path doubles back on itself.
fn ease(u: f64) -> f64 { return u * u * (3 - 2 * u); }

fn path_x(s: f64, k: f64, curl: f64, start: f64) -> f64 {
    let sc = 0.3 + 0.35 * hash(k * 3.7);
    let phi = 2 * PI * ease(clamp((s - sc) / 0.07, 0.0, 1.0));
    return start + SPAN * s - curl * sin(phi);
}
fn path_y(s: f64, k: f64, curl: f64, base: f64) -> f64 {
    let sc = 0.3 + 0.35 * hash(k * 3.7);
    let phi = 2 * PI * ease(clamp((s - sc) / 0.07, 0.0, 1.0));
    return base + 7 * sin(s * 7 + k * 2.3) - curl * (1 - cos(phi));
}

// One ribbon: take POINTS samples of the path behind the head, offset each sideways along the
// normal by half the ribbon's width there, and fill each slice between neighbours with a quad.
// The width is a sine hump along the length, so both ends pinch to a point.
fn ribbon(k: f64, head: f64, length: f64, thick: f64, curl: f64, start: f64, base: f64, color: const u8[:]) {
    var ox = 0.0;
    var oy = 0.0;
    var onx = 0.0;
    var ony = 0.0;
    for i in POINTS {
        let f = i / (POINTS - 1.0);
        let s = head - length * (1 - f);
        let x = path_x(s, k, curl, start);
        let y = path_y(s, k, curl, base);
        // Tangent from a point a hair further along the path, then the normal scaled to half the width.
        let tx = path_x(s + 0.002, k, curl, start) - x;
        let ty = path_y(s + 0.002, k, curl, base) - y;
        let tl = max(hypot(tx, ty), 0.0001);
        let half = thick * pow(sin(PI * f), 0.8);
        let nx = -ty / tl * half;
        let ny = tx / tl * half;
        // Nudge each slice a little past its end so neighbouring quads overlap and no seam shows.
        let ex = tx / tl * 0.7;
        let ey = ty / tl * 0.7;
        if i > 0 {
            quad(ox - onx, oy - ony, x - nx + ex, y - ny + ey, x + nx + ex, y + ny + ey, ox + onx, oy + ony, color);
        }
        ox = x;
        oy = y;
        onx = nx;
        ony = ny;
    }
}

// A pale halo pass first, then the white core on top, so the edge looks soft and the quads never show seams.
fn trail(k: f64, head: f64, length: f64, thick: f64, curl: f64, start: f64, base: f64) {
    ribbon(k, head, length, thick * 1.6, curl, start, base, "#bfdcff");
    ribbon(k, head, length, thick, curl, start, base, "#ffffff");
}

// Grass leaning with the wind: each blade's tip is pushed along the gust, the root stays put.
fn grass(t: f64, on: bool) {
    for i in 9 {
        draw_frame("expedition/meadow.webp", 0, 0, 1, 1, i*19, 84 + 1.5*sin(i*2.7), 19.2, 20, i%2 == 1);
    }
    for i in 80 {
        let x = -6 + 172 * hash(i * 3.1);
        let y = 87 + 16 * hash(i * 7.7);
        let h = 6 + 9 * hash(i * 5.3);
        let lean = if on { 0.1 + 0.57 * gust(x, t) + 0.07 * sin(t*5 + x) } else { 0.0 };
        save();
        translate(x, y);
        matrix(1, 0, -lean, 1, 0, 0);
        draw_image("expedition/sedge.svg", -h, -h, h*2, h);
        restore();
    }
}

// A tree leans from its trunk: shear the sprite so the top moves and the base stays.
fn lean_fir(x: f64, y: f64, w: f64, h: f64, shear: f64) {
    save();
    translate(x + w / 2, y + h);
    matrix(1, 0, -shear, 1, 0, 0);
    draw_prop("fir", -w / 2, -h, w, h);
    restore();
}

export "wind-trails" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let length = number_control("length", 0.4);
    let thick = number_control("width", 1.4)*0.43;
    let curl = number_control("curl", 9);
    let leaning = toggle("lean");

    draw_image("bg/islands.webp");
    let sway = if leaning { 0.02 + 0.07 * gust(110, time) } else { 0.0 };
    lean_fir(107, 30, 40, 58, sway);
    lean_fir(134, 44, 30, 44, sway * 1.2);
    grass(time, leaning);

    for k in RIBBONS {
        let phase = time / PERIOD + k * 0.2;
        let head = (phase % 1.0) * (1 + length) - 0.0;
        let base = 26 + 11 * k;
        trail(k, head, length, thick, curl, -40.0, base);
    }
    // Leaves share the ribbon path, but turn edge-on during each tumble.
    for i in 21 {
        let k = i%RIBBONS;
        let s = (time/PERIOD + hash(i*3.1))%1.0;
        let x = path_x(s, k, curl, -40);
        let y = path_y(s, k, curl, 26 + 11*k) + 6*sin(i + time*3);
        let h = 0.35 + 1.5*abs(cos(i + time*5));
        draw_frame("expedition/leaf.svg", 0, 0, 1, 1, x, y, 3.6, h, false, sin(time*4 + i));
    }
    // Pointing releases a ribbon from the pointer: its loop opens right where you aim.
    if hover {
        let head = 0.35 + 0.5 * ((time * 0.5) % 1.0);
        trail(9.0, head, length, thick, curl, px - SPAN * 0.45, py);
    }
}
