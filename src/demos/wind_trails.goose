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
    for i in 90 {
        let x = -2 + 164 * hash(i * 3.1);
        let root = 80 + 16 * hash(i * 7.7);
        let tall = 6 + 8 * hash(i * 5.3) + (root - 80) * 0.3;
        let lean = if on { 2 + 7 * gust(x, t) + 0.6 * sin(t * 5 + x) } else { 1.0 };
        let shade = if hash(i * 9.1) < 0.5 { "#3d7b55" } else { "#62a64c" };
        let w = 0.6 + 0.03 * tall;
        let mx = x + lean * 0.35;
        let my = root - tall * 0.55;
        quad(x - w, root, x + w, root, mx + w * 0.5, my, mx - w * 0.5, my, shade);
        quad(mx - w * 0.5, my, mx + w * 0.5, my, x + lean, root - tall + lean * lean * 0.03, x + lean, root - tall + lean * lean * 0.03, "#8fd05a");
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
    let thick = number_control("width", 1.4);
    let curl = number_control("curl", 9);
    let leaning = toggle("lean");

    draw_image("bg/islands.webp");
    let sway = if leaning { 0.02 + 0.07 * gust(110, time) } else { 0.0 };
    lean_fir(100, 22, 40, 58, sway);
    lean_fir(134, 34, 30, 44, sway * 1.2);
    rect(0, 79, 160, 22, "#1d4030");
    rect(0, 84, 160, 20, "#17362a");
    grass(time, leaning);

    for k in RIBBONS {
        let phase = time / PERIOD + k * 0.2;
        let head = (phase % 1.0) * (1 + length) - 0.0;
        let base = 26 + 11 * k;
        trail(k, head, length, thick, curl, -40.0, base);
    }
    // Pointing releases a ribbon from the pointer: its loop opens right where you aim.
    if hover {
        let head = 0.35 + 0.5 * ((time * 0.5) % 1.0);
        trail(9.0, head, length, thick, curl, px - SPAN * 0.45, py);
    }
}
