namespace hdr_rendering_lesson;
import stage;
import std;
import math;

// The final picture, and the scene's light before it is squeezed into a picture.
var pixels: u8[64000] = [0;64000];
var lit_r: f64[16000] = [0.0;16000];
var lit_g: f64[16000] = [0.0;16000];
var lit_b: f64[16000] = [0.0;16000];

// Bloom works on a quarter-size copy: 40 by 25 cells.
var glow_r: f64[1000] = [0.0;1000];
var glow_g: f64[1000] = [0.0;1000];
var glow_b: f64[1000] = [0.0;1000];
var tmp_r: f64[1000] = [0.0;1000];
var tmp_g: f64[1000] = [0.0;1000];
var tmp_b: f64[1000] = [0.0;1000];

var manual = false;
var last_exposure = 1.0;
var last_threshold = 2.0;

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

// Linear light to the stored value a monitor expects (0..1).
fn encode(x: f64) -> f64 {
    let v = clamp(x, 0.0, 1.0);
    return if v <= 0.0031308 { 12.92 * v } else { 1.055 * pow(v, 1 / 2.4) - 0.055 };
}

// The ACES fit used in many engines. One curve, applied once, at the very end.
fn tone(x: f64) -> f64 {
    let v = max(0.0, x);
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
}

// How much of the lantern's light reaches a spot on the wall or floor.
fn room_light(x: f64, y: f64) -> f64 {
    let dx = x - 80;
    let dy = y - 32;
    return 0.80 + 0.27 * exp(-(dx * dx + dy * dy) / 900.0);
}

fn inside(x: f64, y: f64, x0: f64, y0: f64, x1: f64, y1: f64) -> bool {
    return x >= x0 && x < x1 && y >= y0 && y < y1;
}

// A window with sky, hills and the sun, all in linear light. The sky is about as bright as white paint
// and the sun hundreds of times brighter. wx is the window's left edge.
fn window(wx: f64, x: f64, y: f64, time: f64) -> f64[3] {
    let h = (y - 10) / 50.0;
    var r = mix_value(0.55, 1.3, h);
    var g = mix_value(1.0, 1.7, h);
    var b = mix_value(1.9, 2.0, h);
    if y > 48 + 2.5 * sin(x * 0.25) {
        let m = 0.6 + 0.3 * noise(floor(x / 3.0));
        r = 0.7 * m;
        g = 1.5 * m;
        b = 0.6 * m;
    }
    let sx = wx + 30 + 2.0 * sin(time * 0.3);
    let d2 = (x - sx) * (x - sx) + (y - 24) * (y - 24);
    if d2 < 36 {
        r = 400.0;
        g = 380.0;
        b = 320.0;
    }
    return [r, g, b];
}

// The sun's patch on the floor below a window: ten times brighter than the paint. wx is the window's left edge.
fn sun_patch(wx: f64, x: f64, y: f64) -> f64 {
    let k = y - 70;
    let edge = clamp((x - (wx - 2 - k)) / 2.0, 0.0, 1.0) * clamp(((wx + 44 - k) - x) / 2.0, 0.0, 1.0);
    let top = clamp((y - 70) / 2.0, 0.0, 1.0) * clamp((96 - y) / 3.0, 0.0, 1.0);
    let bars = if abs(x - (wx + 22 - k)) < 1.5 || abs(y - 83) < 1.0 { 0.15 } else { 1.0 };
    return edge * top * bars;
}

// Scene radiance in linear units: 1.0 is a white wall, and nothing stops it going higher.
fn radiance(xi: i64, yi: i64, time: f64) -> f64[3] {
    let x = xi as f64;
    let y = yi as f64;
    let flick = 1 + 0.06 * sin(time * 5.0) + 0.04 * sin(time * 8.3 + 1.0);
    let lit = room_light(x, y);
    // White painted wall, just under 1.0, with a little plaster grain.
    let grain = 0.97 + 0.05 * noise(floor(x / 2.0) * 3.7 + floor(y / 2.0) * 9.1);
    var r = 0.92 * lit * grain;
    var g = 0.90 * lit * grain;
    var b = 0.85 * lit * grain;
    if y >= 68 {
        // Wooden floor planks, much darker than the wall.
        let plank = noise(floor(y / 5.0) * 4.3 + floor((x + 7 * floor(y / 5.0)) / 22.0) * 2.1);
        let seam = if y % 5 == 0 { 0.6 } else { 1.0 };
        let wood = (0.20 + 0.08 * plank) * seam * (0.55 + 0.6 * lit);
        r = wood * 1.55;
        g = wood * 0.95;
        b = wood * 0.55;
        let s = max(sun_patch(10, x, y), sun_patch(112, x, y));
        r = mix_value(r, 3.5, s);
        g = mix_value(g, 3.2, s);
        b = mix_value(b, 2.6, s);
    } else if y >= 65 {
        // Skirting board.
        r = 0.78 * lit;
        g = 0.76 * lit;
        b = 0.72 * lit;
    }
    // Two paintings: mid-tones, much darker than the wall.
    for k in 2 {
        let px0 = 58.0 + 30.0 * k;
        if inside(x, y, px0, 14, px0 + 18, 36) {
            r = 0.14;
            g = 0.09;
            b = 0.05;
            if inside(x, y, px0 + 2, 16, px0 + 16, 34) {
                let fx = (x - px0) / 18.0;
                let hill = if (y - 16) / 18.0 > 0.55 + 0.12 * sin(fx * 7.0 + k * 2.0) { 1.0 } else { 0.0 };
                r = mix_value(0.16, 0.10, hill) * lit;
                g = mix_value(0.30, 0.34, hill) * lit;
                b = mix_value(0.48, 0.16, hill) * lit;
            }
        }
    }
    // The table, and what sits on it.
    if inside(x, y, 52, 58, 108, 62) || inside(x, y, 56, 62, 59, 90) || inside(x, y, 101, 62, 104, 90) {
        let t = if y < 62 { 1.0 } else { 0.7 };
        r = 0.42 * t * lit;
        g = 0.25 * t * lit;
        b = 0.12 * t * lit;
    }
    let vase = (x - 66) / 4.5;
    let vase_h = (y - 51) / 5.0;
    if vase * vase + vase_h * vase_h < 1 && inside(x, y, 60, 44, 72, 58) {
        r = 0.55 * lit;
        g = 0.07 * lit;
        b = 0.06 * lit;
    }
    // A white mug: lit like the wall, so it also sits near 1.0.
    if inside(x, y, 86, 52, 93, 58) {
        r = 0.90 * lit;
        g = 0.90 * lit;
        b = 0.88 * lit;
    }
    if inside(x, y, 74, 56, 83, 58) {
        r = 0.08 * lit;
        g = 0.20 * lit;
        b = 0.55 * lit;
    }
    // A small potted plant at the end of the table.
    if inside(x, y, 98, 53, 106, 58) {
        r = 0.55 * lit;
        g = 0.24 * lit;
        b = 0.14 * lit;
    }
    let leaf_x = (x - 102) / 6.0;
    let leaf_y = (y - 49) / 5.0;
    if leaf_x * leaf_x + leaf_y * leaf_y < 1 && y < 53 {
        let v = noise(floor(x / 2.0) * 2.9 + floor(y / 2.0) * 5.3);
        r = 0.06 * lit;
        g = (0.30 + 0.12 * v) * lit;
        b = 0.07 * lit;
    }
    // Two windows, so both halves of the split see the same view.
    for k in 2 {
        let wx = 10.0 + 102.0 * k;
        if inside(x, y, wx - 2, 8, wx + 46, 62) {
            r = 0.10;
            g = 0.07;
            b = 0.05;
            if inside(x, y, wx, 10, wx + 44, 60) {
                let w = window(wx, x, y, time);
                r = w[0];
                g = w[1];
                b = w[2];
            }
            // Frame bars across the glass.
            if abs(x - (wx + 22)) < 1.0 || abs(y - 35) < 1.0 {
                r = 0.10;
                g = 0.07;
                b = 0.05;
            }
        }
    }
    // The lantern: a cord, a dark frame, and a flame far brighter than anything painted.
    if abs(x - 80) < 0.6 && y < 22 {
        r = 0.05;
        g = 0.05;
        b = 0.05;
    }
    if inside(x, y, 74, 22, 86, 38) {
        r = 0.03;
        g = 0.03;
        b = 0.03;
        if inside(x, y, 76, 24, 84, 36) {
            r = 9.0 * flick;
            g = 6.0 * flick;
            b = 2.6 * flick;
        }
    }
    return [r, g, b];
}

// Tiny 3 by 5 letters for the two labels: L, D, R, H, one row per number.
fn letter(c: i64, row: i64) -> i64 {
    let rows = [4, 4, 4, 4, 7, 6, 5, 5, 5, 6, 6, 5, 6, 5, 5, 5, 5, 7, 5, 5];
    return rows[c * 5 + row];
}

fn label(first: i64, second: i64, third: i64, x0: i64, y0: i64) {
    let letters = [first, second, third];
    for yi in 7 {
        for xi in 15 {
            let j = (xi - 1) / 4;
            let col = (xi - 1) % 4;
            var on = false;
            if xi >= 1 && yi >= 1 && yi <= 5 && col < 3 && j < 3 {
                on = ((letter(letters[j], yi - 1) >> (2 - col)) & 1) == 1;
            }
            let i = 4 * (160 * (y0 + yi) + x0 + xi);
            if on {
                pixels[i] = 255 as u8;
                pixels[i + 1] = 255 as u8;
                pixels[i + 2] = 255 as u8;
            } else {
                pixels[i] = (pixels[i] as f64 * 0.35) as u8;
                pixels[i + 1] = (pixels[i + 1] as f64 * 0.35) as u8;
                pixels[i + 2] = (pixels[i + 2] as f64 * 0.35) as u8;
            }
        }
    }
}

// One blur pass over the quarter-size cells, a 5-tap box in one direction.
fn blur_h() {
    for y in 25 {
        for x in 40 {
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            for k in 5 {
                let i = y * 40 + clamp(x + k - 2, 0, 39);
                r = r + glow_r[i];
                g = g + glow_g[i];
                b = b + glow_b[i];
            }
            tmp_r[y * 40 + x] = r / 5.0;
            tmp_g[y * 40 + x] = g / 5.0;
            tmp_b[y * 40 + x] = b / 5.0;
        }
    }
}

fn blur_v() {
    for y in 25 {
        for x in 40 {
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            for k in 5 {
                let i = clamp(y + k - 2, 0, 24) * 40 + x;
                r = r + tmp_r[i];
                g = g + tmp_g[i];
                b = b + tmp_b[i];
            }
            glow_r[y * 40 + x] = r / 5.0;
            glow_g[y * 40 + x] = g / 5.0;
            glow_b[y * 40 + x] = b / 5.0;
        }
    }
}

export "hdr-rendering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slider = number_control("exposure", 1);
    let threshold = number_control("threshold", 2.0);
    // Exposure drifts up and down by itself until someone touches a slider.
    if (slider != last_exposure || threshold != last_threshold) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_threshold = threshold;
    let exposure = if manual { slider } else { 0.9 + 0.6 * sin(time * 0.6 + 0.5) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80 + 26 * sin(time * 0.3 + 3.0) };

    for i in 1000 {
        glow_r[i] = 0.0;
        glow_g[i] = 0.0;
        glow_b[i] = 0.0;
    }

    // Pass 1: build the scene's light, then expose it and run the bloom bright-pass.
    for y in 100 {
        for x in 160 {
            let n = y * 160 + x;
            let scene = radiance(x, y, time);
            var r = scene[0];
            var g = scene[1];
            var b = scene[2];
            var cut = threshold;
            if x < split {
                // Left: an 8-bit buffer can only hold 0..1, so the lantern, the sun and the wall all store 1.0.
                // A threshold above 1.0 would find nothing to glow, so it has to be set lower.
                r = min(r, 1.0);
                g = min(g, 1.0);
                b = min(b, 1.0);
                cut = min(threshold, 0.6);
            }
            r = r * exposure;
            g = g * exposure;
            b = b * exposure;
            lit_r[n] = r;
            lit_g[n] = g;
            lit_b[n] = b;
            // Only light above the threshold glows. Capped, so the sun does not flood the frame.
            let c = (y / 4) * 40 + x / 4;
            glow_r[c] = glow_r[c] + clamp(r - cut, 0.0, 10.0) / 16.0;
            glow_g[c] = glow_g[c] + clamp(g - cut, 0.0, 10.0) / 16.0;
            glow_b[c] = glow_b[c] + clamp(b - cut, 0.0, 10.0) / 16.0;
        }
    }

    // Pass 2: blur the bright parts at quarter size. Two passes of a box blur look close to a Gaussian.
    blur_h();
    blur_v();
    blur_h();
    blur_v();

    // Pass 3: add the glow back, tone map once, encode, write.
    for y in 100 {
        for x in 160 {
            let n = y * 160 + x;
            let fx = (x + 0.5) / 4.0 - 0.5;
            let fy = (y + 0.5) / 4.0 - 0.5;
            let x0 = clamp(floor(fx) as i64, 0, 39);
            let y0 = clamp(floor(fy) as i64, 0, 24);
            let x1 = min(x0 + 1, 39);
            let y1 = min(y0 + 1, 24);
            let tx = clamp(fx - x0, 0.0, 1.0);
            let ty = clamp(fy - y0, 0.0, 1.0);
            let a = (1 - tx) * (1 - ty);
            let b2 = tx * (1 - ty);
            let c2 = (1 - tx) * ty;
            let d2 = tx * ty;
            let gr = glow_r[y0 * 40 + x0] * a + glow_r[y0 * 40 + x1] * b2 + glow_r[y1 * 40 + x0] * c2 + glow_r[y1 * 40 + x1] * d2;
            let gg = glow_g[y0 * 40 + x0] * a + glow_g[y0 * 40 + x1] * b2 + glow_g[y1 * 40 + x0] * c2 + glow_g[y1 * 40 + x1] * d2;
            let gb = glow_b[y0 * 40 + x0] * a + glow_b[y0 * 40 + x1] * b2 + glow_b[y1 * 40 + x0] * c2 + glow_b[y1 * 40 + x1] * d2;
            let strength = 1.1;
            var out = [encode(tone(lit_r[n] + gr * strength)), encode(tone(lit_g[n] + gg * strength)), encode(tone(lit_b[n] + gb * strength))];
            // The divider.
            if abs(x - split) < 0.6 { out = [1.0, 1.0, 1.0]; }
            put_rgb(pixels[..], x, y, out[0] * 255, out[1] * 255, out[2] * 255);
        }
    }
    // Labels, only where there is room beside the divider.
    if split > 24 { label(0, 1, 2, 2, 2); }
    if split < 134 { label(3, 1, 2, 142, 2); }
    pixel_buffer(pixels[..], 160, 100);
}
