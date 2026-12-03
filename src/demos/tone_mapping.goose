namespace tone_mapping_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

var manual = false;
var last_exposure = 1.0;
var last_curve = 2.0;

// Four lights, each far brighter than the screen can show. x, y, radius, then the light's colour
// (red, green, blue) in linear units where 1.0 is the brightest thing a monitor can display.
let LIGHTS = [[26.0, 40.0, 17.0, 44.0, 7.0, 2.0], [66.0, 30.0, 15.0, 4.0, 18.0, 44.0],
              [104.0, 44.0, 17.0, 44.0, 22.0, 2.0], [140.0, 32.0, 15.0, 28.0, 5.0, 44.0]];

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

fn luma(c: f64[3]) -> f64 { 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] }

// Linear light to the stored value a monitor expects (0..1).
fn encode(x: f64) -> f64 {
    let v = clamp(x, 0.0, 1.0);
    return if v <= 0.0031308 { 12.92 * v } else { 1.055 * pow(v, 1 / 2.4) - 0.055 };
}

// The surface under every pixel, as a reflectance. A brick wall above, a paved floor below.
fn albedo(x: i64, y: i64) -> f64[3] {
    if y >= 62 {
        let tile = noise(floor(x / 10.0) * 3.1 + floor((y - 62) / 8.0) * 7.7);
        let g = 0.30 + 0.10 * tile;
        let seam = if x % 10 == 0 || (y - 62) % 8 == 0 { 0.7 } else { 1.0 };
        return [g * seam, g * seam * 1.02, g * seam * 1.06];
    }
    let row = y / 5;
    let shift = if row % 2 == 0 { 0 } else { 5 };
    let brick = noise(floor((x + shift) / 10.0) * 5.3 + row * 1.9);
    let mortar = if y % 5 == 0 || (x + shift) % 10 == 0 { 0.65 } else { 1.0 };
    return [(0.50 + 0.14 * brick) * mortar, (0.40 + 0.08 * brick) * mortar, (0.34 + 0.06 * brick) * mortar];
}

// How much light the whole scene sends towards the viewer at this pixel, with no upper limit.
fn radiance(x: i64, y: i64, time: f64) -> f64[3] {
    let a = albedo(x, y);
    var r = 0.12 * a[0];
    var g = 0.14 * a[1];
    var b = 0.22 * a[2];
    for i in 4 {
        let l = LIGHTS[i];
        let flick = 1 + 0.12 * sin(time * (3 + i) + i * 2.0);
        let lx = l[0] + 3 * sin(time * 0.6 + i * 1.7);
        let dx = (x - lx) / l[2];
        let dy = (y - l[1]) / l[2];
        let d2 = dx * dx + dy * dy;
        let lit = flick * exp(-d2 * 1.5);
        r = r + a[0] * l[3] * lit * 0.42;
        g = g + a[1] * l[4] * lit * 0.42;
        b = b + a[2] * l[5] * lit * 0.42;
        // The glowing tube itself is not a reflection: it is the light, ten times past white.
        let core = clamp(1 - d2 * 14, 0.0, 1.0);
        if core > 0 {
            r = r + l[3] * core * 1.8 * flick;
            g = g + l[4] * core * 1.8 * flick;
            b = b + l[5] * core * 1.8 * flick;
        }
    }
    return [r, g, b];
}

// Each curve takes linear light and returns the value to store. Curve 0 just chops everything above 1.
fn curve1(x: f64, kind: i64) -> f64 {
    let v = max(0.0, x);
    if kind == 0 { return min(1.0, v); }
    if kind == 1 { return min(1.0, v * (1 + v / 16) / (1 + v)); }
    // The ACES fit used in many engines.
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
}

// An AgX-like curve: it works in stops, bends smoothly into white, and pulls very bright colours
// towards grey first, so a hot red goes through orange and cream instead of staying neon.
fn agx(x: f64) -> f64 {
    let t = clamp((log(max(x, 0.00001)) / log(2.0) + 7.0) / 10.0, 0.0, 1.0);
    return pow(t * t * (3 - 2 * t), 2.2);
}

fn tone(c: f64[3], kind: i64) -> f64[3] {
    if kind == 3 {
        let peak = max(c[0], max(c[1], c[2]));
        let l = luma(c);
        let w = 0.85 * peak / (peak + 1.5);
        return [encode(agx(mix_value(c[0], l, w))), encode(agx(mix_value(c[1], l, w))), encode(agx(mix_value(c[2], l, w)))];
    }
    return [encode(curve1(c[0], kind)), encode(curve1(c[1], kind)), encode(curve1(c[2], kind))];
}

fn curve_value(x: f64, kind: i64) -> f64 {
    if kind == 3 { return agx(x); }
    return curve1(x, kind);
}

export "tone-mapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slider = number_control("exposure", 1);
    let kind = clamp(number_control("curve", 3), 0.0, 3.0) as i64;
    // Exposure drifts up and down by itself until someone touches the slider.
    if (slider != last_exposure || kind as f64 != last_curve) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_curve = kind as f64;
    let exposure = if manual { slider } else { 1.3 + 0.8 * sin(time * 0.7) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80 + 50 * sin(time * 0.35) };
    for y in 100 {
        for x in 160 {
            let hdr = radiance(x, y, time);
            let c = [hdr[0] * exposure, hdr[1] * exposure, hdr[2] * exposure];
            // Left of the split: the renderer's raw result, clipped by the screen. Right: the chosen curve.
            var out = if x < split { tone(c, 0) } else { tone(c, kind) };
            // The divider.
            if abs(x - split) < 0.6 { out = [1.0, 1.0, 1.0]; }
            // A plot of the chosen curve (bright) against clipping (red) for light from 0 to 8.
            if x >= 112 && x < 156 && y >= 62 && y < 96 {
                let u = (x - 112) / 43.0 * 6;
                let v = 1 - (y - 62) / 33.0;
                var q = [0.04, 0.04, 0.06];
                let guide = x % 11 == 0 || (y - 62) % 8 == 0;
                if guide { q = [0.12, 0.12, 0.16]; }
                if abs(v - curve_value(u, 0)) < 0.045 { q = [1.0, 0.25, 0.3]; }
                if abs(v - curve_value(u, kind)) < 0.045 { q = [0.95, 0.95, 0.4]; }
                // A tick for where the brightest light sits after exposure.
                if abs(u - clamp(luma(hdr) , 0.0, 8.0)) < 0.0 { q = [1.0, 1.0, 1.0]; }
                out = q;
            }
            put_rgb(pixels[..], x, y, out[0] * 255, out[1] * 255, out[2] * 255);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
