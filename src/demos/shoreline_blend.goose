namespace shoreline_blend_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// Static layers, built once. The ground never moves, only the water over it does.
var ground: f64[16000] = [0.0; 16000];   // terrain height: 0 is calm sea level, below is seabed
var rock: u8[16000] = [0; 16000];        // rock shade where a rock stands clear of the sea, else 0
var grain: u8[16000] = [0; 16000];       // sand speckle
var mark: u8[16000] = [0; 16000];        // 1 footprint, 2 shell, 3 pebble
var shade: u8[16000] = [0; 16000];       // 255 where a rock casts a shadow
var lumps: f64[4096] = [0.0; 4096];      // 64 x 64 wrapping value noise
var built = false;

let RX = [36.0, 92.0, 132.0, 58.0];
let RO = [11.0, 9.0, 13.0, -9.0];   // how far each rock sits from the waterline
let RR = [11.0, 12.0, 9.0, 7.0];

fn hash(x: i64, y: i64) -> f64 { let s = sin(x * 12.9898 + y * 78.233) * 43758.5453; s - floor(s) }
fn smooth(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

// Smooth noise from the table, bilinear and wrapping.
fn noise(x: f64, y: f64) -> f64 {
    let fx = x - floor(x);
    let fy = y - floor(y);
    let x0 = (floor(x) as i64 + 6400) % 64;
    let y0 = (floor(y) as i64 + 6400) % 64;
    let x1 = (x0 + 1) % 64;
    let y1 = (y0 + 1) % 64;
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let a = lumps[y0 * 64 + x0] + (lumps[y0 * 64 + x1] - lumps[y0 * 64 + x0]) * sx;
    let b = lumps[y1 * 64 + x0] + (lumps[y1 * 64 + x1] - lumps[y1 * 64 + x0]) * sx;
    return a + (b - a) * sy;
}

// Where the dry sand ends along each column: a curving bay.
fn shore_y(x: f64) -> f64 { 46.0 + 11.0 * sin(x * 0.04 + 0.5) + 4.0 * sin(x * 0.115 + 1.0) }

// Height of one rock at a point: a cone with a wobbly outline.
fn rock_height(i: i64, x: f64, y: f64) -> f64 {
    let dx = x - RX[i];
    let dy = y - shore_y(RX[i]) - RO[i];
    let wobble = 1.0 + 0.22 * (noise(dx * 0.11 + i * 7, dy * 0.11) - 0.5) * 2.0;
    let d = sqrt(dx * dx + dy * dy) / (RR[i] * wobble);
    return max(0.0, 0.8 * (1.0 - d));
}

fn build() {
    for i in 4096 { lumps[i] = hash(i % 64, i / 64); }
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let fx = x as f64;
            let fy = y as f64;
            // Land slopes up gently; the seabed drops faster the further out you go.
            let dy = fy - shore_y(fx);
            var z = -0.02 * dy;
            if dy > 0 { z = -(0.014 * dy + 0.00045 * dy * dy); }
            // Ripples in the sand, so the seabed is not a smooth ramp.
            z = z + 0.012 * sin(fx * 0.35 + fy * 0.12) + 0.01 * (noise(fx * 0.12, fy * 0.12) - 0.5);
            var top = 0.0;
            for r in 4 { top = max(top, rock_height(r, fx, fy)); }
            ground[i] = z + top;
            grain[i] = (hash(x, y) * 255) as u8;
            // Rock shading: lit from the top left, with speckle.
            if top > 0.03 && z + top > 0.0 {
                var lit = 1.0;
                var nearest = 0;
                for r in 4 { if rock_height(r, fx, fy) == top { nearest = r; } }
                let nx = (fx - RX[nearest]) / RR[nearest];
                let ny = (fy - shore_y(RX[nearest]) - RO[nearest]) / RR[nearest];
                lit = 0.9 - 0.55 * (nx * 0.7 + ny * 0.7) + 0.5 * top;
                lit = lit * (0.88 + 0.24 * noise(fx * 0.5, fy * 0.5));
                rock[i] = clamp(lit * 140.0, 8.0, 255.0) as u8;
            }
            // A soft shadow on the ground to the lower right of each rock.
            var cast = 0.0;
            for r in 4 { cast = max(cast, rock_height(r, fx - 3.0, fy - 3.5)); }
            if cast > 0.12 && rock[i] == 0 { shade[i] = 255; }
        }
    }
    // Footprints along the dry sand, and a few shells and pebbles.
    for k in 14 {
        let fx = 10.0 + k * 11.0 + 2.0 * sin(k * 2.0);
        let fy = shore_y(fx) - 14.0 - 4.0 * sin(k * 0.7);
        let sx = if k % 2 == 0 { -1.4 } else { 1.4 };
        let cx = (fx + sx) as i64;
        let cy = fy as i64;
        if cx > 0 && cx < 159 && cy > 0 && cy < 99 { mark[cy * 160 + cx] = 1; mark[(cy + 1) * 160 + cx] = 1; mark[(cy + 2) * 160 + cx] = 1; mark[(cy + 1) * 160 + cx + 1] = 1; }
    }
    for k in 14 {
        let fx = 6.0 + hash(k, 3) * 148.0;
        let fy = shore_y(fx) - 4.0 - hash(k, 5) * 22.0;
        let cx = fx as i64;
        let cy = fy as i64;
        if cy > 1 && cy < 98 && rock[cy * 160 + cx] == 0 { mark[cy * 160 + cx] = if k % 3 == 0 { 3 } else { 2 }; }
    }
}

// Colour of the ground at a pixel, dry or wet.
fn sand(i: i64, x: f64, y: f64, wet: f64) -> f64[3] {
    let g = grain[i] / 255.0;
    let wave = 0.5 + 0.5 * sin(y * 0.9 + 2.5 * noise(x * 0.09, y * 0.09));
    let k = 0.93 + 0.07 * g + 0.04 * wave;
    var r = 232.0 * k;
    var gr = 206.0 * k;
    var b = 154.0 * k;
    if mark[i] == 1 { r = r * 0.68; gr = gr * 0.64; b = b * 0.6; }
    if mark[i] == 2 { r = 250.0; gr = 226.0; b = 214.0; }
    if mark[i] == 3 { r = 150.0; gr = 140.0; b = 130.0; }
    if shade[i] == 255 { r = r * 0.78; gr = gr * 0.78; b = b * 0.82; }
    // Wet sand is darker and a little more saturated.
    let dark = 1.0 - 0.42 * wet;
    return [r * dark, gr * dark * (1.0 - 0.06 * wet), b * dark];
}

export "shoreline-blend" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build(); built = true; }
    let soft = toggle("soft");
    let foamy = toggle("foam");
    let waves = toggle("waves");
    let width = number_control("width", 0.14);

    // The tide: a slow swash that moves the waterline up and down the beach.
    // A faster, smaller wave rides on it.
    let swash = if waves { 0.14 * sin(time * 0.9) + 0.03 * sin(time * 2.3 + 1.0) } else { 0.0 };
    let rising = if waves { 0.14 * 0.9 * cos(time * 0.9) + 0.03 * 2.3 * cos(time * 2.3 + 1.0) } else { 0.0 };

    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let fx = x as f64;
            let fy = y as f64;
            var z = ground[i];
            // Pointer: drop a rock, the same cone the real ones use.
            var dropped = 0.0;
            if hover {
                let dx = fx - px;
                let dy = fy - py;
                dropped = max(0.0, 0.6 * (1.0 - sqrt(dx * dx + dy * dy) / 8.0));
                z = z + dropped;
            }
            // The one number everything below is built from: how deep the water is here.
            // In an engine this is scene depth behind the water minus the water surface depth.
            let level = swash + 0.012 * sin(time * 1.3 + fx * 0.07);
            let depth = level - z;

            // How wet the sand is. Under water it is soaked; just above it, it dries slowly,
            // and dries more slowly still while the water is falling back.
            var wet = 0.0;
            if waves {
                let band = 0.08 + 0.18 * clamp(-rising * 4.0, 0.0, 1.0);
                wet = clamp(1.0 - (z - level) / band, 0.0, 1.0);
                wet = wet * wet * (3.0 - 2.0 * wet);
            }
            var col = sand(i, fx, fy, if depth > 0 { 1.0 } else { wet });
            if rock[i] > 0 {
                let s = rock[i] as f64;
                col = [s * 0.95, s * 0.92, s * 0.9];
                col = [col[0] * (1.0 - 0.3 * wet), col[1] * (1.0 - 0.3 * wet), col[2] * (1.0 - 0.25 * wet)];
            }
            if dropped > 0.03 && rock[i] == 0 {
                let s = 70.0 + 160.0 * dropped;
                col = [s * 0.95, s * 0.92, s * 0.9];
            }

            if depth > 0 {
                // Water colour from depth: turquoise in the shallows, deep blue further out.
                var water = [34.0, 96.0, 168.0];
                var alpha = 0.9;
                if soft {
                    let t = smooth(0.0, 1.3, depth);
                    water = [mix_value(100.0, 14.0, t), mix_value(228.0, 84.0, t), mix_value(206.0, 158.0, t)];
                    // Opacity follows depth: nothing at the waterline, so the edge dissolves.
                    let s = clamp(depth / 0.3, 0.0, 1.0);
                    alpha = 0.93 * (1.0 - (1.0 - s) * (1.0 - s) * (1.0 - s));
                }
                // The seabed seen through the water is tinted by it.
                col = [mix_value(col[0], water[0], alpha), mix_value(col[1], water[1], alpha),
                       mix_value(col[2], water[2], alpha)];
            }

            if foamy {
                // Foam where the water is shallow, and the same rule rings every rock.
                let d = depth + 0.015;
                var foam = 0.0;
                let lace = 0.6 * noise(fx * 0.3 + time * 0.25, fy * 0.3 - time * 0.2)
                         + 0.4 * noise(fx * 0.8 - time * 0.3, fy * 0.8 + time * 0.15);
                if d > 0 && d < width {
                    let k = 1.0 - d / width;
                    foam = clamp((k * 1.6 - lace * 0.8) * 3.0, 0.0, 1.0);
                }
                if waves && d > 0 {
                    // Foam bands travelling in: depth plus time through a repeating function.
                    let f = (d * 6.5 + time * 0.4) % 1.0;
                    let band = smooth(0.6, 0.85, f) * smooth(1.0, 0.9, f);
                    let near = smooth(0.42, 0.05, d);
                    foam = max(foam, clamp((band * near * 1.6 - lace * 0.7) * 3.0, 0.0, 0.85));
                }
                col = [mix_value(col[0], 247.0, foam * 0.95), mix_value(col[1], 252.0, foam * 0.95),
                       mix_value(col[2], 250.0, foam * 0.95)];
            }
            put_rgb(pixels[..], x, y, col[0], col[1], col[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
