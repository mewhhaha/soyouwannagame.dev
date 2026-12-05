namespace floor_shear_lesson;
import stage;
import std;
import math;

// A floor with no 3D in it. The floor is a flat picture, one row of tiles for every screen row.
// Rows near the horizon are drawn with small tiles, rows near the bottom with big ones, and when
// the camera pans each row slides sideways by its own amount: a lot at the bottom, a little at the
// horizon. The tiles line up into seams that run toward one point, and the eye reads a floor.
// The picture is a 320 x 200 buffer shown at half size, so the pixels stay chunky on purpose.

let SW = 320;
let SH = 200;
let HORIZON = 88;     // the first row of floor
let TILE = 20.0;      // how far the camera pans across one tile, in world units
let NEAR = 64.0;      // width of one tile on the bottom row, in pixels

var pixels: u8[256000] = [0; 256000];
// What each floor row needs, worked out once per frame.
var row_period: i64[200] = [0; 200];    // width of one tile on this row
var row_band: i64[200] = [0; 200];      // which stripe of tiles, front to back, this row is in
var row_haze: f64[200] = [0.0; 200];    // how much of the horizon colour is mixed in

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (SW * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

// The camera pans right, then back left, forever. A pure function of time, so scrubbing works.
fn camera(time: f64) -> f64 { 150 * sin(time * 0.75) }

// The mountains slide only a little when the camera moves: they are far away.
fn ridge(x: f64, scale: f64, seed: f64) -> f64 {
    return 0.5 + 0.5 * (0.6 * sin(x * scale + seed) + 0.4 * sin(x * scale * 2.3 + seed * 3));
}

fn draw_sky(cam: f64) {
    for x in SW {
        let far_top = HORIZON - 8 - 26 * ridge(x + cam * 0.08, 0.021, 1.0);
        let near_top = HORIZON - 3 - 15 * ridge(x + cam * 0.22, 0.034, 4.0);
        for y in HORIZON {
            let t = y / (HORIZON * 1.0);
            // The sky goes from deep violet at the top to warm orange at the horizon.
            var r = 70 + 175 * t * t;
            var g = 55 + 105 * t * t;
            var b = 130 + 20 * t - 40 * t * t;
            // A low sun.
            let dx = (x - 232) / 1.0;
            let dy = (y - 60) * 1.0;
            let glow = max(0.0, 1.0 - sqrt(dx * dx + dy * dy) / 46);
            r += 90 * glow * glow;
            g += 70 * glow * glow;
            b += 20 * glow * glow;
            if sqrt(dx * dx + dy * dy) < 17 { r = 255; g = 236; b = 190; }
            if y >= far_top {
                r = mix_value(150, 235, t) * 0.78;
                g = mix_value(95, 150, t) * 0.78;
                b = mix_value(150, 160, t) * 0.85;
            }
            if y >= near_top {
                r = mix_value(78, 140, t);
                g = mix_value(56, 92, t);
                b = mix_value(112, 120, t);
            }
            put(x, y, r, g, b);
        }
    }
}

fn draw_floor(cam: f64, shear: bool, far: f64) {
    let phase = cam / TILE;
    let rows = (SH - HORIZON) * 1.0;
    var previous = -1;
    for y in SH {
        if y < HORIZON { continue; }
        let d = (y - HORIZON + 1) / rows;
        // How big this row's tiles are, from `far` at the horizon up to 1 at the bottom.
        // Switch the shear off and every row is as wide as the bottom one: a flat picture.
        let s = if shear { far + (1 - far) * d } else { 1.0 };
        let p = floor(NEAR * s + 0.5) as i64;
        row_period[y] = if p < 2 { 2 } else { p };
        // Rows farther away are squeezed together, so stripes get thinner toward the horizon.
        let z = if shear { 1.0 / s } else { 1.0 + d * 6.0 };
        row_band[y] = floor(z * 1.7) as i64;
        row_haze[y] = 0.62 * (1 - d) * (1 - d);
    }
    for y in SH {
        if y < HORIZON { continue; }
        let p = row_period[y];
        // The trick: this row slides by the camera's pan, measured in its own tiles.
        let slide = floor(phase * p) as i64;
        let band = row_band[y];
        let edge = y == HORIZON || row_band[y - 1] != band;
        let haze = row_haze[y];
        for x in SW {
            let u = (((x - SW / 2 + slide) % p) + p) % p;
            var light = u * 2 < p;
            if band % 2 == 0 { light = !light; }
            var r = if light { 104.0 } else { 74.0 };
            var g = if light { 156.0 } else { 120.0 };
            var b = if light { 140.0 } else { 118.0 };
            if u == 0 || edge { r *= 0.62; g *= 0.68; b *= 0.74; }
            put(x, y, mix_value(r, 240, haze), mix_value(g, 168, haze), mix_value(b, 138, haze));
        }
    }
}

// A little arrow showing how far a row moved this moment.
fn arrow(x: f64, y: f64, length: f64, col: const u8[:]) {
    line(x, y, x + length, y, col);
    let dir = if length < 0 { 1.0 } else { -1.0 };
    if abs(length) > 3 {
        line(x + length, y, x + length + dir * 2.5, y - 2, col);
        line(x + length, y, x + length + dir * 2.5, y + 2, col);
    }
}

// A stand-in fighter: a round head, a headband, a body and two legs that shuffle with the pan.
fn fighter(x: f64, facing: f64, body: const u8[:], band: const u8[:], time: f64, cam: f64, mirror: f64) {
    let feet = 90.0;
    let bob = 0.8 * sin(time * 4 + mirror * 2);
    let stride = 3 * sin(cam * 0.3);
    ell(x, feet + 1.5, 11, 2.6, "rgba(14,15,38,.38)");
    // Legs.
    rect(x - 5 + stride * 0.5 - 1.5, feet - 12, 3.4, 12, "#2a2d5c");
    rect(x + 2 - stride * 0.5 - 1.5, feet - 12, 3.4, 12, "#2a2d5c");
    // Body, then arms in a guard, then head.
    rect(x - 7, feet - 28 + bob, 14, 17, body);
    ell(x, feet - 28 + bob, 7, 3, body);
    line(x + facing * 5, feet - 24 + bob, x + facing * 13, feet - 27 + bob, body);
    ell(x + facing * 13.5, feet - 27.5 + bob, 2.6, 2.6, "#f3d7b6");
    ell(x, feet - 35 + bob, 5.4, 5.8, "#f3d7b6");
    rect(x - 5.4, feet - 37 + bob, 10.8, 2.2, band);
    rect(x + facing * 2.5, feet - 35 + bob, 2.2, 1.6, "#1b1d3a");
}

export "floor-shear" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shear = toggle("shear");
    let far = number_control("far", 0.12);
    let cam = camera(time);
    draw_sky(cam);
    draw_floor(cam, shear, far);
    save();
    scale(0.5, 0.5);
    pixel_buffer(pixels[..], SW, SH);
    restore();

    fighter(54, 1, "#e8574a", "#f3f4ff", time, cam, 0);
    fighter(106, -1, "#3b7bd1", "#ffda83", time, cam, 1);

    // Two arrows: how far the top row and the bottom row of the floor moved this instant.
    let velocity = 150 * 0.75 * cos(time * 0.75) / TILE;
    let top = if shear { far } else { 1.0 };
    label("far", 4, 38, "#f3f4ff", 4.5);
    arrow(24, 47, -velocity * NEAR * top * 0.09, "#f3f4ff");
    label("near", 4, 85.5, "#f3f4ff", 4.5);
    arrow(24, 95, -velocity * NEAR * 0.09, "#ffd447");
}
